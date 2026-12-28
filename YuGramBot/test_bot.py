import io
import json
import tempfile
import time
import unittest
from unittest.mock import Mock, patch

from bot import LIMIT, Telegram, handle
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
