"""Opt-in Windows acceptance. Uses one real ChatGPT turn. Never runs in CI."""
import argparse
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
from unittest.mock import patch
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bili


def run(root, upstream):
    import winreg

    config = root / ".codex" / "config.toml"
    config.parent.mkdir()
    original = b'# disposable profile\n[projects."example"]\ntrust_level="untrusted"\n'
    config.write_bytes(original)
    key = r"Software\AiUseBiliTest-" + uuid.uuid4().hex
    with socket.socket() as sock:
        sock.bind((bili.HOST, 0))
        port = sock.getsockname()[1]

    real_cli = bili.codex

    def isolated_cli(*args):
        if args[0] == "mcp":
            with patch.dict(os.environ, {"CODEX_HOME": str(config.parent)}):
                return real_cli(*args)
        if args[0] == "exec":
            # Reuse the signed-in CLI without copying credentials or editing its config.
            # Only the disposable request receives these exact installed settings.
            d = bili.parse(config.read_bytes())
            m = d["mcp_servers"]["bili"]
            fields = {"openai_base_url": d["openai_base_url"],
                      "mcp_servers.bili.command": m["command"],
                      "mcp_servers.bili.args": m["args"],
                      "mcp_servers.bili.env.BILI_MCP_PROXY": m["env"]["BILI_MCP_PROXY"]}
            options = []
            for k, v in fields.items():
                options.extend(["-c", k + "=" + json.dumps(v, ensure_ascii=False)])
            return real_cli(*options, *args)
        return real_cli(*args)

    def cli(*args):
        with patch.object(sys, "argv", ["bili.py", *args]):
            bili.main()

    with patch.multiple(bili, ROOT=root / "ai-use/codex-bili", CONFIG=config,
                        RUN=key, codex=isolated_cli):
        try:
            cli("install", "--port", str(port), "--upstream-port", str(upstream))
            cli("install")
            bili.require(len(list(config.parent.glob("config.toml.bak.*"))) == 1,
                         "Reinstall changed config.")
            s = json.loads((bili.ROOT / "active.json").read_bytes())
            bili.stop(s)
            subprocess.run(bili.startup(), check=True, timeout=80,
                           env=dict(os.environ, LOCALAPPDATA=str(root)))
            cli("probe")
            bili.stop(s)
            with socket.socket() as other:
                other.bind((bili.HOST, port))
                other.listen()
                cli("rollback")
                cli("rollback")
                with socket.create_connection((bili.HOST, port), timeout=3):
                    other.settimeout(3)
                    peer, _ = other.accept()
                    peer.close()
            bili.require(config.read_bytes() == original and bili.startup() is None
                         and not (bili.ROOT / "active.json").exists(), "Incomplete rollback.")
            print("OK: hidden start, original bytes, private login key, foreign listener, retry.")
        finally:
            if (bili.ROOT / "active.json").exists():
                cli("rollback")
            try:
                winreg.DeleteKey(winreg.HKEY_CURRENT_USER, key)
            except FileNotFoundError:
                pass


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--real-request", action="store_true", required=True)
    parser.add_argument("--upstream-port", type=int, default=0)
    args = parser.parse_args()
    bili.require(sys.platform == "win32", "Windows only.")
    # The npm dependency tree may contain paths longer than MAX_PATH.
    base = Path(tempfile.gettempdir()).resolve()
    bili.require(base.drive and not str(base).startswith("\\\\"), "Use a local temp drive.")
    with tempfile.TemporaryDirectory(prefix="bi", dir="\\\\?\\" + str(base)) as folder:
        run(Path(folder.removeprefix("\\\\?\\")), args.upstream_port)
