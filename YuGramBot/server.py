"""YuGram moderation API. Run one instance with a persistent SQLite volume."""

import hashlib
import json
import os
import re
import secrets
import sqlite3
import threading
import time
from collections import OrderedDict
from http import HTTPStatus

from waitress import serve

from bot import Telegram, poll

DEVICE = re.compile("[a-f0-9]{16}")
USER = re.compile("[1-9][0-9]{0,15}")
BEARER = re.compile("Bearer ([a-f0-9]{64})")
CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
CODE_TTL = 300


class Moderation:
    def __init__(self, path, owner):
        if not USER.fullmatch(str(owner)):
            raise ValueError("OWNER_ID must be the owner's numeric Telegram ID")
        self.owner = int(owner)
        self.lock = threading.Lock()
        self.last_poll = None
        self.bot_username = None
        self.db = sqlite3.connect(path, check_same_thread=False)
        self.db.executescript("""
            PRAGMA journal_mode = WAL;
            CREATE TABLE IF NOT EXISTS admins(user INTEGER PRIMARY KEY);
            CREATE TABLE IF NOT EXISTS badges(user INTEGER PRIMARY KEY, badge TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS links(device TEXT PRIMARY KEY, user INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS links_by_user ON links(user);
            CREATE TABLE IF NOT EXISTS bans(device TEXT PRIMARY KEY);
            CREATE TABLE IF NOT EXISTS music(id INTEGER PRIMARY KEY, data BLOB NOT NULL);
        """)
        # A restart deliberately invalidates unclaimed codes.
        self.codes = {}
        # Used only by the single Telegram polling thread. Restart cancels every prompt.
        self.menus = OrderedDict()
        with self.db:
            self.db.execute("DELETE FROM badges WHERE badge = 'owner' AND user != ?", (self.owner,))

    def scalar(self, query, *args):
        row = self.db.execute(query, args).fetchone()
        return row[0] if row else None

    def admin(self, user):
        return user == self.owner or bool(self.scalar("SELECT 1 FROM admins WHERE user=?", user))

    def banned(self, device):
        return bool(self.scalar("SELECT 1 FROM bans WHERE device=?", device))

    def issue_code(self, device):
        now = time.monotonic()
        self.codes = {k: v for k, v in self.codes.items() if v[1] > now and v[0] != device}
        if len(self.codes) >= 5000:
            return None
        while True:
            code = "".join(secrets.choice(CODE_ALPHABET) for _ in range(8))
            if code not in self.codes:
                self.codes[code] = device, now + CODE_TTL
                return code

    def api(self, method, path, authorization):
        if (method, path) == ("GET", "/health"):
            return 200, {"ok": True, "bot": self.last_poll is not None and time.monotonic() - self.last_poll < 90}
        token = BEARER.fullmatch(authorization)
        if not token:
            return 401, {"error": "authorization required"}
        # Only this public reference is persisted. Never accept it as a bearer.
        device = hashlib.sha256(token[1].encode("ascii")).hexdigest()[:16]
        with self.lock:
            if (method, path) == ("GET", "/v1/badges"):
                return 200, {"badges": dict(self.db.execute("SELECT user, badge FROM badges"))}
            banned = self.banned(device)
            if (method, path) == ("GET", "/v1/music.mp3"):
                audio = self.scalar("SELECT data FROM music WHERE id=1") if banned else None
                return (200, audio) if audio else (404, {"error": "no audio"})
            code = None
            if (method, path) == ("POST", "/v1/pair"):
                if banned:
                    return 403, {"error": "banned"}
                code = self.issue_code(device)
                if not code:
                    return 429, {"error": "retry later"}
            elif (method, path) != ("GET", "/v1/status"):
                return 404, {"error": "not found"}
            user = self.scalar("SELECT user FROM links WHERE device=?", device)
            return 200, {
                "device": device, "banned": banned, "user_id": user, "pair_code": code,
                "bot_username": self.bot_username,
                "music": banned and bool(self.scalar("SELECT 1 FROM music WHERE id=1")),
                "badge": self.scalar("SELECT badge FROM badges WHERE user=?", user),
            }

    def __call__(self, env, respond):
        status, data = self.api(env["REQUEST_METHOD"], env["PATH_INFO"], env.get("HTTP_AUTHORIZATION", ""))
        is_audio = isinstance(data, bytes)
        body = data if is_audio else json.dumps(data).encode()
        respond(f"{status} {HTTPStatus(status).phrase}", [
            ("Content-Type", "audio/mpeg" if is_audio else "application/json"),
            ("Content-Length", str(len(body))),
            ("Cache-Control", "private, no-store"),
            ("X-Content-Type-Options", "nosniff"),
        ])
        return [body]

    def devices(self, user):
        return [r[0] for r in self.db.execute("SELECT device FROM links WHERE user=?", (user,))]

    def claim(self, user, code):
        device, expires = self.codes.pop(code.upper(), (None, 0))
        if not device or expires <= time.monotonic() or self.banned(device):
            return "Код недействителен. Запросите новый в YuGram."
        linked = self.scalar("SELECT user FROM links WHERE device=?", device)
        if linked and linked != user:
            return "Сначала отвяжите устройство через прежний аккаунт."
        self.db.execute("INSERT OR IGNORE INTO links VALUES (?, ?)", (device, user))
        return f"Устройство {device} привязано к ID {user}."

    def moderate(self, actor, command, target):
        # A 16-digit device identifier is always a device, never a Telegram ID.
        if DEVICE.fullmatch(target):
            devices = [target]
        elif USER.fullmatch(target):
            devices = self.devices(int(target))
        else:
            return "Укажите код устройства или числовой ID."
        if not devices:
            return "Нет привязанных устройств."
        if command == "/ban":
            for device in devices:
                linked = self.scalar("SELECT user FROM links WHERE device=?", device)
                if linked == self.owner or (linked and self.admin(linked) and actor != self.owner):
                    return "Нельзя блокировать это устройство."
            self.db.executemany("INSERT OR IGNORE INTO bans VALUES (?)", [(d,) for d in devices])
            return "Заблокировано устройств: " + str(len(devices))
        self.db.executemany("DELETE FROM bans WHERE device=?", [(d,) for d in devices])
        return "Блокировка снята. Устройств: " + str(len(devices))

    def grant(self, command, user, value):
        if command == "/admin" and user != self.owner:
            if value == "on":
                self.db.execute("INSERT OR IGNORE INTO admins VALUES (?)", (user,))
                return "Администратор назначен. Бейдж выдаётся отдельно."
            if value == "off":
                self.db.execute("DELETE FROM admins WHERE user=?", (user,))
                self.db.execute("DELETE FROM badges WHERE user=? AND badge='admin'", (user,))
                return "Права администратора сняты."
        if command == "/badge":
            if value == "off":
                self.db.execute("DELETE FROM badges WHERE user=?", (user,))
                return "Бейдж снят."
            if value == "owner" and user != self.owner:
                return "Этот бейдж доступен только владельцу."
            if value == "admin" and (user == self.owner or not self.admin(user)):
                return "Сначала назначьте администратора."
            if value in ("owner", "admin", "coder"):
                if not self.devices(user):
                    return "Сначала привяжите устройство пользователя через /pair."
                self.db.execute("INSERT OR REPLACE INTO badges VALUES (?, ?)", (user, value))
                return f"Выдан публичный бейдж {value} для ID {user}."
        return "Проверьте аргументы команды через /help."

    def command(self, actor, args):
        with self.lock, self.db:
            match args:
                case ["/start" | "/help"]:
                    help_text = (f"YuGram · ваш ID {actor}\n/menu — главное меню\n/cancel — отменить ввод\n"
                                 "/pair КОД — привязать свой телефон\n"
                                 "/devices — мои устройства\n/unlink УСТРОЙСТВО — отвязать\n"
                                 "У обладателей бейджей ID и роль видны пользователям YuGram.")
                    if self.admin(actor):
                        help_text += ("\n/devices ID\n/ban УСТРОЙСТВО или ID\n/unban УСТРОЙСТВО или ID"
                                      "\nПришлите MP3 с подписью /music\n/music_off — удалить MP3")
                    if actor == self.owner:
                        help_text += "\n/admin ID on|off\n/badge ID owner|admin|coder|off"
                    return help_text
                case ["/pair", code]:
                    return self.claim(actor, code)
                case ["/unlink", device]:
                    self.db.execute("DELETE FROM links WHERE device=? AND user=?", (device, actor))
                    if not self.devices(actor):
                        self.db.execute("DELETE FROM badges WHERE user=?", (actor,))
                    return "Привязка удалена, если она существовала. Блокировка сохраняется."
                case ["/devices"]:
                    return "\n".join(self.devices(actor)) or "Нет привязанных устройств."
            if not self.admin(actor):
                return "Нет прав. Доступные команды в /help."
            match args:
                case ["/devices", target] if USER.fullmatch(target):
                    return "\n".join(self.devices(int(target))) or "Нет привязанных устройств."
                case ["/ban" | "/unban" as command, target]:
                    return self.moderate(actor, command, target)
                case ["/music_off"]:
                    self.db.execute("DELETE FROM music")
                    return "MP3 удалён."
                case ["/badge" | "/admin" as command, user, value] if USER.fullmatch(user) and actor == self.owner:
                    return self.grant(command, int(user), value)
            return "Проверьте команду и права через /help."

    def save_audio(self, actor, media, download):
        with self.lock:
            if not self.admin(actor):
                return "Нет прав."
        # Do not hold the SQLite lock during a network request.
        audio = download(media)
        if not audio:
            return "Нужен MP3 до 10 МиБ."
        with self.lock, self.db:
            if not self.admin(actor):
                return "Нет прав."
            self.db.execute("INSERT OR REPLACE INTO music VALUES (1, ?)", (audio,))
        return "MP3 сохранён для всех заблокированных устройств."


if __name__ == "__main__":
    os.umask(0o077)
    # Railway mounts /data owned by root. Drop privileges before any network or SQL access.
    if os.getuid() == 0 and os.getenv("DB_PATH") == "/data/yugram.sqlite3":
        import pwd
        account = pwd.getpwnam("yugram")
        os.chown("/data", account.pw_uid, account.pw_gid)
        os.setgroups([])
        os.setgid(account.pw_gid)
        os.setuid(account.pw_uid)
    app = Moderation(os.getenv("DB_PATH", "yugram.sqlite3"), os.environ["OWNER_ID"])
    if token := os.getenv("BOT_TOKEN"):
        telegram = Telegram(token)
        threading.Thread(target=poll, args=(telegram, app), daemon=True).start()
    else:
        print("BOT_TOKEN absent, bot disabled", flush=True)
    serve(app, host="0.0.0.0", port=int(os.getenv("PORT", "8080")), max_request_body_size=1024)
