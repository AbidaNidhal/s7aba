"""Tiny HTTP helper on the standard library (no extra dependency)."""
from __future__ import annotations

import json
import os
import time
import urllib.error
import urllib.request

DEFAULT_UA = "S7ABA-collector/1.0 (+https://github.com/)"


def user_agent() -> str:
    # MET Norway requires an identifying User-Agent with a contact URL or email.
    return os.environ.get("S7ABA_USER_AGENT", DEFAULT_UA)


def get_json(url: str, timeout: float = 30.0, retries: int = 2) -> tuple[object, dict]:
    """GET a JSON document. Returns (payload, response headers).

    Retries on network errors and 5xx with backoff; raises on 4xx.
    """
    last: Exception | None = None
    for attempt in range(retries + 1):
        req = urllib.request.Request(url, headers={
            "User-Agent": user_agent(),
            "Accept": "application/json",
        })
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                body = resp.read()
                return json.loads(body), dict(resp.headers)
        except urllib.error.HTTPError as e:
            last = e
            if e.code < 500 and e.code != 429:
                raise
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as e:
            last = e
        if attempt < retries:
            time.sleep(2 ** attempt * 2)
    assert last is not None
    raise last
