"""Install a private, pinned Bili for Windows Codex with ChatGPT login."""
import argparse
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess as sp
import sys
import tempfile
import time
import tomllib
import urllib.request
import uuid

SOURCE = Path(__file__).resolve().parent
VERSION = "0.1.219"
ROOT = Path(os.environ.get("LOCALAPPDATA", ".")) / "ai-use" / "codex-bili"
CONFIG = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex") / "config.toml"
RUN = r"Software\Microsoft\Windows\CurrentVersion\Run"
NAME = "AiUseCodexBili"
HOST = "127.0.0.1"
FILES = ("bili.py", "package.json", "package-lock.json")


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def read(path):
    return path.read_bytes() if path.exists() else b""


def replace(path, before, after):
    """Keep an adjacent backup. Refuse a concurrent editor's changes."""
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(after)
        tmp = Path(f.name)
    try:
        if path.exists() and path == CONFIG:
            backup = path.with_name("config.toml.bak.bili-" + uuid.uuid4().hex)
            with backup.open("xb") as b:
                b.write(before)
            print("backup:", backup)
        require(read(path) == before, "Concurrent change. Check config and backup.")
        os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


def blocks(s):
    q = lambda k: json.dumps(s[k], ensure_ascii=False)
    head = f'openai_base_url = {q("url")}\n'
    tail = (f'\n\n[mcp_servers.bili]\ncommand = {q("node")}\nargs = [{q("mcp")}]\n'
            f'\n[mcp_servers.bili.env]\nBILI_MCP_PROXY = {q("proxy")}\n')
    return head.encode(), tail.encode()


def parse(raw):
    return tomllib.loads(raw.decode("utf-8-sig"))


def eligible(d):
    require(d.get("model_provider", "openai") == "openai" and "profile" not in d
            and "openai" not in d.get("model_providers", {}),
            "Custom provider/profile. No automatic migration.")
    require(not any(os.getenv(k) for k in ("OPENAI_BASE_URL", "OPENAI_API_BASE", "NODE_OPTIONS")),
            "Environment override. Check OPENAI_BASE_URL / OPENAI_API_BASE / NODE_OPTIONS.")


def edit(raw, s, remove=False):
    d = parse(raw)
    head, tail = blocks(s)
    if remove:
        require(raw.startswith(head) and raw.count(tail) == 1,
                "Managed lines changed. Review the backup and remove only Bili settings.")
        new = raw[len(head):].replace(tail, b"", 1)
        require(d["openai_base_url"] == s["url"] and
                d["mcp_servers"]["bili"] == parse(tail)["mcp_servers"]["bili"],
                "Bili settings changed. Review before rollback.")
        d.pop("openai_base_url")
        del d["mcp_servers"]["bili"]
        if not d["mcp_servers"] and "mcp_servers" not in parse(new):
            del d["mcp_servers"]
        require(parse(new) == d, "Other settings would change.")
        return new
    eligible(d)
    require("openai_base_url" not in d and "bili" not in d.get("mcp_servers", {}),
            "Existing route or Bili MCP. Refusing to overwrite.")
    new = head + raw + tail
    d.update(parse(head))
    d.setdefault("mcp_servers", {}).update(parse(tail)["mcp_servers"])
    require(parse(new) == d, "Unexpected TOML change.")
    return new


def startup(value=None):
    import winreg
    access = winreg.KEY_READ if value is None else winreg.KEY_READ | winreg.KEY_SET_VALUE
    try:
        handle = winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN, 0, access)
    except FileNotFoundError:
        if value is None:
            return None
        handle = winreg.CreateKeyEx(winreg.HKEY_CURRENT_USER, RUN, 0, access)
    with handle as key:
        try:
            old = winreg.QueryValueEx(key, NAME)[0]
        except FileNotFoundError:
            old = None
        if value is None:
            return old
        expected, new = value
        require(old == expected, "Login entry changed. Refusing to overwrite.")
        if new is None:
            winreg.DeleteValue(key, NAME)
        else:
            winreg.SetValueEx(key, NAME, 0, winreg.REG_SZ, new)


def fetch(s, suffix):
    client = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with client.open(s["proxy"] + "/__bili/" + suffix, timeout=3) as response:
        return json.load(response)


def powershell(script, s, pid=0):
    exe = Path(os.environ["SystemRoot"]) / "System32/WindowsPowerShell/v1.0/powershell.exe"
    return sp.check_output([exe, "-NoProfile", "-NonInteractive", "-Command",
                            "$ErrorActionPreference='Stop';" + script],
                           env=dict(os.environ, EXPECTED=s["entry"], TARGET=str(pid),
                                    PORT=str(s["port"])), timeout=25,
                           creationflags=sp.CREATE_NO_WINDOW, text=True).strip()


