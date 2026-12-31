"""Private Telegram Bot API transport for the YuGram moderation service."""

import io
import json
import re
import secrets
import time
from dataclasses import dataclass
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from mutagen import MutagenError
from mutagen.mp3 import MP3

LIMIT = 10 * 1024 * 1024
MENU_TTL = 300
MAX_SESSIONS = 4096


class Telegram:
    def __init__(self, token):
        if not re.fullmatch(r"[0-9]+:[A-Za-z0-9_-]+", token):
            raise ValueError("Invalid BOT_TOKEN")
        self.token = token

    def call(self, method, **fields):
        url = f"https://api.telegram.org/bot{self.token}/{method}"
        with urlopen(Request(url, data=urlencode(fields).encode()), timeout=45) as response:
            result = json.load(response)
        if not result.get("ok"):
            raise RuntimeError("Bot API request failed")
        return result["result"]

    def download(self, media):
        if media.get("file_size", 0) > LIMIT:
            return None
        file = self.call("getFile", file_id=media["file_id"])
        path = file.get("file_path", "")
        if file.get("file_size", 0) > LIMIT or not re.fullmatch(r"[\w/-]+\.mp3", path, re.I):
            return None
        url = f"https://api.telegram.org/file/bot{self.token}/{path}"
        with urlopen(url, timeout=30) as response:
            audio = response.read(LIMIT + 1)
        if len(audio) > LIMIT:
            return None
        try:
            info = MP3(io.BytesIO(audio)).info
        except (MutagenError, ValueError):
            return None
        if info.layer == 3 and not info.sketchy and info.length > 0:
            return audio
        return None


# Only the latest keyboard in a private chat is live. No targets, permissions,
# file IDs or pairing codes are accepted from client-supplied callback_data.
@dataclass
class Session:
    message_id: int
    expires: float
    actions: dict
    prompt: str | None


HOME = ("⌂ Главное меню", "home")
PAGES = {
    "devices": ("pair", "unlink"),
    "moderation": ("lookup", "ban", "unban"),
    "music": ("upload", "music_off"),
    "team": ("admin:on", "admin:off"),
    "badges": ("badge:owner", "badge:admin", "badge:coder", "badge:off"),
}
PARENT = {step: page for page, steps in PAGES.items() for step in steps}
LABELS = {
    "ban": "Заблокировать", "unban": "Разблокировать",
    "admin:on": "Назначить администратором", "admin:off": "Снять права администратора",
    "badge:owner": "Выдать бейдж владельца", "badge:admin": "Выдать бейдж администратора",
    "badge:coder": "Выдать бейдж разработчика {}", "badge:off": "Снять бейдж",
    "unlink": "Отвязать устройство", "upload": "Установить MP3", "music_off": "Удалить MP3",
    "lookup": "Найти устройства",
}


def private_actor(sender, chat):
    actor = sender.get("id")
    if actor and not sender.get("is_bot") and chat.get("type") == "private" and chat.get("id") == actor:
        return actor
    return None


