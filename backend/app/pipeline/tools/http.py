"""
backend/app/pipeline/tools/http.py
==================================
Shared polite HTTP client used by all source connectors (`sources/<name>/fetch.py`).

Enforces:
  - Polite delay between requests (one request at a time).
  - App-identifying User-Agent (`JobMatchCambodia/1.0`).
  - Cached `robots.txt` check per origin.
  - Immediate stop on HTTP 429 or 503.
  - Optional `proxy=True` delegating to `tools/proxy.py` (OFF by default).
  - Strictly source-agnostic (never names any source).
"""

from __future__ import annotations

from dataclasses import dataclass
import logging
import time
from typing import Dict, Optional, Tuple
import urllib.parse
import urllib.robotparser

import requests

from app.pipeline.tools.proxy import fetch_via_proxy, sanitize_proxy_text

logger = logging.getLogger(__name__)

APP_USER_AGENT = "JobMatchCambodia/1.0 (+https://github.com/RETH-CHANRITH/project-practicum-blueprint)"

_CLOUDFLARE_MARKERS = (
    "just a moment...",
    "cf-browser-verification",
    "checking your browser before accessing",
    "challenge-platform",
    "cf-chl-",
)
_LOGIN_WALL_MARKERS = (
    "sign in to view",
    "please log in to continue",
    "authwall",
)


def _detect_access_block(status_code: Optional[int], text: Optional[str]) -> Optional[str]:
    """Identify anti-bot challenge or login-wall responses without circumventing them."""
    if status_code == 999:
        return "http_999_blocked"
    sample = (text or "")[:4000].lower()
    if not sample:
        return None
    if any(marker in sample for marker in _CLOUDFLARE_MARKERS):
        return "cloudflare_challenge_detected"
    if any(marker in sample for marker in _LOGIN_WALL_MARKERS):
        return "login_required"
    return None


@dataclass
class HttpResponse:
    ok: bool
    status_code: Optional[int] = None
    text: Optional[str] = None
    final_url: str = ""
    error: Optional[str] = None
    stopped_by_rate_limit: bool = False


