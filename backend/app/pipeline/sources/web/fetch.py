"""
backend/app/pipeline/sources/web/fetch.py
=========================================
Stage 1 (Connect) for generic public job websites.

Strict module rules:
  - Knows only "a list of URLs": each URL is either a single job page or a
    listing page whose `/job/` / `/jobs/` links are followed (same host only).
  - Uses the shared polite `HttpClient` (delay, User-Agent, robots.txt, stops on
    429/503). A page disallowed by robots.txt is skipped, never forced.
  - NEVER touches the database and NEVER cleans values.
"""

from __future__ import annotations

from datetime import datetime
from typing import Iterable, Iterator, List, Optional, Set
import urllib.parse

from app.core.config import settings
from app.models.models import RawScrapedJob
from app.pipeline.tools.html import extract_job_block, parse_html
from app.pipeline.tools.http import HttpClient
from app.pipeline.tools.jsonld import extract_job_posting_jsonld
from app.pipeline.tools.raw_hash import compute_raw_content_hash
from app.pipeline.tools.text_rules import detect_language

client = HttpClient(delay=3.0, proxy=False)


def _resolve_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("web"):
        return HttpClient(delay=3.0, proxy=True)
    return client


def _configured_urls() -> List[str]:
    raw = (getattr(settings, "WEB_SOURCE_URLS", "") or "").strip()
    return [u.strip() for u in raw.split(",") if u.strip().lower().startswith(("http://", "https://"))]


def _job_links(page_url: str, html: str) -> List[str]:
    host = urllib.parse.urlparse(page_url).netloc
    soup = parse_html(html)
    links: List[str] = []
    for a in soup.find_all("a", href=True):
        abs_url = urllib.parse.urljoin(page_url, a["href"].strip()).split("#")[0]
        low = abs_url.lower()
        if urllib.parse.urlparse(abs_url).netloc != host:
            continue
        if ("/job/" in low or "/jobs/" in low or "/vacancy/" in low) and abs_url != page_url and abs_url not in links:
            links.append(abs_url)
    return links


def fetch(
    since: Optional[datetime] = None,
    *,
    urls: Optional[Iterable[str]] = None,
    known_ids: Optional[Set[str]] = None,
    http_client: Optional[HttpClient] = None,
    max_jobs: int = 15,
) -> Iterator[RawScrapedJob]:
    """Yield one new, unsaved `RawScrapedJob` per web job page."""
    active_client = _resolve_client(http_client)
    seen = set(known_ids or ())
    targets = list(urls) if urls is not None else _configured_urls()

    for target in targets:
        job_urls: List[str] = []
        first = active_client.get(target)
        if not first.ok or not first.text:
            if first.stopped_by_rate_limit:
                return
            continue
        links = _job_links(first.final_url or target, first.text)
        if links:
            job_urls = links[:max_jobs]
            pages = None  # fetch each link below
        else:
            job_urls = [target]
            pages = {target: first}  # target itself is the job page

        for job_url in job_urls:
            if job_url in seen:
                continue
            resp = pages[job_url] if pages else active_client.get(job_url)
            if not resp.ok or not resp.text:
                if resp.stopped_by_rate_limit:
                    return
                continue
            soup = parse_html(resp.text)
            json_ld = extract_job_posting_jsonld(soup)
            block_html, visible_text = extract_job_block(soup)
            if not visible_text:
                continue
            final_url = resp.final_url or job_url
            yield RawScrapedJob(
                source_platform="web",
                source_name=urllib.parse.urlparse(final_url).netloc or "Web",
                external_id=final_url,
                source_url=final_url,
                raw_text=visible_text,
                raw_language=detect_language(visible_text),
                raw_payload={"format": "html", "html": block_html, "json_ld": json_ld, "url": final_url},
                content_hash=compute_raw_content_hash("web", final_url, final_url, visible_text),
                processing_status="pending",
            )
