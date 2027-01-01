"""
backend/app/pipeline/sources/cambojob/fetch.py
==============================================
Pure Stage 1 (Connect) for CamboJob Cambodia (`https://www.cambojob.com`).

Strict module rules:
  - Knows ONLY CamboJob URLs, job-link selectors, and polite delay.
  - Direct HTTP by default (`proxy=False`); optional per-source proxy via
    `settings.is_proxy_enabled_for("cambojob")`.
  - Respects `robots.txt` (fail-closed) and stops cleanly on rate limits or blocks.
  - NEVER touches the database and NEVER cleans/normalizes values.
"""

from __future__ import annotations

from datetime import datetime
import logging
from typing import Iterable, Iterator, List, Optional, Set
import urllib.parse

from app.core.config import settings
from app.models.models import RawScrapedJob
from app.pipeline.tools.html import extract_job_block, parse_html
from app.pipeline.tools.http import HttpClient
from app.pipeline.tools.jsonld import extract_job_posting_jsonld
from app.pipeline.tools.raw_hash import compute_raw_content_hash
from app.pipeline.tools.text_rules import detect_language

logger = logging.getLogger(__name__)

BASE_URL = "https://www.cambojob.com"
DEFAULT_LIST_URL = f"{BASE_URL}/jobs/jobs_list.htm"

client = HttpClient(delay=1.5, proxy=False)


def _resolve_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("cambojob"):
        return HttpClient(delay=1.5, proxy=True)
    return client


def _extract_links_from_listing(body: str) -> List[str]:
    soup = parse_html(body)
    links: List[str] = []
    for a in soup.find_all("a", href=True):
        href = a["href"].strip()
        abs_url = urllib.parse.urljoin(BASE_URL, href).split("#")[0]
        parsed = urllib.parse.urlparse(abs_url)
        if parsed.netloc and "cambojob.com" not in parsed.netloc.lower():
            continue
        low = parsed.path.lower()
        if (
            "/jobs/jobs-show-" in low
            or "/jobs_show" in low
            or "/job/" in low
        ) and abs_url not in links:
            links.append(abs_url)
    return links


def fetch(
    since: Optional[datetime] = None,
    *,
    list_urls: Optional[Iterable[str]] = None,
    detail_urls: Optional[Iterable[str]] = None,
    known_urls: Optional[Set[str]] = None,
    known_ids: Optional[Set[str]] = None,
    http_client: Optional[HttpClient] = None,
    max_jobs: int = 10,
) -> Iterator[RawScrapedJob]:
    """Yield one new, unsaved `RawScrapedJob` per CamboJob job page."""
    active_client = _resolve_client(http_client)
    seen = set(known_urls or ()) | set(known_ids or ())
    urls_to_fetch: List[str] = list(detail_urls) if detail_urls is not None else []

    if not urls_to_fetch:
        for list_url in (list(list_urls) if list_urls is not None else [DEFAULT_LIST_URL]):
            resp = active_client.get(list_url)
            if not resp.ok or not resp.text:
                logger.warning(
                    "CamboJob listing fetch stopped safely: %s (%s)",
                    list_url,
                    resp.error or f"http_{resp.status_code}",
                )
                if resp.stopped_by_rate_limit or resp.error in (
                    "cloudflare_challenge_detected",
                    "http_403_blocked",
                    "disallowed_by_robots_txt",
                ):
                    return
                continue
            for abs_url in _extract_links_from_listing(resp.text):
                if abs_url not in urls_to_fetch:
                    urls_to_fetch.append(abs_url)

    yielded = 0
    for job_url in urls_to_fetch:
        if yielded >= max_jobs:
            break
        if job_url in seen:
            continue  # Skip pinned/VIP ads already seen without cutting off newer jobs below
        resp = active_client.get(job_url)
        if not resp.ok or not resp.text:
            logger.warning(
                "CamboJob job fetch stopped safely: %s (%s)",
                job_url,
                resp.error or f"http_{resp.status_code}",
            )
            if resp.stopped_by_rate_limit or resp.error in (
                "cloudflare_challenge_detected",
                "http_403_blocked",
                "disallowed_by_robots_txt",
            ):
                return
            continue
        soup = parse_html(resp.text)
        json_ld = extract_job_posting_jsonld(soup)
        block_html, visible_text = extract_job_block(soup)
        if not visible_text:
            continue
        final_url = resp.final_url or job_url
        yielded += 1
        yield RawScrapedJob(
            source_platform="cambojob",
            source_name="CamboJob",
            external_id=final_url,
            source_url=final_url,
            raw_text=visible_text,
            raw_language=detect_language(visible_text),
            raw_payload={
                "format": "html",
                "html": block_html,
                "json_ld": json_ld,
                "url": final_url,
            },
            content_hash=compute_raw_content_hash("cambojob", final_url, final_url, visible_text),
            processing_status="pending",
        )