class HttpClient:
    """Shared polite HTTP client (`HttpClient(delay=3, proxy=False)`)."""

    def __init__(
        self,
        delay: float = 1.5,
        timeout: int = 15,
        max_retries: int = 1,
        proxy: bool = False,
        respect_robots: bool = True,
        user_agent: str = APP_USER_AGENT,
    ) -> None:
        self.delay = max(0.0, float(delay))
        self.timeout = max(1, int(timeout))
        self.max_retries = max(0, int(max_retries))
        self.proxy = bool(proxy)
        self.respect_robots = bool(respect_robots)
        self.user_agent = user_agent
        self.headers: Dict[str, str] = {
            "User-Agent": user_agent,
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "en-US,en;q=0.8,km;q=0.6",
        }
        self._last_request_ts: Optional[float] = None
        # origin -> (state, parser, expires_at_monotonic)
        self._robots_cache: Dict[str, Tuple[str, Optional[urllib.robotparser.RobotFileParser], float]] = {}

    def is_allowed_by_robots(self, url: str) -> bool:
        if not self.respect_robots:
            return True
        parsed = urllib.parse.urlparse(url)
        if not parsed.scheme or not parsed.netloc:
            return True
        origin = f"{parsed.scheme}://{parsed.netloc}"
        now = time.monotonic()
        cached = self._robots_cache.get(origin)
        if cached is None or now >= cached[2]:
            robots_url = f"{origin}/robots.txt"
            robots_headers = {"User-Agent": self.user_agent}
            robots_timeout = min(10, self.timeout)

            status_code: Optional[int] = None
            body_text: Optional[str] = None
            fetch_err: Optional[str] = None

            if self.proxy:
                proxy_res = fetch_via_proxy(
                    robots_url,
                    timeout=robots_timeout,
                    headers=robots_headers,
                )
                status_code = proxy_res.status_code
                body_text = proxy_res.text
                fetch_err = proxy_res.error
            else:
                for attempt in range(2):
                    try:
                        r = requests.get(
                            robots_url,
                            headers=robots_headers,
                            timeout=robots_timeout,
                        )
                        status_code = r.status_code
                        body_text = r.text
                        fetch_err = None
                        break
                    except requests.Timeout as exc:
                        fetch_err = sanitize_proxy_text(str(exc))
                        if attempt == 0:
                            time.sleep(0.5)
                    except requests.RequestException as exc:
                        fetch_err = sanitize_proxy_text(str(exc))
                        break

            if status_code == 200:
                rp = urllib.robotparser.RobotFileParser()
                rp.set_url(robots_url)
                rp.parse((body_text or "").splitlines())
                self._robots_cache[origin] = ("RULES", rp, now + 3600.0)
            elif status_code in (404, 410):
                # RFC 9309: 404/410 means no robots.txt rules exist for this origin.
                self._robots_cache[origin] = ("ALLOW", None, now + 3600.0)
            else:
                reason = fetch_err or (f"http_{status_code}" if status_code is not None else "unavailable")
                logger.warning(
                    "Polite skip: robots.txt unavailable for %s (%s); denying crawl",
                    origin,
                    sanitize_proxy_text(reason),
                )
                # Short TTL on transient failure so one brief network blip never
                # permanently disables a source for the lifetime of the server.
                self._robots_cache[origin] = ("DENY", None, now + 30.0)

        state, rp, _ = self._robots_cache[origin]
        if state == "ALLOW":
            return True
        if state == "DENY" or rp is None:
            return False
        return rp.can_fetch(self.user_agent, url)

    def _sleep_politely(self) -> None:
        if self._last_request_ts is not None and self.delay > 0:
            remaining = self.delay - (time.monotonic() - self._last_request_ts)
            if remaining > 0:
                time.sleep(remaining)
        self._last_request_ts = time.monotonic()

    def get(self, url: str) -> HttpResponse:
        if not self.is_allowed_by_robots(url):
            logger.info("Polite skip: %s disallowed by robots.txt", url)
            return HttpResponse(ok=False, final_url=url, error="disallowed_by_robots_txt")

        self._sleep_politely()

        if self.proxy:
            res = fetch_via_proxy(url, timeout=self.timeout, headers=self.headers)
            if res.ok:
                block_reason = _detect_access_block(res.status_code, res.text)
                if block_reason:
                    logger.warning("Polite stop: %s blocked (%s)", url, block_reason)
                    return HttpResponse(
                        ok=False,
                        status_code=res.status_code,
                        final_url=url,
                        error=block_reason,
                    )
            return HttpResponse(
                ok=res.ok,
                status_code=res.status_code,
                text=res.text,
                final_url=url,
                error=res.error,
                stopped_by_rate_limit=res.stopped_by_rate_limit,
            )

        attempts = self.max_retries + 1
        last_err: Optional[str] = None
        for attempt in range(attempts):
            try:
                resp = requests.get(url, headers=self.headers, timeout=self.timeout)
            except requests.Timeout:
                last_err = "timeout"
                if attempt + 1 < attempts:
                    time.sleep(min(2.0, self.delay or 1.0))
                    continue
                return HttpResponse(ok=False, final_url=url, error=last_err)
            except requests.RequestException as exc:
                last_err = f"network_error: {sanitize_proxy_text(str(exc))}"
                if attempt + 1 < attempts:
                    time.sleep(min(2.0, self.delay or 1.0))
                    continue
                return HttpResponse(ok=False, final_url=url, error=last_err)

            if resp.status_code in (429, 503):
                logger.warning("Polite stop: %s returned HTTP %s", url, resp.status_code)
                return HttpResponse(
                    ok=False,
                    status_code=resp.status_code,
                    final_url=str(resp.url or url),
                    error=f"http_{resp.status_code}_stopped",
                    stopped_by_rate_limit=True,
                )
            if resp.status_code == 403:
                return HttpResponse(
                    ok=False,
                    status_code=403,
                    final_url=str(resp.url or url),
                    error="http_403_blocked",
                )
            if resp.status_code == 999:
                logger.warning("Polite stop: %s returned HTTP 999", url)
                return HttpResponse(
                    ok=False,
                    status_code=999,
                    final_url=str(resp.url or url),
                    error="http_999_blocked",
                )
            if resp.status_code >= 500:
                last_err = f"http_{resp.status_code}"
                if attempt + 1 < attempts:
                    time.sleep(min(2.0, self.delay or 1.0))
                    continue
                return HttpResponse(
                    ok=False,
                    status_code=resp.status_code,
                    final_url=str(resp.url or url),
                    error=last_err,
                )
            if resp.status_code >= 400:
                return HttpResponse(
                    ok=False,
                    status_code=resp.status_code,
                    final_url=str(resp.url or url),
                    error=f"http_{resp.status_code}",
                )

            block_reason = _detect_access_block(resp.status_code, resp.text)
            if block_reason:
                logger.warning("Polite stop: %s blocked (%s)", url, block_reason)
                return HttpResponse(
                    ok=False,
                    status_code=resp.status_code,
                    final_url=str(resp.url or url),
                    error=block_reason,
                )

            return HttpResponse(
                ok=True,
                status_code=resp.status_code,
                text=resp.text,
                final_url=str(resp.url or url),
            )

        return HttpResponse(ok=False, final_url=url, error=last_err or "unknown_error")
