#!/usr/bin/env python3
"""Fetch FreeInference daily quota via one minimal inference ping.

The quota object (remaining/spent/limit/reset) is returned by the
OpenAI-compatible endpoint in usage.quota on every completion.
This helper resolves the API key from the user's own credential
files (~/.hermes/.env, ~/.config/frs/.env, ~/Downloads/api.md),
sends a max_tokens=1 request, and prints normalized JSON on stdout.
No key material is ever printed. Errors are JSON on stdout too.
"""

import json
import os
import pwd
import re
import sys
import urllib.error
import urllib.request
from datetime import datetime, timezone

ENDPOINT = "https://freeinference.org/v1/chat/completions"
MODEL = "glm-5.3-flash"
UA = "freeinference-quota-plasmoid/0.1"


def home_dir() -> str:
    return pwd.getpwuid(os.getuid()).pw_dir


def find_key(home: str) -> str:
    env_files = [
        os.path.join(home, ".hermes", ".env"),
        os.path.join(home, ".config", "frs", ".env"),
    ]
    for path in env_files:
        try:
            with open(path, encoding="utf-8", errors="ignore") as fh:
                for line in fh:
                    m = re.match(r"\s*(?:export\s+)?[A-Za-z_][A-Za-z0-9_]*\s*=\s*(\S+)", line)
                    if m:
                        val = m.group(1).strip("\"'")
                        if val.startswith("hyi-") and len(val) > 10:
                            return val
        except OSError:
            continue
    api_md = os.path.join(home, "Downloads", "api.md")
    try:
        with open(api_md, encoding="utf-8", errors="ignore") as fh:
            for token in fh.read().split():
                token = token.strip("\"'`")
                if token.startswith("hyi-") and len(token) > 10:
                    return token
    except OSError:
        pass
    return ""


def emit(obj: dict) -> None:
    print(json.dumps(obj))
    sys.stdout.flush()


def main() -> int:
    key = find_key(home_dir())
    if not key:
        emit({"ok": False, "error": "no hyi- key found in ~/.hermes/.env, ~/.config/frs/.env or ~/Downloads/api.md"})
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
