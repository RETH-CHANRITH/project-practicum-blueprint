"""
backend/app/pipeline/sources/jobify/parse.py
============================================
Stage 2 (Parse) for Jobify raw posts.
Reads Jobify's public JSON payload when present, or falls back to the shared
HTML / JSON-LD page reader (`tools/job_page.py`), returning an in-memory
`ParsedPost` or raising `NotAJob`.

Unknown fields (such as missing date or missing location) stay `None`.
"""

from __future__ import annotations

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.job_page import parse_job_page
from app.pipeline.tools.text_rules import extract_contacts_list


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from a Jobify `RawScrapedJob`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    if payload.get("format") == "json" and isinstance(payload.get("job"), dict):
        item = payload["job"]
        title = str(item.get("job_title") or "").strip()
        if len(title) < 3:
            raise NotAJob("missing_job_title")

        company = (
            str(item.get("company_name") or "").strip()
            or (raw.raw_company or "").strip()
            or None
        )
        loc_parts = [
            str(item.get(k) or "").strip()
            for k in ("district", "city_province")
            if str(item.get(k) or "").strip()
        ]
        location = ", ".join(loc_parts) if loc_parts else None

        description = (raw.raw_text or "").strip() or title
        posted = str(item.get("created_at") or raw.raw_posted_at or "").strip() or None
        deadline = str(item.get("closing_date") or raw.raw_deadline or "").strip() or None
        salary = (raw.raw_salary or "").strip() or str(item.get("salary") or "").strip() or None
        job_type = str(item.get("job_type") or raw.raw_job_type or "").strip() or None
        experience_level = str(item.get("job_level") or raw.raw_experience_level or "").strip() or None

        return ParsedPost(
            title=title,
            company=company,
            salary=salary,
            location=location,
            posted=posted,
            deadline=deadline,
            contacts=extract_contacts_list(description),
            description=description,
            job_type=job_type,
            experience_level=experience_level,
            application_url=str(payload.get("url") or raw.source_url or "").strip() or None,
        )

    return parse_job_page(raw)
