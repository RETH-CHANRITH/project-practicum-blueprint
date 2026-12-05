"""
backend/app/services/decodo_client.py
=====================================
Reusable Decodo (formerly Smartproxy) Web Data API client for explicitly
authorized job data sources.

Supported official Decodo product (initial release — Web Data API only):
  - Endpoint:       POST https://data.decodo.com/v1/scrape
  - Authentication: Authorization: Bearer <DECODO_API_KEY>
  - Residential Proxy mode is intentionally disabled / not active yet.

Compliance & safety invariants:
  - Disabled by default (DECODO_ENABLED=False).
  - Requires an explicit domain allowlist (DECODO_ALLOWED_DOMAINS).
  - Hard-blocks linkedin.com and all subdomains even if listed in
    DECODO_ALLOWED_DOMAINS (never used to bypass LinkedIn rate limits,
    CAPTCHAs, authwalls, or anti-bot protections).
  - Enforces public HTTP(S) SSRF protection (blocks localhost/private IPs).
  - Never retries blocked/rate-limited requests.
  - Never logs or leaks API keys or credentials.
"""

from dataclasses import dataclass
import ipaddress
import logging
import re
import socket
from typing import Any, Optional, Set, Tuple
import urllib.parse

import requests

from app.core.config import settings

logger = logging.getLogger(__name__)

# Domains that are strictly forbidden from ever routing through Decodo.
HARD_BLOCKED_DOMAINS: Tuple[str, ...] = ("linkedin.com",)

DEFAULT_FETCH_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.ths 0.0 Safari/537.36"
    ),
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Accept-Language": "en-US,en;q=0.5",
}


@dataclass
class DecodoFetchResult:
    ok: bool
    html: Optional[str] = None
    status_code: Optional[int] = None
    error: Optional[str] = None
    mode: str = "web_api"
    target_url: str = ""


def _normalize_domain(domain: str) -> str:
    cleaned = (domain or "").strip().lower().rstrip(".")
    if "://" in cleaned:
        cleaned = (urllib.parse.urlparse(cleaned).hostname or "").lower()
    if cleaned.startswith("www."):
        cleaned = cleaned[4:]
    return cleaned


def _is_hard_blocked_host(host: str) -> bool:
    norm = _normalize_domain(host)
    if not norm:
        return False
    for blocked in HARD_BLOCKED_DOMAINS:
        if norm == blocked or norm.endswith("." + blocked):
            return True
    return False


def _validate_public_target_url(raw_url: str) -> Tuple[Optional[str], Optional[str]]:
    """Allow only public http/https URLs; block localhost, private, and loopback targets."""
    cleaned = (raw_url or "").strip()
    if not cleaned:
        return None, "empty_url"
    parsed = urllib.parse.urlparse(cleaned)
    if parsed.scheme.lower() not in {"http", "https"}:
        return None, "invalid_scheme"

    host = (parsed.hostname or "").lower()
    if not host or host in {"localhost", "127.0.0.1", "0.0.0.0", "::1"} or host.endswith(".local"):
        return None, "private_or_local_host_blocked"

    try:
        ip_obj = ipaddress.ip_address(host)
        if (
            ip_obj.is_private
            or ip_obj.is_loopback
            or ip_obj.is_link_local
            or ip_obj.is_reserved
            or ip_obj.is_multicast
        ):
            return None, "private_or_local_host_blocked"
    except ValueError:
        if "." not in host:
            return None, "invalid_hostname"
        try:
            for _, _, _, _, sockaddr in socket.getaddrinfo(host, None):
                resolved_ip = ipaddress.ip_address(sockaddr[0])
                if (
                    resolved_ip.is_private
                    or resolved_ip.is_loopback
                    or resolved_ip.is_link_local
                    or resolved_ip.is_reserved
                    or resolved_ip.is_multicast
                ):
                    return None, "private_or_local_host_blocked"
        except OSError:
            pass

    return cleaned, None


def _redact_secrets(message: str) -> str:
    """Remove any configured Decodo credentials or URL basic-auth pairs from error strings."""
    redacted = str(message or "")
    for secret in (
        settings.DECODO_API_KEY,
        settings.DECODO_PROXY_PASSWORD,
        settings.DECODO_PROXY_USERNAME,
    ):
        if secret and len(secret.strip()) >= 3:
            redacted = redacted.replace(secret.strip(), "[REDACTED]")
    redacted = re.sub(r"(https?://)([^/@\s:]+):([^/@\s]+)@", r"\1[REDACTED]:[REDACTED]@", redacted)
    return redacted


def parse_allowed_domains(raw: Optional[str] = None) -> Set[str]:
    """Parse DECODO_ALLOWED_DOMAINS into normalized hostnames, stripping any hard-blocked domains."""
    source_str = settings.DECODO_ALLOWED_DOMAINS if raw is None else raw
    allowed: Set[str] = set()
    for token in (source_str or "").split(","):
        norm = _normalize_domain(token)
        if not norm or _is_hard_blocked_host(norm):
            continue
        allowed.add(norm)
    return allowed


def get_decodo_mode() -> str:
    return (settings.DECODO_MODE or "web_api").strip().lower()


