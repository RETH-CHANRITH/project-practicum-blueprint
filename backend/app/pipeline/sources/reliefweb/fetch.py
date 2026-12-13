"""
backend/app/pipeline/sources/reliefweb/fetch.py
===============================================
Pure Stage 1 (Connect) for ReliefWeb Cambodia Jobs (official UN OCHA RSS feed).

Strict module rules:
  - Knows ONLY ReliefWeb Cambodia RSS URL, XML item tags, and polite delay.
  - Direct HTTP by default (`proxy=False`); optional per-source proxy via
    `settings.is_proxy_enabled_for("reliefweb")`.
  - Respects `robots.txt` (fail-closed) and stops cleanly on rate limits or blocks.
  - NEVER touches the database and NEVER cleans/normalizes values.
"""

from __future__ import annotations

from datetime import datetime
import logging
from typing import Iterable, Iterator, Optional, Set
import xml.etree.ElementTree as ET

from app.core.config import settings
from app.models.models import RawScrapedJob
from app.pipeline.tools.html import parse_html
from app.pipeline.tools.http import HttpClient
from app.pipeline.tools.raw_hash import compute_raw_content_hash
from app.pipeline.tools.text_rules import detect_language

logger = logging.getLogger(__name__)

# C48 is Cambodia in ReliefWeb's official taxonomy (country=103 was Gibraltar).
DEFAULT_RSS_URL = "https://reliefweb.int/jobs/rss.xml?list=Cambodia%20Jobs&advanced-search=%28C48%29"

client = HttpClient(delay=3.0, proxy=False)


def _resolve_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("reliefweb"):
        return HttpClient(delay=3.0, proxy=True)
    return client


def fetch(
    since: Optional[datetime] = None,
    *,
    feed_urls: Optional[Iterable[str]] = None,
    known_urls: Optional[Set[str]] = None,
    known_ids: Optional[Set[str]] = None,
    http_client: Optional[HttpClient] = None,
    max_jobs: int = 20,
) -> Iterator[RawScrapedJob]:
    """Yield one new, unsaved `RawScrapedJob` per ReliefWeb Cambodia RSS item."""
    active_client = _resolve_client(http_client)
    seen = set(known_urls or ()) | set(known_ids or ())
    yielded = 0

    for feed_url in (list(feed_urls) if feed_urls is not None else [DEFAULT_RSS_URL]):
        resp = active_client.get(feed_url)
        if not resp.ok or not resp.text:
            logger.warning(
                "ReliefWeb RSS fetch stopped safely: %s (%s)",
                feed_url,
                resp.error or f"http_{resp.status_code}",
            )
            if resp.stopped_by_rate_limit:
                return
            continue

        try:
            root = ET.fromstring(resp.text.lstrip())
        except ET.ParseError as exc:
            logger.warning("ReliefWeb RSS parse error for %s: %s", feed_url, exc)
            continue

        for item in root.findall(".//item"):
            if yielded >= max_jobs:
                return
            link = (item.findtext("link") or "").strip()
            guid = (item.findtext("guid") or link).strip()
            title = (item.findtext("title") or "").strip()
            raw_desc = (item.findtext("description") or "").strip()
            pub_date = (item.findtext("pubDate") or "").strip() or None
            author_org = (item.findtext("author") or "").strip()
            source_tag = (item.findtext("source") or "").strip()
            if author_org:
                source_org = author_org
            elif source_tag and not source_tag.lower().startswith("reliefweb"):
                source_org = source_tag
            else:
                source_org = None

            ext_id = guid or link
            if not ext_id or not title:
                continue
            if ext_id in seen or (link and link in seen):
                break  # "Ask less": stop at first already-known RSS entry

            desc_text = parse_html(raw_desc).get_text("\n", strip=True) if raw_desc else title
            combined_text = f"{title}\n\n{desc_text}".strip()
            yield RawScrapedJob(
                source_platform="reliefweb",
                source_name="ReliefWeb",
                external_id=ext_id,
                source_url=link or None,
                raw_text=combined_text,
                raw_posted_at=pub_date,
                raw_company=source_org,
                raw_language=detect_language(combined_text),
                raw_payload={
                    "format": "rss",
                    "title": title,
                    "link": link,
                    "pub_date": pub_date,
                    "organization": source_org,
                    "description_html": raw_desc,
                },
                content_hash=compute_raw_content_hash("reliefweb", ext_id, link or None, combined_text),
                processing_status="pending",
            )
            yielded += 1
