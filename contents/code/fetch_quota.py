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
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone

ENDPOINT = "https://freeinference.org/v1/chat/completions"
MODEL = "glm-5.3-flash"
UA = "freeinference-quota-plasmoid"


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
        m = re.search(r"hyi-[A-Za-z0-9_-]{10,}", text)
        if m:
            return m.group(0)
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


def state_path() -> str:
    xdg = os.environ.get("XDG_STATE_HOME") or os.path.join(home_dir(), ".local", "state")
    return os.path.join(xdg, "freeinference-quota", "state.json")


def load_state():
    try:
        with open(state_path(), encoding="utf-8") as fh:
            data = json.load(fh)
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    if _float_or_none(data.get("remaining_usd")) is None:
        return None
    return data


def save_state(state: dict) -> bool:
    path = state_path()
    cfg = os.path.dirname(path)
    tmp = ""
    try:
        os.makedirs(cfg, mode=0o700, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=cfg, prefix=".state.tmp.")
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(state, fh)
        os.replace(tmp, path)
    except OSError:
        if tmp:
            try:
                os.unlink(tmp)
            except OSError:
                pass
        return False
    return True


def _float_or_none(value: object):
    if isinstance(value, bool):
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def _num_or(value: object, default: float = -1.0) -> float:
    parsed = _float_or_none(value)
    return default if parsed is None else parsed


def _int_or(value: object, default: int = -1) -> int:
    parsed = _float_or_none(value)
    return default if parsed is None else int(parsed)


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

    if "--cached" in sys.argv[1:]:
        state = load_state()
        if state is None:
            emit({"ok": False, "error": "no cached quota yet; press Refresh"})
            return 2
        state["ok"] = True
        state["cached"] = True
        emit(state)
        return 0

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
    except Exception:
        emit({"ok": False, "error": "unparsable response from provider"})
        return 5

    if not isinstance(data, dict):
        emit({"ok": False, "error": "unparsable response from provider"})
        return 5
    usage = data.get("usage") if isinstance(data.get("usage"), dict) else {}
    quota = usage.get("quota") if isinstance(usage.get("quota"), dict) else {}

    remaining = _float_or_none(quota.get("remaining_usd"))
    if remaining is None or remaining < 0:
        emit({"ok": False, "error": "response carried no usable usage.quota object"})
        return 6

    result = {
        "ok": True,
        "remaining_usd": remaining,
        "spent_usd": _num_or(quota.get("spent_usd")),
        "quota_usd": _num_or(quota.get("quota_usd")),
        "reset_at": str(quota.get("reset_at", "")),
        "scope": str(quota.get("scope", "")),
        "window": str(quota.get("window", "")),
        "cost_usd": _num_or(usage.get("cost_usd")),
        "total_tokens": _int_or(usage.get("total_tokens")),
        "prompt_tokens": _int_or(usage.get("prompt_tokens")),
        "completion_tokens": _int_or(usage.get("completion_tokens")),
        "model": str(data.get("model", MODEL)),
        "fetched_at": datetime.now(timezone.utc).isoformat(),
    }

    prev = load_state() or {}
    samples = []
    prev_samples = prev.get("samples") if isinstance(prev.get("samples"), list) else []
    for s in prev_samples:
        if isinstance(s, dict):
            r = _float_or_none(s.get("r"))
            if r is not None and r >= 0:
                samples.append({
                    "t": _int_or(s.get("t"), 0),
                    "r": r,
                    "l": _num_or(s.get("l"), 0.0),
                    "x": str(s.get("x", "")),
                })
    samples.append({
        "t": int(time.time() * 1000),
        "r": remaining,
        "l": _num_or(quota.get("quota_usd"), result["quota_usd"]),
        "x": result["reset_at"],
    })
    result["samples"] = samples[-48:]
    result["cached"] = False
    save_state(result)
    emit(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