def is_decodo_enabled() -> bool:
    """Return True only when Decodo Web Data API mode is explicitly enabled with an API key."""
    if not settings.DECODO_ENABLED:
        return False
    if get_decodo_mode() != "web_api":
        return False
    return bool((settings.DECODO_API_KEY or "").strip()) and bool((settings.DECODO_API_URL or "").strip())


def is_domain_authorized_for_decodo(url: str) -> Tuple[bool, Optional[str]]:
    """
    Verify that `url` is:
      1. A valid public HTTP(S) URL (SSRF-safe).
      2. NOT a hard-blocked domain (e.g. linkedin.com or any subdomain).
      3. Explicitly permitted in DECODO_ALLOWED_DOMAINS.
    """
    clean_url, url_err = _validate_public_target_url(url)
    if url_err or not clean_url:
        return False, url_err or "invalid_url"

    host = _normalize_domain(urllib.parse.urlparse(clean_url).hostname or "")
    if _is_hard_blocked_host(host):
        return False, "domain_hard_blocked"

    allowed = parse_allowed_domains()
    if not allowed:
        return False, "no_allowed_domains_configured"

    for allowed_domain in allowed:
        if host == allowed_domain or host.endswith("." + allowed_domain):
            return True, None
    return False, "domain_not_authorized"


def _extract_html_from_web_api_payload(payload: Any) -> Optional[str]:
    """Extract HTML string from Decodo Web Data API JSON responses."""
    if isinstance(payload, str):
        return payload if payload.strip() else None
    if not isinstance(payload, dict):
        return None

    for key in ("html", "content", "body"):
        val = payload.get(key)
        if isinstance(val, str) and val.strip():
            return val

    data_obj = payload.get("data")
    if isinstance(data_obj, dict):
        for key in ("html", "content", "body"):
            val = data_obj.get(key)
            if isinstance(val, str) and val.strip():
                return val

    results = payload.get("results")
    if isinstance(results, list) and results:
        first = results[0]
        if isinstance(first, dict):
            for key in ("content", "html", "body"):
                val = first.get(key)
                if isinstance(val, str) and val.strip():
                    return val
        elif isinstance(first, str) and first.strip():
            return first

    return None


def fetch_html_via_decodo(url: str, timeout: Optional[int] = None) -> DecodoFetchResult:
    """
    Fetch HTML for an explicitly authorized non-LinkedIn URL via Decodo Web Data API.
    Residential Proxy mode is intentionally not enabled in this initial release.
    Stops immediately on auth failures, rate limits, blocks, or timeouts without retries.
    """
    mode = get_decodo_mode()
    if mode != "web_api":
        return DecodoFetchResult(
            ok=False,
            error="proxy_mode_not_enabled",
            mode=mode,
            target_url=url,
        )
    if not is_decodo_enabled():
        return DecodoFetchResult(
            ok=False,
            error="decodo_not_configured",
            mode=mode,
            target_url=url,
        )

    authorized, auth_err = is_domain_authorized_for_decodo(url)
    if not authorized:
        return DecodoFetchResult(
            ok=False,
            error=auth_err or "domain_not_authorized",
            mode=mode,
            target_url=url,
        )

    effective_timeout = max(1, int(timeout or settings.DECODO_TIMEOUT_SECONDS or 20))
    api_url = (settings.DECODO_API_URL or "https://data.decodo.com/v1/scrape").strip()
    api_key = (settings.DECODO_API_KEY or "").strip()
    headers = {
        "Authorization": f"Bearer {api_key}",
        "Accept": "application/json",
        "Content-Type": "application/json",
    }
    try:
        resp = requests.post(
            api_url,
            headers=headers,
            json={"url": url},
            timeout=effective_timeout,
        )
    except requests.Timeout:
        return DecodoFetchResult(ok=False, error="timeout", mode=mode, target_url=url)
    except requests.RequestException as exc:
        logger.warning("Decodo Web Data API request failed for %s: %s", url, _redact_secrets(str(exc)))
        return DecodoFetchResult(
            ok=False,
            error=f"network_error: {_redact_secrets(str(exc))}",
            mode=mode,
            target_url=url,
        )

    if resp.status_code in (401, 403):
        return DecodoFetchResult(
            ok=False,
            status_code=resp.status_code,
            error="auth_failed",
            mode=mode,
            target_url=url,
        )
    if resp.status_code == 429:
        return DecodoFetchResult(
            ok=False,
            status_code=429,
            error="rate_limited",
            mode=mode,
            target_url=url,
        )
    if resp.status_code >= 400:
        return DecodoFetchResult(
            ok=False,
            status_code=resp.status_code,
            error=f"http_{resp.status_code}",
            mode=mode,
            target_url=url,
        )

    html: Optional[str] = None
    content_type = (resp.headers.get("Content-Type") or "").lower()
    if "json" in content_type:
        try:
            html = _extract_html_from_web_api_payload(resp.json())
        except ValueError:
            html = None
    else:
        try:
            html = _extract_html_from_web_api_payload(resp.json())
        except ValueError:
            html = resp.text if (resp.text or "").strip() else None

    if not html:
        return DecodoFetchResult(
            ok=False,
            status_code=resp.status_code,
            error="empty_response",
            mode=mode,
            target_url=url,
        )
    return DecodoFetchResult(
        ok=True,
        html=html,
        status_code=resp.status_code,
        mode=mode,
        target_url=url,
    )