class Menu:
    def __init__(self, telegram, app, actor, message_id=None):
        self.telegram = telegram
        self.app = app
        self.actor = actor
        self.message_id = message_id
        self.owner = actor == app.owner
        with app.lock:
            self.admin = app.admin(actor)

    def show(self, text, rows, prompt=None):
        actions, keyboard = {}, []
        for row in rows:
            buttons = []
            for label, *action in row:
                key = secrets.token_urlsafe(12)
                actions[key] = action
                buttons.append({"text": label, "callback_data": key})
            keyboard.append(buttons)
        payload = dict(chat_id=self.actor, text=text[:4096],
                       reply_markup=json.dumps({"inline_keyboard": keyboard}, ensure_ascii=False))
        if self.message_id:
            try:
                self.telegram.call("editMessageText", message_id=self.message_id, **payload)
            except HTTPError as error:
                if error.code != 400:
                    raise
                # Telegram may no longer allow edits to an old message.
                self.message_id = None
        if not self.message_id:
            result = self.telegram.call("sendMessage", **payload)
            self.message_id = result.get("message_id")
            if not isinstance(self.message_id, int) or self.message_id <= 0:
                return
        now = time.monotonic()
        sessions = self.app.menus
        while sessions and (len(sessions) >= MAX_SESSIONS or next(iter(sessions.values())).expires <= now):
            sessions.popitem(last=False)
        sessions[self.actor] = Session(self.message_id, now + MENU_TTL, actions, prompt)

    def home(self, note=None):
        role = "Владелец" if self.owner else "Администратор" if self.admin else "Пользователь"
        rows = [[("📱 Мои устройства", "devices"), ("🔗 Привязать", "pair")]]
        if self.admin:
            rows.append([("🛡 Модерация", "moderation"), ("🎵 Музыка", "music")])
        if self.owner:
            rows.append([("🏅 Бейджи", "badges"), ("👥 Команда", "team")])
        rows.append([("Все команды", "help")])
        title = f"YuGram · {role}\nВаш ID {self.actor}"
        self.show(f"{note}\n\n{title}" if note else title, rows)

    def page(self, page, value=None, note=None):
        parent = PARENT.get(page, page)
        if (parent in ("team", "badges") and not self.owner) or (
            parent in ("moderation", "music") and not self.admin
        ):
            return self.home("Нет прав на это действие.")
        if page == "home":
            return self.home(note)
        if page == "help":
            return self.show(self.app.command(self.actor, ["/help"]), [[HOME]])
        if page == "devices":
            with self.app.lock:
                devices = sorted(self.app.devices(self.actor))
            offset = min(value or 0, max(0, (len(devices) - 1) // 6 * 6))
            title = "Мои устройства\nВыберите устройство для отвязки." if devices else "Нет привязанных устройств."
            rows = [[("Отвязать " + code, "unlink", code)] for code in devices[offset:offset + 6]]
            nav = []
            if offset:
                nav.append(("‹ Ранее", "devices", offset - 6))
            if offset + 6 < len(devices):
                nav.append(("Далее ›", "devices", offset + 6))
            if nav:
                rows.append(nav)
            rows.append([("🔗 Привязать", "pair")])
        elif page == "moderation":
            title = "Модерация YuGram\nПо ID блокируются все привязанные устройства."
            rows = [[("Заблокировать", "ban"), ("Разблокировать", "unban")],
                    [("Найти устройства по ID", "lookup")]]
        elif page == "team":
            title = "Команда YuGram\nБейдж администратора выдаётся отдельно."
            rows = [[("Назначить", "admin:on"), ("Снять права", "admin:off")]]
        elif page == "badges":
            title = "Бейджи YuGram\nПри выдаче ID и роль станут публичными. Требуется привязка устройства."
            rows = [[("✈️ Владелец", "badge:owner", str(self.actor)), ("✈️ Администратор", "badge:admin")],
                    [("{} Разработчик", "badge:coder"), ("Снять бейдж", "badge:off")]]
        elif page == "music":
            with self.app.lock:
                active = self.app.scalar("SELECT 1 FROM music WHERE id=1")
            title = "Музыка на экране бана\n" + ("MP3 установлен." if active else "Музыка отключена.")
            rows = [[("Заменить MP3" if active else "Загрузить MP3", "upload")]]
            if active:
                rows.append([("Удалить MP3", "music_off")])
        elif page in PARENT:
            return self.action(page, value, note)
        else:
            return self.home()
        self.show(f"{note}\n\n{title}" if note else title, rows + [[HOME]])

    def action(self, step, target, note=None):
        parent = PARENT[step]
        back = [[("‹ Отмена", parent), HOME]]
        if target is None and step != "music_off":
            if step == "pair":
                title = "Откройте настройки YuGram на своём устройстве и пришлите код привязки из 8 символов."
            elif step == "upload":
                title = "Пришлите MP3 до 10 МиБ без подписи. Музыку услышат все заблокированные пользователи."
            else:
                kind = "ID пользователя или код устройства" if step in ("ban", "unban") else "числовой Telegram ID"
                title = f"{LABELS[step]}\nПришлите {kind}."
            return self.show(f"{note}\n\n{title}" if note else title, back, prompt=step)
        if step in ("pair", "lookup"):
            return self.execute(step, target)
        detail = LABELS[step]
        if step in ("upload", "music_off"):
            detail += " для всех заблокированных устройств"
        elif step in ("ban", "unban"):
            detail += f" устройство {target}" if len(target) == 16 else f" все устройства ID {target}"
        elif step == "unlink":
            detail += f" {target}"
        elif step.startswith("admin:"):
            verb = "Назначить администратором" if step == "admin:on" else "Снять права администратора у"
            detail = f"{verb} пользователя с ID {target}"
        else:
            detail += f" для ID {target}"
        question = detail + "?"
        if step == "unlink":
            question += "\nПри отвязке последнего устройства бейдж исчезнет. Блокировка сохранится."
        elif step == "admin:off":
            question += "\nБейдж администратора тоже будет снят."
        elif step.startswith("badge:") and step != "badge:off":
            question += "\nID и роль будут видны пользователям YuGram."
        self.show(question, [[("Подтвердить", "confirm", step, target)]] + back)

    def input(self, step, text, media):
        if step == "upload":
            if not media or not media.get("file_id") or media.get("file_size", 0) > LIMIT:
                return self.page(step, note="Нужен MP3 до 10 МиБ.")
            return self.page(step, {"file_id": media["file_id"], "file_size": media.get("file_size", 0)})
        if step == "pair":
            valid = re.fullmatch("[A-HJ-NP-Z2-9]{8}", text, re.ASCII | re.IGNORECASE)
        elif step in ("ban", "unban"):
            text = text.lower()
            valid = re.fullmatch("[a-f0-9]{16}|[1-9][0-9]{0,14}", text)
        else:
            valid = re.fullmatch("[1-9][0-9]{0,15}", text)
        if not valid or media:
            return self.page(step, note="Проверьте формат и попробуйте ещё раз.")
        return self.page(step, text)

    def execute(self, step, target):
        # Authorization is rechecked inside the same handlers used by slash commands.
        if step == "upload":
            try:
                result = self.app.save_audio(self.actor, target, self.telegram.download)
            except (OSError, RuntimeError):
                result = "Не удалось загрузить MP3. Повторите позже."
        else:
            name, _, value = step.partition(":")
            args = ["/devices" if name == "lookup" else "/" + name]
            if target:
                args.append(target)
            if value:
                args.append(value)
            result = self.app.command(self.actor, args)
        self.page(PARENT[step], note=result)


def callback(telegram, app, query):
    message = query.get("message", {})
    actor = private_actor(query.get("from", {}), message.get("chat", {}))
    session = app.menus.get(actor)
    data = query.get("data")
    if (not session or session.expires <= time.monotonic() or session.message_id != message.get("message_id")
            or not isinstance(data, str) or data not in session.actions):
        telegram.call("answerCallbackQuery", callback_query_id=query["id"], text="Меню устарело. Откройте /menu.")
        return
    telegram.call("answerCallbackQuery", callback_query_id=query["id"])
    del app.menus[actor]
    menu = Menu(telegram, app, actor, session.message_id)
    page, *args = session.actions[data]
    if page == "confirm":
        menu.execute(*args)
    else:
        menu.page(page, *args)


def handle(telegram, app, message):
    actor = private_actor(message.get("from", {}), message.get("chat", {}))
    if not actor:
        return
    text = (message.get("text") or "").strip()
    media = message.get("audio") or message.get("document")
    fields = (text or message.get("caption") or "").split()
    command = bool(fields and fields[0].startswith("/"))
    if not command and not text and not media:
        return
    menu = Menu(telegram, app, actor)
    session = app.menus.pop(actor, None)
    if not command and session and session.prompt:
        if session.expires <= time.monotonic():
            return menu.home("Время ожидания истекло. Выберите действие снова.")
        return menu.input(session.prompt, text, media)
    if not command:
        return menu.home()
    fields[0] = fields[0].split("@")[0].lower()
    if len(fields) == 1 and fields[0] in ("/start", "/menu", "/cancel"):
        return menu.home()
    if fields == ["/help"]:
        return menu.page("help")
    if fields == ["/music"] and media:
        return menu.execute("upload", media)
    menu.home(app.command(actor, fields))


def poll(telegram, app):
    offset = 0
    delay = 1
    while True:
        try:
            if not app.bot_username:
                username = telegram.call("getMe").get("username", "")
                if not re.fullmatch(r"[A-Za-z0-9_]{5,32}", username):
                    raise RuntimeError("Invalid bot username")
                app.bot_username = username
            updates = telegram.call(
                "getUpdates", offset=offset, allowed_updates='["message","callback_query"]',
                timeout=25 if app.last_poll else 0,
            )
            app.last_poll = time.monotonic()
            delay = 1
            for update in updates:
                offset = update["update_id"] + 1
                try:
                    if "callback_query" in update:
                        callback(telegram, app, update["callback_query"])
                    elif "message" in update:
                        handle(telegram, app, update["message"])
                except Exception:
                    # Bot API exceptions can contain a URL with the token.
                    print("Could not process a bot update", flush=True)
        except Exception:
            print("Bot polling failed. Check token, connectivity and webhook settings.", flush=True)
            time.sleep(delay)
            delay = min(delay * 2, 30)
