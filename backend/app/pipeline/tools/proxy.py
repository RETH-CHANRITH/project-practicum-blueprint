"""
backend/app/pipeline/tools/proxy.py
===================================
Thin source-agnostic proxy adapter wrapping `app.services.decodo_client`.
The proxy is a tool a source may turn on via `HttpClient(proxy=True)` —
never a source itself, and OFF by default in demos.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Optional

from app.services.decodo_client import fetch_html_via_decodo


@dataclass
class ProxyFetchResponse:
    ok: bool
    status_code: Optional[int] = None
    text: Optional[str] = None
    error: Optional[str] = None
    stopped_by_rate_limit: bool = False


def fetch_via_proxy(url: str, timeout: int = 20) -> ProxyFetchResponse:
    """Delegate an explicitly authorized fetch to `decodo_client`."""
    res = fetch_html_via_decodo(url, timeout=timeout)
    return ProxyFetchResponse(
        ok=res.ok,
        status_code=res.status_code,
        text=res.html,
        error=res.error,
        stopped_by_rate_limit=(res.status_code in (429, 503) or res.error == "rate_limited"),
    )
