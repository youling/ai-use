"""Offline checks. No real profile, network, npm install or login item needed."""
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import bili


class InstallerTest(unittest.TestCase):
    def setUp(self):
        self.s = dict(url="http://localhost:8787/bili/https://chatgpt.com/backend-api/codex",
                      proxy="http://127.0.0.1:8787", node=r"C:\Program Files\node.exe",
                      mcp=r"C:\目录 A\dist\mcp.js")
        env = patch.dict(os.environ, {}, clear=True)
        env.start()
        self.addCleanup(env.stop)

    def test_roundtrip(self):
        for old in (b"", b"# keep", b'model = "abc"\r\n[projects.x]\r\ntrust_level="trusted"',
                    b'[mcp_servers]\n', b'[mcp_servers.other]\ncommand="node"\n'):
            with self.subTest(old=old):
                new = bili.edit(old, self.s)
                self.assertEqual(bili.parse(new)["openai_base_url"], self.s["url"])
                self.assertEqual(bili.edit(new, self.s, remove=True), old)

    def test_keep_new_projects(self):
        more = b'\n[projects.y]\ntrust_level="untrusted"\n'
        old = b'# local\n'
        new = bili.edit(old, self.s)
        self.assertEqual(bili.edit(new + more, self.s, remove=True), old + more)

    def test_conflicts(self):
        for raw in (b'openai_base_url="other"', b'[mcp_servers.bili]', b'profile="other"',
                    b'model_provider="other"', b'[model_providers.openai]'):
            with self.assertRaises(RuntimeError):
                bili.edit(raw, self.s)
        with patch.dict(os.environ, {"OPENAI_BASE_URL": "other"}), self.assertRaises(RuntimeError):
            bili.edit(b"", self.s)

    def test_refuse_drift(self):
        new = bili.edit(b"", self.s)
        for changed in (new.replace(b"8787", b"8788"), new + b'EXTRA = "new"\n'):
            with self.assertRaises(RuntimeError):
                bili.edit(changed, self.s, remove=True)

    def test_concurrent_edit(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "config.toml"
            path.write_bytes(b"# other")
            with self.assertRaises(RuntimeError):
                bili.replace(path, b"# original", b"# replacement")
            self.assertEqual(path.read_bytes(), b"# other")

    def test_health_cannot_use_other_process(self):
        with patch.object(bili, "fetch", return_value={"ok": True, "pid": 2, "version": bili.VERSION}):
            with self.assertRaises(RuntimeError):
                bili.health(self.s, 1)

    def test_pinned_source(self):
        packages = json.loads((bili.SOURCE / "package-lock.json").read_bytes())["packages"]
        self.assertEqual(packages[""]["dependencies"]["billion-context"], bili.VERSION)
        self.assertEqual(packages["node_modules/billion-context"]["version"], bili.VERSION)
        for key, info in packages.items():
            if key:
                self.assertTrue(info["resolved"].startswith("https://registry.npmjs.org/"))
                self.assertTrue(info["integrity"].startswith("sha512-"))


if __name__ == "__main__":
    unittest.main()
