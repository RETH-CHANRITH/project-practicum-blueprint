"""
backend/app/pipeline/sources/linkedin/fetch.py
==============================================
Stage 1 (Connect) for LinkedIn via an AUTHORIZED channel only: an approved
LinkedIn Partner API (`LINKEDIN_API_BASE_URL` + `LINKEDIN_ACCESS_TOKEN`) or an
explicitly authorized JSON feed (`LINKEDIN_AUTHORIZED_FEED_URL`).

Strict module rules:
  - Does nothing (yields nothing) unless `LINKEDIN_PARTNER_API_ENABLED` and valid
    credentials are configured.
  - Never scrapes linkedin.com pages, never logs in, never uses a proxy, and stops
    on HTTP 401/403/429/999 (handled inside `linkedin_client`).
  - NEVER touches the database. Yields unsaved `RawScrapedJob` rows.
"""

from __future__ import annotations

from datetime import date, datetime
import json
import logging
from typing import Iterator, Optional, Set

from app.models.models import RawScrapedJob
from app.pipeline.tools.raw_hash import compute_raw_content_hash
from app.pipeline.tools.text_rules import detect_language
from app.services.linkedin_client import fetch_authorized_linkedin_jobs, is_authorized_linkedin_configured
from app.services.monid_linkedin_client import fetch_monid_linkedin_jobs, is_monid_linkedin_configured

logger = logging.getLogger(__name__)


def _json_safe(record: dict) -> dict:
    return {k: (v.isoformat() if isinstance(v, (date, datetime)) else v) for k, v in record.items()}


def fetch(
    since: Optional[datetime] = None,
    *,
    keywords: Optional[str] = None,
    location: str = "Cambodia",
    limit: int = 25,
    known_ids: Optional[Set[str]] = None,
) -> Iterator[RawScrapedJob]:
    """Yield one new, unsaved `RawScrapedJob` per LinkedIn job record
    (via Monid `crawl4ai /linkedin/jobs` when enabled, else authorized Partner API/feed)."""
    if is_monid_linkedin_configured():
        # Respect the configured cooldown (default 4h) on scheduled runs; manual keyword triggers run immediately
        result = fetch_monid_linkedin_jobs(
            keywords=keywords,
            location=location,
            respect_cooldown=not bool(keywords),
        )
    elif is_authorized_linkedin_configured():
        result = fetch_authorized_linkedin_jobs(keywords=keywords, location=location, limit=limit)
    else:
        logger.info("LinkedIn source skipped: neither Monid API nor authorized partner feed is configured.")
        return

    if not result.ok:
        logger.warning("LinkedIn fetch stopped safely: %s (%s)", result.status, result.error)
        return

    seen = set(known_ids or ())
    for record in result.jobs:
        url = record.get("source_url") or ""
        ext_id = str(record.get("job_id") or url)
        if ext_id in seen or url in seen:
            continue
        text = (record.get("description") or "").strip()
        if not text:
            continue
        yield RawScrapedJob(
            source_platform="linkedin",
            source_name="LinkedIn",
            external_id=ext_id,
            source_url=url or None,
            raw_text=text,
            raw_language=detect_language(text),
            raw_payload={"format": "json", "record": _json_safe(record)},
            content_hash=compute_raw_content_hash("linkedin", ext_id, url, text + json.dumps(_json_safe(record), sort_keys=True, default=str)),
            processing_status="pending",
        )
