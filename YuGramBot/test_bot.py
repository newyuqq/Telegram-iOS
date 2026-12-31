import io
import json
import tempfile
import time
import unittest
from unittest.mock import Mock, patch
from urllib.error import HTTPError

from bot import LIMIT, Telegram, callback, handle, poll
from server import Moderation

OWNER, ADMIN, USER = 10, 20, 30
AUTH = "Bearer " + "a" * 64
OTHER = "Bearer " + "b" * 64


class Tests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = directory.name + "/test.sqlite3"
        self.app = Moderation(self.path, OWNER)
        self.addCleanup(lambda: self.app.db.close())

    def command(self, actor, text):
        return self.app.command(actor, text.split())

    def api(self, path="status", auth=AUTH, expected=200):
        method = "POST" if path == "pair" else "GET"
        env = {"REQUEST_METHOD": method, "PATH_INFO": "/v1/" + path, "HTTP_AUTHORIZATION": auth}
        respond = Mock()
        data = b"".join(self.app(env, respond))
        status, headers = respond.call_args.args
        self.assertEqual(int(status.split()[0]), expected)
        self.assertEqual(dict(headers)["Cache-Control"], "private, no-store")
        return data if dict(headers)["Content-Type"] == "audio/mpeg" else json.loads(data)

    def pair(self, actor, auth=AUTH):
        code = self.api("pair", auth)["pair_code"]
        self.command(actor, "/pair " + code)
        self.assertEqual(self.api(auth=auth)["user_id"], actor)

    def test_auth_and_no_anonymous_registration(self):
        status = self.api()
        self.assertFalse(status["banned"])
        self.assertEqual(self.app.scalar("SELECT COUNT(*) FROM links"), 0)
        for auth in ("", AUTH + "z", "Bearer " + status["device"]):
            for path in ("status", "pair", "badges", "music.mp3"):
                self.api(path, auth, 401)
        self.assertFalse(self.app.api("GET", "/health", "")[1]["bot"])
        self.app.last_poll = time.monotonic()
        self.assertTrue(self.app.api("GET", "/health", "")[1]["bot"])

    def test_pairing_identifies_bot_without_exposing_credentials(self):
        self.app.bot_username = "ExampleYuGramBot"
        for path in ("status", "pair"):
            status = self.api(path)
            self.assertEqual(status["bot_username"], "ExampleYuGramBot")
            self.assertNotIn("token", status)
            self.assertNotIn(AUTH[7:], json.dumps(status))

    def test_expiring_single_use_code(self):
        code = self.api("pair")["pair_code"]
        self.assertIsNone(self.api()["pair_code"])
        self.api("pair")
        self.command(ADMIN, "/pair " + code)
        self.assertIsNone(self.api()["user_id"])
        code = self.api("pair")["pair_code"]
        with patch("server.time.monotonic", return_value=time.monotonic() + 301):
            self.command(ADMIN, "/pair " + code)
        self.assertIsNone(self.api()["user_id"])
        self.command(USER, "/pair " + code)
        self.assertIsNone(self.api()["user_id"])
        self.pair(USER)
        self.command(ADMIN, "/pair " + self.api("pair")["pair_code"])
        self.assertEqual(self.api()["user_id"], USER)

    def test_ban_persists_after_unlink_and_server_restart(self):
        self.pair(USER)
        device = self.api()["device"]
        self.command(USER, "/ban " + device)
        self.assertFalse(self.api()["banned"])
        self.command(OWNER, "/admin 20 on")
        self.command(ADMIN, "/ban 30")
        self.command(USER, "/unlink " + device)
        self.app.db.close()
        self.app = Moderation(self.path, OWNER)
        self.assertIsNone(self.api()["user_id"])
        self.assertTrue(self.api()["banned"])
        self.api("pair", expected=403)
        self.assertFalse(self.api(auth=OTHER)["banned"])
        self.command(ADMIN, "/unban " + device)
        self.assertFalse(self.api()["banned"])

    def test_public_badges_and_admin_revocation(self):
        self.pair(ADMIN)
        self.pair(OWNER, OTHER)
        self.command(USER, "/admin 30 on")
        self.command(USER, "/badge 20 coder")
        self.command(OWNER, "/badge 20 owner")
        self.command(OWNER, "/badge 20 admin")
        self.assertFalse(self.app.admin(USER))
        self.assertEqual(self.api("badges")["badges"], {})
        self.command(OWNER, "/admin 20 on")
        self.command(OWNER, "/badge 20 admin")
        self.command(OWNER, "/badge 10 owner")
        self.command(ADMIN, "/badge 10 off")
        self.command(ADMIN, "/ban " + self.api(auth=OTHER)["device"])
        self.assertFalse(self.api(auth=OTHER)["banned"])
        self.assertEqual(self.api("badges")["badges"], {"10": "owner", "20": "admin"})
        self.command(OWNER, "/admin 20 off")
        self.assertFalse(self.app.admin(ADMIN))
        self.assertIsNone(self.api()["badge"])
        self.command(OWNER, "/badge 20 coder")
        self.assertEqual(self.api()["badge"], "coder")
        self.assertFalse(self.app.admin(ADMIN))
        self.command(OWNER, "/badge 20 off")
        self.assertIsNone(self.api()["badge"])

    def test_commands_only_from_private_sender(self):
        telegram = Mock()
        message = {"chat": {"id": 10, "type": "group"}, "from": {"id": 10}, "text": "/admin 20 on"}
        handle(telegram, self.app, message)
        message["chat"] = {"id": 30, "type": "private"}
        handle(telegram, self.app, message)
        self.assertFalse(self.app.admin(ADMIN))
        telegram.call.assert_not_called()
        message["chat"]["id"] = 10
        handle(telegram, self.app, message)
        self.assertTrue(self.app.admin(ADMIN))

    def test_music_only_for_banned_devices(self):
        telegram = Mock()
        telegram.download.return_value = b"mock payload"
        message = {"caption": "/music", "audio": {"file_id": "example"}}
        for actor in (USER, OWNER):
            handle(telegram, self.app, dict(message, chat={"id": actor, "type": "private"}, **{"from": {"id": actor}}))
        telegram.download.assert_called_once()
        self.api("music.mp3", expected=404)
        self.command(OWNER, "/ban " + self.api()["device"])
        self.assertTrue(self.api()["music"])
        self.assertEqual(self.api("music.mp3"), b"mock payload")
        self.api("music.mp3", OTHER, 404)
        self.command(USER, "/music_off")
        self.assertTrue(self.api()["music"])
        self.command(OWNER, "/music_off")
        self.assertFalse(self.api()["music"])

    def test_rejects_invalid_audio(self):
        telegram = Telegram("123:placeholder")
        with patch.object(telegram, "call", return_value={"file_path": "audio/test.mp3"}) as call:
            self.assertIsNone(telegram.download({"file_size": LIMIT + 1}))
            call.assert_not_called()
            with patch("bot.urlopen", return_value=io.BytesIO(b"junk")):
                self.assertIsNone(telegram.download({"file_id": "example"}))


