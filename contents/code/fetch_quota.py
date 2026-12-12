#!/usr/bin/env python3
"""Fetch FreeInference daily quota via one minimal inference ping.

The quota object (remaining/spent/limit/reset) is returned by the
OpenAI-compatible endpoint in usage.quota on every completion.
The API key lives in ~/.config/freeinference-quota/.env as
FREEINFERENCE_API_KEY (or FREEINFERENCE). Default mode sends a
max_tokens=1 request and prints normalized JSON on stdout.
--store-clipboard mode grabs the clipboard via wl-paste/xclip,
validates the hyi- key, and stores it in that file (mode 0600).
No key material is ever printed. Errors are JSON on stdout too.
"""

import json
import os
import pwd
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from datetime import datetime, timezone

ENDPOINT = "https://freeinference.org/v1/chat/completions"
MODEL = "glm-5.3-flash"
UA = "freeinference-quota-plasmoid/0.1"


def home_dir() -> str:
    return pwd.getpwuid(os.getuid()).pw_dir


def config_dir() -> str:
    xdg = os.environ.get("XDG_CONFIG_HOME") or os.path.join(home_dir(), ".config")
    return os.path.join(xdg, "freeinference-quota")


def env_path() -> str:
    return os.path.join(config_dir(), ".env")


def find_key() -> str:
    try:
        with open(env_path(), encoding="utf-8", errors="ignore") as fh:
            for line in fh:
                m = re.match(r"\s*(?:export\s+)?(FREEINFERENCE_API_KEY|FREEINFERENCE)\s*=\s*(\S+)", line)
                if m:
                    val = m.group(2).strip("\"'")
                    if val.startswith("hyi-") and len(val) > 10:
                        return val
    except OSError:
        pass
    return ""


def grab_clipboard() -> str:
    for cmd in (["wl-paste", "-n"], ["xclip", "-selection", "clipboard", "-o"]):
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        except (OSError, subprocess.SubprocessError):
            continue
        text = (out.stdout or "").strip()
        if text:
            return text.split()[0].strip("\"'`")
    return ""


def store_key(key: str) -> bool:
    if not (key.startswith("hyi-") and len(key) > 10):
        return False
    cfg = config_dir()
    os.makedirs(cfg, mode=0o700, exist_ok=True)
    try:
        os.chmod(cfg, 0o700)
    except OSError:
        pass
    dst = env_path()
    fd, tmp = tempfile.mkstemp(dir=cfg, prefix=".env.tmp.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write("FREEINFERENCE_API_KEY=" + key + "\n")
        os.chmod(tmp, 0o600)
        os.replace(tmp, dst)
        os.chmod(dst, 0o600)
    except OSError:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return False
    return True


def emit(obj: dict) -> None:
    print(json.dumps(obj))
    sys.stdout.flush()


def main() -> int:
    if "--store-clipboard" in sys.argv[1:]:
        try:
            stored = store_key(grab_clipboard())
        except Exception as exc:
            emit({"ok": False, "error": f"{type(exc).__name__}: {exc}"[:200]})
            return 7
        if stored:
            emit({"ok": True, "action": "store", "stored": True})
            return 0
        emit({"ok": False, "error": "no valid hyi- API key found in clipboard"})
        return 2

    key = find_key()
    if not key:
        emit({"ok": False, "error": "no FREEINFERENCE_API_KEY in ~/.config/freeinference-quota/.env (see README)"})
        return 2

    payload = json.dumps({
        "model": MODEL,
        "messages": [{"role": "user", "content": "hi"}],
        "max_tokens": 1,
    }).encode()
    req = urllib.request.Request(
        ENDPOINT,
        data=payload,
        headers={
            "Authorization": "Bearer " + key,
            "Content-Type": "application/json",
            "User-Agent": UA,
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=25) as resp:
            body = resp.read().decode("utf-8", "ignore")
    except urllib.error.HTTPError as exc:
        detail = ""
        try:
            err = json.loads(exc.read().decode("utf-8", "ignore"))
            detail = str(err.get("error", {}).get("message", ""))[:160]
        except Exception:
            pass
        emit({"ok": False, "error": f"http {exc.code}" + (f": {detail}" if detail else "")})
        return 3
    except Exception as exc:  # network down, DNS, timeout
        emit({"ok": False, "error": f"{type(exc).__name__}: {exc}"[:200]})
        return 4

    try:
        data = json.loads(body)
        usage = data.get("usage", {}) or {}
        quota = usage.get("quota") or {}
    except Exception:
        emit({"ok": False, "error": "unparsable response from provider"})
        return 5

    if not quota or "remaining_usd" not in quota:
        emit({"ok": False, "error": "response carried no usage.quota object"})
        return 6

    emit({
        "ok": True,
        "remaining_usd": float(quota["remaining_usd"]),
        "spent_usd": float(quota.get("spent_usd", -1)),
        "quota_usd": float(quota.get("quota_usd", -1)),
        "reset_at": str(quota.get("reset_at", "")),
        "scope": str(quota.get("scope", "")),
        "window": str(quota.get("window", "")),
        "cost_usd": float(usage.get("cost_usd", -1)),
        "total_tokens": int(usage.get("total_tokens", -1)),
        "prompt_tokens": int(usage.get("prompt_tokens", -1)),
        "completion_tokens": int(usage.get("completion_tokens", -1)),
        "model": str(data.get("model", MODEL)),
        "fetched_at": datetime.now(timezone.utc).isoformat(),
    })
    return 0


if __name__ == "__main__":
    sys.exit(main())
