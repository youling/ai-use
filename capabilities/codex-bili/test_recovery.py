"""Offline fault injection against the actual install/rollback commands."""
from contextlib import ExitStack, redirect_stdout
from io import StringIO
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import bili


class RecoveryTest(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        folder = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        self.config = folder / "config.toml"
        self.original = b'# owned by user\nmodel = "example"\n'
        self.config.write_bytes(self.original)
        self.root = folder / "data"
        self.state = self.root / "active.json"
        self.registration = None
        self.listener = None
        self.fail_delete = self.fail_stop = False
        self.stops = 0
        self.check_hook = lambda s: None
        stack.enter_context(redirect_stdout(StringIO()))
        stack.enter_context(patch.dict(os.environ, {}, clear=True))
        stack.enter_context(patch.object(sys, "platform", "win32"))
        stack.enter_context(patch.object(sys, "executable", str(folder / "python.exe")))
        (folder / "pythonw.exe").touch()
        stack.enter_context(patch.object(bili.shutil, "which", side_effect=lambda name: name))
        stack.enter_context(patch.object(bili.socket, "getaddrinfo",
                                         return_value=[(0, 0, 0, "", ("127.0.0.1", 8787))]))
        stack.enter_context(patch.object(bili.sp, "check_output", return_value=b"24"))
        stack.enter_context(patch.object(bili.sp, "run", side_effect=self.npm))
        stack.enter_context(patch.multiple(
            bili, ROOT=self.root, CONFIG=self.config, login=lambda: None,
            startup=self.startup, start=self.start, powershell=self.shell,
            check=lambda s: self.check_hook(s)))

    def npm(self, args, cwd, **kwargs):
        self.assertEqual(json.loads(self.state.read_bytes())["phase"], "preparing")
        dist = Path(cwd) / "node_modules/billion-context/dist"
        dist.mkdir(parents=True)
        for name in ("index.js", "mcp.js"):
            (dist / name).touch()

    def shell(self, script, s, pid=0):
        if "Select-Object -ExpandProperty ProcessId" in script:
            return "42" if self.listener == "ours" else ""
        if not pid:
            return {"ours": "42", "foreign": "busy", None: ""}[self.listener]
        self.assertEqual((self.listener, pid), ("ours", 42))
        self.stops += 1
        if self.fail_stop:
            raise TimeoutError("stop")
        self.listener = None

    def start(self, s):
        self.listener = "ours"

    def startup(self, value=None):
        if value is None:
            return self.registration
        expected, new = value
        self.assertEqual(expected, self.registration)
        if new is None and self.fail_delete:
            raise PermissionError("login")
        self.registration = new

    def command(self, action):
        with patch.object(sys, "argv", ["bili.py", action]):
            bili.main()

    def test_concurrent_write_then_check_failure(self):
        extra = b'\n[projects.new]\ntrust_level="untrusted"\n'

        def fail(s):
            with self.config.open("ab") as f:
                f.write(extra)
            raise RuntimeError("MCP failed")

        self.check_hook = fail
        with self.assertRaises(RuntimeError):
            self.command("install")
        self.assertEqual(self.config.read_bytes(), self.original + extra)
        self.assertIsNone(self.registration)
        self.assertIsNone(self.listener)
        self.command("rollback")

    def test_retry_login_removal(self):
        self.command("install")
        self.fail_delete = True
        with self.assertRaises(PermissionError):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.assertEqual(self.config.read_bytes(), self.original)
        self.fail_delete = False
        self.command("rollback")
        self.command("rollback")
        self.assertIsNone(self.registration)
        self.assertIsNone(self.listener)
        self.command("install")

    def test_retry_stop(self):
        self.command("install")
        self.fail_stop = True
        with self.assertRaises(TimeoutError):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.assertIsNone(self.registration)
        self.assertEqual(self.config.read_bytes(), self.original)
        new = b'openai_base_url = "https://example.org"\n'
        self.config.write_bytes(new + self.original)
        self.fail_stop = False
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), new + self.original)
        self.assertIsNone(self.listener)
        self.assertFalse(self.state.exists())

    def test_foreign_listener_survives(self):
        self.command("install")
        self.listener = "foreign"
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)
        self.assertIsNone(self.registration)
        self.assertFalse(self.state.exists())
        self.assertEqual(self.listener, "foreign")
        self.assertEqual(self.stops, 0)

    def interrupt_after_replace(self):
        commit = bili.replace

        def interrupt(path, before, after):
            commit(path, before, after)
            if path == self.config:
                raise KeyboardInterrupt()

        # Simulate process death: no exception handler has a chance to clean up.
        with patch.object(bili, "replace", interrupt), patch.object(bili, "rollback"):
            with self.assertRaises(KeyboardInterrupt):
                self.command("install")
        self.assertEqual(json.loads(self.state.read_bytes())["phase"], "writing")
        self.assertIn(b"openai_base_url", self.config.read_bytes())

    def test_abrupt_exit_after_replace(self):
        self.interrupt_after_replace()
        with self.assertRaisesRegex(RuntimeError, "rollback"):
            self.command("install")
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)
        self.assertIsNone(self.listener)

    def test_mcp_removed_after_interrupted_write(self):
        self.interrupt_after_replace()
        s = json.loads(self.state.read_bytes())
        self.config.write_bytes(self.config.read_bytes().removesuffix(bili.blocks(s)[1]))
        self.assertNotIn("mcp_servers", bili.parse(self.config.read_bytes()))
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)
        self.assertIsNone(self.listener)
        self.assertFalse(self.state.exists())

    def restore_after_timeout(self):
        self.command("install")
        installed = self.config.read_bytes()
        self.fail_stop = True
        with self.assertRaises(TimeoutError):
            self.command("rollback")
        self.assertEqual(json.loads(self.state.read_bytes())["phase"], "stopping")
        backup, = [p for p in self.config.parent.glob("config.toml.bak.*")
                   if p.read_bytes() == installed]
        self.config.write_bytes(backup.read_bytes())
        self.fail_stop = False

    def test_restore_backup_during_rollback(self):
        self.restore_after_timeout()
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)
        self.assertIsNone(self.listener)
        self.assertFalse(self.state.exists())

    def test_mcp_only_restore_allows_reinstall(self):
        self.restore_after_timeout()
        s = json.loads(self.state.read_bytes())
        head, _ = bili.blocks(s)
        self.config.write_bytes(self.config.read_bytes().removeprefix(head))
        d = bili.parse(self.config.read_bytes())
        self.assertNotIn("openai_base_url", d)
        self.assertIn("bili", d["mcp_servers"])
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)
        self.assertIsNone(self.registration)
        self.assertIsNone(self.listener)
        self.assertFalse(self.state.exists())
        self.command("install")
        self.command("rollback")

    def test_only_mcp_without_surrounding_blank_lines(self):
        self.restore_after_timeout()
        s = json.loads(self.state.read_bytes())
        self.config.write_bytes(bili.blocks(s)[1].strip().replace(b"\n", b"\r\n"))
        self.command("rollback")
        self.assertEqual(bili.parse(self.config.read_bytes()), {})
        self.assertFalse(self.state.exists())

    def test_modified_mcp_keeps_record_and_service(self):
        self.restore_after_timeout()
        s = json.loads(self.state.read_bytes())
        changed = self.original + bili.blocks(s)[1] + b'EXTRA = "user"\n'
        self.config.write_bytes(changed)
        with self.assertRaisesRegex(RuntimeError, "Bili settings changed"):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.assertEqual(self.config.read_bytes(), changed)
        self.assertEqual(self.listener, "ours")

    def test_mcp_reappears_before_archive(self):
        self.command("install")
        stop = bili.stop

        def restore_mcp(s):
            stop(s)
            self.config.write_bytes(self.original + bili.blocks(s)[1])

        with patch.object(bili, "stop", restore_mcp), self.assertRaisesRegex(RuntimeError, "MCP"):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)

    def test_login_reappears_before_archive(self):
        self.command("install")
        stop = bili.stop

        def restore_login(s):
            stop(s)
            self.registration = s["run"]

        with patch.object(bili, "stop", restore_login), self.assertRaisesRegex(RuntimeError, "login"):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.command("rollback")
        self.assertIsNone(self.registration)

    def test_service_still_running_after_stop(self):
        self.command("install")
        with patch.object(bili, "stop"), self.assertRaisesRegex(RuntimeError, "running"):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.command("rollback")
        self.assertIsNone(self.listener)

    def test_unrecognized_route_format_keeps_service_and_record(self):
        self.interrupt_after_replace()
        s = json.loads(self.state.read_bytes())
        raw = bili.blocks(s)[0].replace(b'"', b"'") + self.original
        self.config.write_bytes(raw)
        with self.assertRaisesRegex(RuntimeError, "route"):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.assertEqual(self.listener, "ours")
        self.assertEqual(self.config.read_bytes(), raw)

    def test_route_reappears_during_listener_lookup(self):
        self.command("install")
        installed = self.config.read_bytes()

        def lookup(s):
            self.config.write_bytes(installed)
            return 42

        with patch.object(bili, "owner", lookup), self.assertRaisesRegex(RuntimeError, "route"):
            self.command("rollback")
        self.assertEqual(self.listener, "ours")
        self.assertTrue(self.state.exists())
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)

    def test_route_reappears_while_stopping(self):
        self.command("install")
        installed = self.config.read_bytes()
        stop = bili.stop

        def restore(s):
            stop(s)
            self.config.write_bytes(installed)

        with patch.object(bili, "stop", restore), self.assertRaisesRegex(RuntimeError, "route"):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)
        self.assertFalse(self.state.exists())

    def test_failed_install_and_failed_auto_recovery(self):
        self.fail_delete = True

        def fail(s):
            self.config.write_bytes(b"# concurrent\n" + self.config.read_bytes())
            raise RuntimeError("check")

        self.check_hook = fail
        with self.assertRaises(PermissionError):
            self.command("install")
        self.assertEqual(self.config.read_bytes(), b"# concurrent\n" + self.original)
        self.assertEqual(json.loads(self.state.read_bytes())["phase"], "removing_login")
        self.fail_delete = False
        self.command("rollback")
        self.assertIsNone(self.registration)
        self.assertIsNone(self.listener)

    def test_config_write_denied_keeps_live_service_and_journal(self):
        self.command("install")
        commit = bili.replace

        def deny(path, before, after):
            if path == self.config:
                raise PermissionError("config locked")
            commit(path, before, after)

        with patch.object(bili, "replace", deny), self.assertRaises(PermissionError):
            self.command("rollback")
        self.assertTrue(self.state.exists())
        self.assertEqual(self.listener, "ours")
        self.assertIsNotNone(self.registration)
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)

    def test_replay_after_side_effect_before_checkpoint(self):
        self.command("install")
        s = json.loads(self.state.read_bytes())
        self.config.write_bytes(self.original)
        self.registration = None
        s.pop("phase")  # pre-journal installation
        self.state.write_text(json.dumps(s), encoding="utf-8")
        self.command("rollback")
        self.assertFalse(self.state.exists())
        self.assertIsNone(self.listener)

    def test_foreign_login_entry_survives(self):
        self.command("install")
        self.registration = "other"
        self.command("rollback")
        self.assertEqual(self.config.read_bytes(), self.original)
        self.assertEqual(self.registration, "other")

    def test_single_writer(self):
        with bili.exclusive(), self.assertRaisesRegex(RuntimeError, "busy"):
            self.command("install")


if __name__ == "__main__":
    unittest.main()