def owner(s):
    # Match the OS listener and absolute entry point, not a PID supplied by an HTTP peer.
    result = powershell("""
    $rows = @(Get-NetTCPConnection -State Listen | Where-Object LocalPort -eq $env:PORT)
    if (!$rows.Count) { exit 0 }
    if ($rows.Count -ne 1 -or $rows[0].LocalAddress -ne '127.0.0.1') { return 'busy' }
    $p = Get-CimInstance Win32_Process -Filter ("ProcessId="+$rows[0].OwningProcess)
    if ($p.Name -ne 'node.exe' -or !$p.CommandLine -or !$p.CommandLine.Contains($env:EXPECTED)) { return 'busy' }
    $p.ProcessId
    """, s)
    require(result != 'busy', f"Port {s['port']} occupied by another listener.")
    return int(result or 0)


def stop(s):
    pid = owner(s)
    if pid:
        powershell("""
        $p = Get-Process -Id $env:TARGET
        $null = $p.Handle
        $w = Get-CimInstance Win32_Process -Filter ("ProcessId="+$p.Id)
        if ($w.Name -ne 'node.exe' -or !$w.CommandLine.Contains($env:EXPECTED)) { exit 3 }
        $p.Kill()
        $p.WaitForExit(5000)
        """, s, pid)


def verify_config(s):
    d = parse(Path(s["config"]).read_bytes())
    eligible(d)
    require(d.get("openai_base_url") == s["url"] and
            d.get("mcp_servers", {}).get("bili") == parse(blocks(s)[1])["mcp_servers"]["bili"],
            "Route/MCP drift. Review config before repair.")


def health(s, pid):
    h = fetch(s, "health")
    require(pid and h.get("pid") == pid and h.get("ok") and h.get("version") == VERSION,
            "Bili health, PID or version mismatch.")


def start(s):
    pid = owner(s)
    if pid:
        health(s, pid)
        return
    env = {k: v for k, v in os.environ.items() if k.upper() in
           {"SYSTEMROOT", "WINDIR", "USERPROFILE", "PATH", "APPDATA", "LOCALAPPDATA", "TEMP", "TMP"}}
    for key in ("CONFIG", "CACHE", "DATA", "STATE"):
        env[f"XDG_{key}_HOME"] = str(Path(s["dir"]) / key.lower())
    env.update(BILI_PERSIST="0", BILI_ADVISORY_CHECK="0", NO_PROXY="localhost,127.0.0.1",
               BILI_UPSTREAM_PROXY_MODE="auto" if s["upstream"] else "direct",
               BILI_UPSTREAM_PROXY=s["upstream"])
    proc = sp.Popen([s["node"], s["entry"], "--no-auto-update", "--host", HOST,
                     "--port", str(s["port"]), "start"], cwd=s["dir"], env=env,
                    creationflags=sp.CREATE_NO_WINDOW, stdin=sp.DEVNULL, stdout=sp.DEVNULL,
                    stderr=sp.DEVNULL)
    try:
        for _ in range(60):
            require(proc.poll() is None, "Bili exited at startup.")
            try:
                health(s, proc.pid)
                require(owner(s) == proc.pid, "Unexpected listener.")
                return
            except OSError:
                time.sleep(.25)
        raise RuntimeError("Bili startup timeout.")
    except BaseException:
        if proc.poll() is None:
            proc.terminate()
        raise


def codex(*args):
    exe = shutil.which("codex.exe")
    require(exe, "Put the trusted Windows codex.exe on PATH.")
    with tempfile.TemporaryDirectory() as cwd:
        result = sp.run([exe, "--no-daemon", *args], cwd=cwd, capture_output=True,
                        encoding="utf-8", errors="replace", timeout=120)
    require(result.returncode == 0, "Codex check failed: " + args[0])
    return result.stdout, result.stderr


def login():
    require("logged in using chatgpt" in " ".join(codex("login", "status")).lower(),
            "This recipe requires Codex ChatGPT login.")


def check(s):
    verify_config(s)
    require(startup() == s["run"], "Login entry drift.")
    health(s, owner(s))
    m = json.loads(codex("mcp", "get", "bili", "--json")[0])
    expect = parse(blocks(s)[1])["mcp_servers"]["bili"]
    require(m["enabled"] and all(m["transport"].get(k) == v for k, v in expect.items()),
            "Codex MCP readback failed.")
    print("OK: route, login entry, listener, health, Codex MCP. Model traffic untested.")


def probe(s):
    login()
    marker = uuid.uuid4().hex[:12]
    out, _ = codex("exec", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only",
                   "--json", "No tools. Reply only with " + marker)
    events = [json.loads(line) for line in out.splitlines() if line.startswith("{")]
    sid = next(e["thread_id"] for e in events if e.get("type") == "thread.started")
    require(any(e.get("item", {}).get("text", "").strip() == marker for e in events)
            and any(e.get("type") == "turn.completed" for e in events), "No matching reply.")
    status = fetch(s, "plugin/status?conversationId=" + str(uuid.UUID(sid)))
    require(status.get("ok") and status.get("conversationId") == sid
            and (status.get("contextTokens") or 0) > 0, "No matching model traffic.")
    print("OK: real Codex CLI reply and same-thread Bili usage. Check Desktop after restart.")


