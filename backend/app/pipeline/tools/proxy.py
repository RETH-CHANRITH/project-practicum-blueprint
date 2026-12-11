"""
backend/app/pipeline/tools/proxy.py
===================================
Thin source-agnostic proxy adapter supporting:
  1. Standard HTTP/HTTPS proxy via `PROXY_URL` (when configured).
  2. Existing `app.services.decodo_client` adapter (when `DECODO_ENABLED=True`).

The proxy is a tool a source may turn on via `HttpClient(proxy=True)` —
never a source itself, and OFF by default in demos.
"""

from __future__ import annotations

from dataclasses import dataclass
import logging
import re
from typing import Dict, Optional
import urllib.parse

import requests

from app.core.config import settings
from app.services.decodo_client import fetch_html_via_decodo

logger = logging.getLogger(__name__)

_CRED_URL_RE = re.compile(r"(https?://)([^/\s:@]+):([^/\s@]+)@", re.IGNORECASE)


@dataclass
class ProxyFetchResponse:
    ok: bool
    status_code: Optional[int] = None
    text: Optional[str] = None
    error: Optional[str] = None
    stopped_by_rate_limit: bool = False


def _mask_proxy_url(proxy_url: str) -> str:
    """Strip any embedded credentials before logging."""
    raw = (proxy_url or "").strip()
    if not raw:
        return ""
    try:
        parsed = urllib.parse.urlparse(raw)
        if not parsed.scheme or not parsed.netloc:
            return "<invalid-proxy-url>"
        host_part = parsed.netloc.rsplit("@", 1)[-1]
        if "@" in parsed.netloc:
            return f"{parsed.scheme}://***@{host_part}"
        return f"{parsed.scheme}://{host_part}"
    except Exception:
        return "<proxy-url>"


def sanitize_proxy_text(text: str, proxy_url: str = "") -> str:
    """Scrub any embedded proxy credentials from error messages or log strings."""
    if not text:
        return ""
    out = str(text)
    raw_proxy = (proxy_url or getattr(settings, "PROXY_URL", "") or "").strip()
    if raw_proxy:
        out = out.replace(raw_proxy, _mask_proxy_url(raw_proxy))
        try:
            parsed = urllib.parse.urlparse(raw_proxy)
            if parsed.username and parsed.password:
                out = out.replace(f"{parsed.username}:{parsed.password}", "***")
            if parsed.password and len(parsed.password) >= 3:
                out = out.replace(parsed.password, "***")
                decoded_pw = urllib.parse.unquote(parsed.password)
                if len(decoded_pw) >= 3:
                    out = out.replace(decoded_pw, "***")
        except Exception:
            pass
    return _CRED_URL_RE.sub(r"\1***@", out)


def fetch_via_proxy(
    url: str,
    timeout: int = 20,
    headers: Optional[Dict[str, str]] = None,
) -> ProxyFetchResponse:
    """Delegate an explicitly enabled fetch to `PROXY_URL` or `decodo_client`."""
    proxy_url = (getattr(settings, "PROXY_URL", "") or "").strip()
    if proxy_url.lower().startswith(("http://", "https://")):
        logger.debug("Routing request via configured proxy %s", _mask_proxy_url(proxy_url))
        try:
            resp = requests.get(
                url,
                headers=headers or {},
                proxies={"http": proxy_url, "https": proxy_url},
                timeout=max(1, int(timeout)),
            )
        except requests.Timeout:
            return ProxyFetchResponse(ok=False, error="proxy_timeout")
        except requests.RequestException as exc:
            safe_err = sanitize_proxy_text(str(exc), proxy_url)
            return ProxyFetchResponse(ok=False, error=f"proxy_network_error: {safe_err}")

        if resp.status_code in (429, 503):
            logger.warning("Polite proxy stop: %s returned HTTP %s", url, resp.status_code)
            return ProxyFetchResponse(
                ok=False,
                status_code=resp.status_code,
                error=f"http_{resp.status_code}_stopped",
                stopped_by_rate_limit=True,
            )
        if resp.status_code == 403:
            return ProxyFetchResponse(
                ok=False,
                status_code=403,
                error="http_403_blocked",
            )
        if resp.status_code == 999:
            return ProxyFetchResponse(
                ok=False,
                status_code=999,
                error="http_999_blocked",
            )
        if resp.status_code >= 400:
            return ProxyFetchResponse(
                ok=False,
                status_code=resp.status_code,
                error=f"http_{resp.status_code}",
            )
        return ProxyFetchResponse(
            ok=True,
            status_code=resp.status_code,
            text=resp.text,
        )

    if getattr(settings, "DECODO_ENABLED", False):
        res = fetch_html_via_decodo(url, timeout=timeout)
        return ProxyFetchResponse(
            ok=res.ok,
            status_code=res.status_code,
            text=res.html,
            error=sanitize_proxy_text(res.error or "", proxy_url) if res.error else None,
            stopped_by_rate_limit=(res.status_code in (429, 503) or res.error == "rate_limited"),
        )

    return ProxyFetchResponse(ok=False, error="proxy_not_configured")