class MenuTests(unittest.TestCase):
    """Exercise serialized keyboards exactly as Telegram returns their opaque button IDs."""

    def setUp(self):
        self.app = Moderation(":memory:", OWNER)
        self.addCleanup(self.app.db.close)
        self.telegram = Mock()
        self.telegram.call.return_value = {"message_id": 123}
        self.actor = OWNER

    def send(self, text="", **media):
        handle(self.telegram, self.app, {"from": {"id": self.actor},
               "chat": {"id": self.actor, "type": "private"}, "text": text, **media})

    def buttons(self):
        payload = self.telegram.call.call_args.kwargs
        rows = json.loads(payload["reply_markup"])["inline_keyboard"]
        self.assertEqual(payload["chat_id"], self.actor)
        self.assertTrue(rows and all(rows))
        buttons = {button["text"]: button["callback_data"] for row in rows for button in row}
        self.assertTrue(all(1 <= len(key.encode()) <= 64 for key in buttons.values()))
        return buttons

    def query(self, label):
        return {"id": "abc", "from": {"id": self.actor}, "data": self.buttons()[label],
                "message": {"message_id": 123, "chat": {"id": self.actor, "type": "private"}}}

    def press(self, label):
        callback(self.telegram, self.app, self.query(label))
        self.assertEqual(self.telegram.call.call_args_list[-2].args[0], "answerCallbackQuery")
        self.assertEqual(self.telegram.call.call_args.args[0], "editMessageText")

    def pair(self, user, auth=AUTH):
        status = self.app.api("POST", "/v1/pair", auth)[1]
        self.app.command(user, ["/pair", status["pair_code"]])
        return status["device"]

    def test_private_role_menus_and_navigation(self):
        self.app.command(OWNER, ["/admin", str(ADMIN), "on"])
        for self.actor in (OWNER, ADMIN, USER):
            self.send("/start")
            keys = self.buttons()
            self.assertIn("📱 Мои устройства", keys)
            self.assertEqual("👥 Команда" in keys, self.actor == OWNER)
            self.assertEqual("🏅 Бейджи" in keys, self.actor == OWNER)
            self.assertEqual("🛡 Модерация" in keys, self.actor != USER)
            self.assertEqual("🎵 Музыка" in keys, self.actor != USER)
            self.press("Все команды")
            self.assertIn("/pair", self.telegram.call.call_args.kwargs["text"])
            self.press("⌂ Главное меню")
            self.assertEqual(keys.keys(), self.buttons().keys())
            self.assertNotEqual(keys, self.buttons())

    def test_pair_unlink_confirm_cancel_and_page(self):
        self.actor = USER
        status = self.app.api("POST", "/v1/pair", AUTH)[1]
        self.send("/menu")
        self.press("🔗 Привязать")
        self.send("bad format")
        self.assertIn("формат", self.telegram.call.call_args.kwargs["text"])
        self.send(status["pair_code"].lower())
        device = status["device"]
        self.assertEqual([device], self.app.devices(USER))
        self.press("Отвязать " + device)
        self.press("‹ Отмена")
        self.assertEqual([device], self.app.devices(USER))
        self.press("Отвязать " + device)
        self.press("Подтвердить")
        self.assertEqual([], self.app.devices(USER))
        for n in "1234567":
            self.pair(USER, "Bearer " + n * 64)
        self.send("/start")
        self.press("📱 Мои устройства")
        first = self.buttons().keys()
        self.press("Далее ›")
        self.assertEqual(sum(b.startswith("Отвязать") for b in self.buttons()), 1)
        self.press("‹ Ранее")
        self.assertEqual(first, self.buttons().keys())

    def test_team_and_badges_reuse_command_checks(self):
        self.pair(OWNER)
        self.pair(ADMIN, OTHER)
        self.send("/menu")
        self.press("🏅 Бейджи")
        self.press("✈️ Владелец")
        self.press("Подтвердить")
        self.press("✈️ Администратор")
        self.send(str(ADMIN))
        self.press("Подтвердить")
        self.assertIn("Сначала назначьте", self.telegram.call.call_args.kwargs["text"])
        self.press("⌂ Главное меню")
        self.press("👥 Команда")
        self.press("Назначить")
        self.send(str(ADMIN))
        self.assertFalse(self.app.admin(ADMIN))
        self.press("Подтвердить")
        self.assertTrue(self.app.admin(ADMIN))
        self.press("⌂ Главное меню")
        self.press("🏅 Бейджи")
        self.press("✈️ Администратор")
        self.send(str(ADMIN))
        self.press("Подтвердить")
        badges = lambda: self.app.api("GET", "/v1/badges", AUTH)[1]["badges"]
        self.assertEqual(badges(), {OWNER: "owner", ADMIN: "admin"})
        self.press("⌂ Главное меню")
        self.press("👥 Команда")
        self.press("Снять права")
        self.send(str(ADMIN))
        self.press("Подтвердить")
        self.assertFalse(self.app.admin(ADMIN))
        self.assertEqual(badges(), {OWNER: "owner"})
        self.press("⌂ Главное меню")
        self.press("🏅 Бейджи")
        for label, role in (("{} Разработчик", "coder"), ("Снять бейдж", None)):
            self.press(label)
            self.send(str(ADMIN))
            self.press("Подтвердить")
            self.assertEqual(badges().get(ADMIN), role)

    def test_admin_lookup_ban_unban_and_revocation(self):
        device = self.pair(USER)
        self.app.command(OWNER, ["/admin", str(ADMIN), "on"])
        self.actor = ADMIN
        self.send("/start")
        self.press("🛡 Модерация")
        self.press("Найти устройства по ID")
        self.send(str(USER))
        self.assertIn(device, self.telegram.call.call_args.kwargs["text"])
        self.press("Заблокировать")
        self.send(str(USER))
        self.assertFalse(self.app.banned(device))
        self.press("Подтвердить")
        self.assertTrue(self.app.banned(device))
        self.press("Разблокировать")
        self.send(device.upper())
        self.press("Подтвердить")
        self.assertFalse(self.app.banned(device))
        self.press("Заблокировать")
        self.send(device)
        self.app.command(OWNER, ["/admin", str(ADMIN), "off"])
        self.press("Подтвердить")
        self.assertFalse(self.app.banned(device))
        self.assertNotIn("🛡 Модерация", self.buttons())

    def test_music_upload_replacement_and_removal(self):
        self.send("/start")
        self.press("🎵 Музыка")
        self.press("Загрузить MP3")
        self.send(document={"file_id": "huge", "file_size": LIMIT + 1})
        self.assertIn("10 МиБ", self.telegram.call.call_args.kwargs["text"])
        self.send(audio={"file_id": "small", "file_size": 33, "performer": "private"})
        self.telegram.download.assert_not_called()
        self.telegram.download.return_value = b"data"
        self.press("Подтвердить")
        self.telegram.download.assert_called_once_with({"file_id": "small", "file_size": 33})
        self.assertIn("Заменить MP3", self.buttons())
        self.press("Удалить MP3")
        self.press("‹ Отмена")
        self.assertEqual(self.app.scalar("SELECT data FROM music"), b"data")
        self.press("Удалить MP3")
        self.press("Подтвердить")
        self.assertIsNone(self.app.scalar("SELECT data FROM music"))

    def test_revocation_during_music_download(self):
        self.app.command(OWNER, ["/admin", str(ADMIN), "on"])

        def download(_):
            self.app.command(OWNER, ["/admin", str(ADMIN), "off"])
            return b"data"

        self.assertIn("Нет прав", self.app.save_audio(ADMIN, {}, download))
        self.assertIsNone(self.app.scalar("SELECT data FROM music"))

    def test_reject_forged_wrong_chat_expired_and_replayed_confirmation(self):
        self.send("/start")
        self.press("👥 Команда")
        self.press("Назначить")
        self.send(str(USER))
        valid = self.query("Подтвердить")
        for query in (
            {**valid, "data": "/admin 30 on"},
            {**valid, "from": {"id": USER}},
            {**valid, "from": {"id": OWNER, "is_bot": True}},
            {**valid, "message": {"chat": {"id": OWNER, "type": "group"}, "message_id": 123}},
            {**valid, "message": {**valid["message"], "message_id": 99}},
            {**valid, "message": {}},
        ):
            callback(self.telegram, self.app, query)
            self.assertEqual(self.telegram.call.call_args.args[0], "answerCallbackQuery")
            self.assertIn("/menu", self.telegram.call.call_args.kwargs["text"])
            self.assertFalse(self.app.admin(USER))
        callback(self.telegram, self.app, valid)
        self.assertTrue(self.app.admin(USER))
        self.app.command(OWNER, ["/admin", str(USER), "off"])
        callback(self.telegram, self.app, valid)
        self.assertFalse(self.app.admin(USER))
        self.send("/menu")
        self.press("👥 Команда")
        self.press("Назначить")
        self.send(str(USER))
        expired = self.query("Подтвердить")
        with patch("bot.time.monotonic", return_value=time.monotonic() + 301):
            callback(self.telegram, self.app, expired)
        self.assertFalse(self.app.admin(USER))

    def test_cancel_and_expiry_clear_pending_inputs(self):
        self.send("/menu")
        self.press("👥 Команда")
        self.press("Назначить")
        self.send("/cancel")
        self.send(str(USER))
        self.assertNotIn("Подтвердить", self.buttons())
        self.press("👥 Команда")
        self.press("Назначить")
        with patch("bot.time.monotonic", return_value=time.monotonic() + 301):
            self.send(str(USER))
        self.assertNotIn("Подтвердить", self.buttons())
        self.assertFalse(self.app.admin(USER))

    def test_edit_falls_back_to_new_message(self):
        self.send("/start")
        query = self.query("Все команды")
        self.telegram.call.side_effect = [True, HTTPError("", 400, "", None, None), {"message_id": 9876}]
        callback(self.telegram, self.app, query)
        self.assertEqual(self.telegram.call.call_args.args[0], "sendMessage")
        self.assertEqual(self.app.menus[OWNER].message_id, 9876)

    def test_poll_dispatches_callbacks_and_advances_offset(self):
        self.send("/menu")
        update = {"update_id": 789, "callback_query": self.query("Все команды")}
        self.telegram.call.reset_mock()
        self.telegram.call.side_effect = [{"username": "SampleYuGramBot"}, [update], True, True, KeyboardInterrupt()]
        with self.assertRaises(KeyboardInterrupt):
            poll(self.telegram, self.app)
        calls = self.telegram.call.call_args_list
        self.assertEqual([entry.args[0] for entry in calls],
                         ["getMe", "getUpdates", "answerCallbackQuery", "editMessageText", "getUpdates"])
        self.assertEqual(json.loads(calls[1].kwargs["allowed_updates"]), ["message", "callback_query"])
        self.assertEqual(calls[-1].kwargs["offset"], 790)