def install(port, upstream, state):
    require(1024 <= port <= 65535 and 0 <= upstream <= 65535 and port != upstream,
            "Invalid port or proxy loop.")
    require(all(ip[4][0] in (HOST, "::1") for ip in socket.getaddrinfo("localhost", port)),
            "localhost must resolve to loopback.")
    eligible(parse(read(CONFIG)))
    node = shutil.which("node.exe")
    npm = shutil.which("npm.cmd")
    windowless = Path(sys.executable).with_name("pythonw.exe")
    require(node and npm and windowless.is_file(), "Need node, npm and pythonw.")
    require(int(sp.check_output([node, "-p", "process.versions.node.split('.')[0]"])) >= 20,
            "Need Node 20+.")
    require(startup() is None, "Login entry already exists.")
    require(not CONFIG.is_symlink() and CONFIG.is_absolute(), "Check CODEX_HOME or symlink.")
    if upstream:
        with socket.create_connection((HOST, upstream), 3):
            pass
    root = ROOT / uuid.uuid4().hex
    dist = root / "node_modules/billion-context/dist"
    run = sp.list2cmdline([str(windowless), "-I", "-B", str(root / "bili.py"), "start"])
    require(len(run) < 260, "Login command too long.")
    s = dict(port=port, upstream=f"http://{HOST}:{upstream}" if upstream else "",
             node=node, entry=str(dist / "index.js"), mcp=str(dist / "mcp.js"),
             dir=str(root), run=run, config=str(CONFIG), proxy=f"http://{HOST}:{port}",
             url=f"http://localhost:{port}/bili/https://chatgpt.com/backend-api/codex")
    before = read(CONFIG)
    after = edit(before, s)
    require(not owner(s), "Port occupied.")
    login()
    root.mkdir(parents=True)
    for name in FILES:
        shutil.copyfile(SOURCE / name, root / name)
    lock = json.loads((root / "package-lock.json").read_bytes())["packages"]
    require(lock["node_modules/billion-context"]["version"] == VERSION and
            all(not k or (v["resolved"].startswith("https://registry.npmjs.org/") and
                          v["integrity"].startswith("sha512-")) for k, v in lock.items()),
            "Unexpected npm source or integrity.")
    sp.run([npm, "ci", "--ignore-scripts", "--no-audit", "--no-fund",
            "--registry=https://registry.npmjs.org/", "--replace-registry-host=never"],
           cwd=root, check=True, timeout=240)
    require(all(Path(s[k]).is_file() for k in ("entry", "mcp")), "Missing Bili files.")
    start(s)
    saved = registered = False
    try:
        replace(CONFIG, before, after)
        saved = True
        startup((None, run))
        registered = True
        check(s)
        with state.open("x", encoding="utf-8") as f:
            json.dump(s, f)
    except BaseException:
        try:
            if saved:
                replace(CONFIG, after, before)
            if registered:
                startup((run, None))
        finally:
            stop(s)
        raise
    return s


def main():
    p = argparse.ArgumentParser()
    p.add_argument("action", choices=["install", "start", "check", "probe", "rollback"])
    p.add_argument("--port", type=int)
    p.add_argument("--upstream-port", type=int)
    p.add_argument("--probe", action="store_true", help="send one real ChatGPT test on install")
    a = p.parse_args()
    require(sys.platform == "win32" and ROOT.is_absolute(), "Need Windows and LOCALAPPDATA.")
    require(a.action == "install" or (a.port is None and a.upstream_port is None and not a.probe),
            "Options are for install only.")
    state = ROOT / "active.json"
    if a.action == "install" and not state.exists():
        s = install(8787 if a.port is None else a.port, a.upstream_port or 0, state)
    else:
        require(state.exists(), "No managed installation.")
        s = json.loads(state.read_bytes())
        login_start = a.action == "start" and SOURCE == Path(s["dir"])
        require(login_start or Path(s["config"]) == CONFIG, "Different CODEX_HOME.")
        require(a.port in (None, s["port"]) and (a.upstream_port is None or
                s["upstream"] == (f"http://{HOST}:{a.upstream_port}" if a.upstream_port else "")),
                "Different options. Roll back first.")
        if a.action == "rollback":
            raw = CONFIG.read_bytes()
            restored = edit(raw, s, remove=True)
            require(startup() == s["run"], "Login entry changed.")
            owner(s)
            replace(CONFIG, raw, restored)
            startup((s["run"], None))
            stop(s)
            state.rename(Path(s["dir"]) / "rolled-back.json")
            print("Rolled back. Retained private files:", s["dir"])
            return
        if a.action in {"start", "install"}:
            verify_config(s)
            start(s)
        if a.action == "start":
            return
        check(s)
    if a.action == "probe" or a.action == "install" and a.probe:
        probe(s)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("FAILED:", type(exc).__name__, exc, file=sys.stderr)
        sys.exit(1)
