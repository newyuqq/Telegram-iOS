"""Private Telegram Bot API transport for the YuGram moderation service."""

import io
import json
import re
import time
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from mutagen import MutagenError
from mutagen.mp3 import MP3

LIMIT = 10 * 1024 * 1024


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


def handle(telegram, app, message):
    sender = message.get("from", {})
    actor = sender.get("id")
    chat = message.get("chat", {})
    if not actor or sender.get("is_bot") or chat.get("type") != "private" or chat.get("id") != actor:
        return
    fields = (message.get("text") or message.get("caption") or "").split()
    if not fields:
        return
    fields[0] = fields[0].split("@")[0].lower()
    media = message.get("audio") or message.get("document")
    if media and fields == ["/music"]:
        try:
            response = app.save_audio(actor, media, telegram.download)
        except OSError:
            response = "Не удалось загрузить MP3. Повторите позже."
    else:
        response = app.command(actor, fields)
    telegram.call("sendMessage", chat_id=actor, text=response[:4096])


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
                "getUpdates", offset=offset, allowed_updates='["message"]',
                timeout=25 if app.last_poll else 0,
            )
            app.last_poll = time.monotonic()
            delay = 1
            for update in updates:
                offset = update["update_id"] + 1
                try:
                    handle(telegram, app, update.get("message", {}))
                except Exception:
                    # Bot API exceptions can contain a URL with the token.
                    print("Could not process a bot update", flush=True)
        except Exception:
            print("Bot polling failed. Check token, connectivity and webhook settings.", flush=True)
            time.sleep(delay)
            delay = min(delay * 2, 30)
