"""
backend/app/pipeline/sources/bongthom/fetch.py
==============================================
Pure Stage 1 (Connect) for BongThom Cambodia (`https://www.bongthom.com`).

Strict module rules:
  - Knows ONLY BongThom URLs, link selectors, and polite delay.
  - NEVER touches the database and NEVER cleans/normalizes values.
  - Yields unsaved `RawScrapedJob` rows; `run.py` handles persistence.
  - Keeps ONLY the job `<article>` / detail block (no `<nav>` menus/scripts)
    plus extracted `json_ld` in `raw_payload`:
      {"format": "html", "html": "<article ...>...</article>", "json_ld": {...}}
"""

from __future__ import annotations

from datetime import datetime
import re
from typing import Iterable, Iterator, List, Optional, Set
import urllib.parse
import xml.etree.ElementTree as ET

from app.core.config import settings
from app.models.models import RawScrapedJob
from app.pipeline.tools.html import extract_job_block, parse_html
from app.pipeline.tools.http import HttpClient
from app.pipeline.tools.jsonld import extract_job_posting_jsonld
from app.pipeline.tools.text_rules import detect_language
from app.pipeline.tools.raw_hash import compute_raw_content_hash

BASE_URL = "https://www.bongthom.com"
# BongThom's job_list.html is JS-rendered; its official RSS feed publishes live job_detail URLs.
DEFAULT_LIST_URL = f"{BASE_URL}/rss.xml"

client = HttpClient(delay=3.0, proxy=False)


def _resolve_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("bongthom"):
        return HttpClient(delay=3.0, proxy=True)
    return client


def _extract_links_from_listing(body: str) -> List[str]:
    """Extract job_detail URLs from BongThom's RSS feed (or an HTML list page)."""
    links: List[str] = []
    text = (body or "").lstrip()
    if text.startswith("<?xml") or "<rss" in text[:400].lower():
        try:
            root = ET.fromstring(text)
            for item in root.findall(".//item/link"):
                href = (item.text or "").strip()
                if href and "job_detail" in href.lower() and href not in links:
                    links.append(href.split("#")[0])
            if links:
                return links
        except ET.ParseError:
            pass
    soup = parse_html(body)
    for a in soup.find_all("a", href=True):
        href = a["href"].strip()
        if "job_detail" in href.lower() or "/jobs/" in href.lower():
            abs_url = urllib.parse.urljoin(BASE_URL, href).split("#")[0]
            if abs_url not in links:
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
    max_jobs: int = 15,
) -> Iterator[RawScrapedJob]:
    """Yield one new, unsaved `RawScrapedJob` per BongThom job page."""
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
            for abs_url in _extract_links_from_listing(resp.text):
                if abs_url not in urls_to_fetch:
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
        h1_el = soup.find("h1")
        page_heading = h1_el.get_text(" ", strip=True) if h1_el else None
        final_url = resp.final_url or job_url
        yield RawScrapedJob(
            source_platform="bongthom",
            source_name="BongThom",
            external_id=final_url,
            source_url=final_url,
            raw_text=visible_text,
            raw_language=detect_language(visible_text),
            raw_payload={
                "format": "html",
                "html": block_html,
                "json_ld": json_ld,
                "heading": page_heading,
                "url": final_url,
            },
            content_hash=compute_raw_content_hash("bongthom", final_url, final_url, visible_text),
            processing_status="pending",
        )
