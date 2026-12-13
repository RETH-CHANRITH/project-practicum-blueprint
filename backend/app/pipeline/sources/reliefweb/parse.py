"""
backend/app/pipeline/sources/reliefweb/parse.py
===============================================
Stage 2 (Parse) for ReliefWeb Cambodia RSS items: extracts fields in the
source's own words into an in-memory `ParsedPost` or raises `NotAJob`.
Unknown dates and locations stay `None`.
"""

from __future__ import annotations

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.text_rules import (
    extract_contacts_list,
    extract_location_hint,
    extract_raw_deadline_hint,
    extract_raw_salary_hint,
)


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from a ReliefWeb `RawScrapedJob`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    title = str(payload.get("title") or "").strip()
    description = (raw.raw_text or "").strip()

    if not title and description:
        first_line = next((ln.strip() for ln in description.splitlines() if ln.strip()), "")
        title = first_line
    if not title or len(title) < 3:
        raise NotAJob("missing_job_title")

    company = (
        str(payload.get("organization") or "").strip()
        or (raw.raw_company or "").strip()
        or None
    )
    posted = (
        str(payload.get("pub_date") or "").strip()
        or (raw.raw_posted_at or "").strip()
        or None
    )

    return ParsedPost(
        title=title,
        company=company,
        salary=(raw.raw_salary or "").strip() or extract_raw_salary_hint(description),
        location=(raw.raw_location or "").strip() or extract_location_hint(description),
        posted=posted,
        deadline=(raw.raw_deadline or "").strip() or extract_raw_deadline_hint(description),
        contacts=extract_contacts_list(description),
        description=description,
        application_url=str(payload.get("link") or raw.source_url or "").strip() or None,
    )
