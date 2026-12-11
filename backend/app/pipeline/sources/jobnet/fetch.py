"""
backend/app/pipeline/sources/jobnet/fetch.py
============================================
Pure Stage 1 (Connect) for JobNet Cambodia (`https://www.jobnet.com.kh`).

Strict module rules:
  - Knows ONLY JobNet URLs, link selectors, and polite delay.
  - NEVER touches the database and NEVER cleans/normalizes values.
  - Yields unsaved `RawScrapedJob` rows; `run.py` handles persistence.
  - Keeps ONLY the job `<article>` / detail block (no `<nav>` menus/scripts)
    plus extracted `json_ld` in `raw_payload`:
      {"format": "html", "html": "<article ...>...</article>", "json_ld": {...}}
  - Proxy stays off by default (`proxy=False`); turn on only if explicitly needed
    after checking site terms and robots.txt.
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
from app.pipeline.tools.text_rules import detect_language
from app.pipeline.tools.raw_hash import compute_raw_content_hash

BASE_URL = "https://www.jobnet.com.kh"
DEFAULT_LIST_URL = f"{BASE_URL}/jobs"

client = HttpClient(delay=3.0, proxy=False)


def _resolve_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("jobnet"):
        return HttpClient(delay=3.0, proxy=True)
    return client


def fetch(
    since: Optional[datetime] = None,
    *,
    list_urls: Optional[Iterable[str]] = None,
    detail_urls: Optional[Iterable[str]] = None,
    known_urls: Optional[Set[str]] = None,
    known_ids: Optional[Set[str]] = None,
    http_client: Optional[HttpClient] = None,
    max_jobs: int = 15,
) -> Iterator[RawScrapedJob]:
    """Yield one new, unsaved `RawScrapedJob` per JobNet job page."""
    active_client = _resolve_client(http_client)
    seen = set(known_urls or ()) | set(known_ids or ())
    urls_to_fetch: List[str] = list(detail_urls) if detail_urls is not None else []

    if not urls_to_fetch:
        for list_url in (list(list_urls) if list_urls is not None else [DEFAULT_LIST_URL]):
            resp = active_client.get(list_url)
            if not resp.ok or not resp.text:
                if resp.stopped_by_rate_limit:
                    return
                continue
            soup = parse_html(resp.text)
            for a in soup.find_all("a", href=True):
                href = a["href"].strip()
                abs_url = urllib.parse.urljoin(BASE_URL, href).split("#")[0]
                path = urllib.parse.urlparse(abs_url).path.lower()
                # Match actual JobNet job detail URLs (/job/<slug>/<id> or /job/<id>),
                # skipping nav/category/login links like /jobs/job-functions or /job-seeker/...
                if path.startswith("/job/") and "/job-seeker/" not in path and abs_url not in urls_to_fetch:
                    urls_to_fetch.append(abs_url)

    for job_url in urls_to_fetch[:max_jobs]:
        if job_url in seen:
            break  # "Ask less": stop at first already-known post
        resp = active_client.get(job_url)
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
            source_platform="jobnet",
            source_name="JobNet",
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
            content_hash=compute_raw_content_hash("jobnet", final_url, final_url, visible_text),
            processing_status="pending",
        )
