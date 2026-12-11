"""
backend/app/pipeline/sources/jobnet/parse.py
============================================
Stage 2 (Parse) for JobNet raw posts.
Tries the shared HTML/JSON-LD page reader first; when JobNet's job block omits
an `<h1>` tag, reads JobNet's header lines (title, optional category in parens,
company, location) from the block text in the source's own words.
"""

from __future__ import annotations

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.job_page import parse_job_page
from app.pipeline.tools.text_rules import (
    extract_contacts_list,
    extract_location_hint,
    extract_raw_deadline_hint,
    extract_raw_salary_hint,
)


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from a JobNet `RawScrapedJob`, or raise `NotAJob`."""
    try:
        return parse_job_page(raw)
    except NotAJob as exc:
        if exc.reason != "missing_job_title":
            raise

    description = (raw.raw_text or "").strip()
    lines = [ln.strip() for ln in description.splitlines() if ln.strip()]
    if len(description) < 40 or not lines:
        raise NotAJob("missing_job_title")

    # JobNet detail blocks lead with: Title / optional (Category) / Company / Location
    title = lines[0]
    if len(title) < 3 or len(title) > 140 or title.lower().startswith("jobnet support"):
        raise NotAJob("missing_job_title")

    idx = 1
    if idx < len(lines) and lines[idx].startswith("(") and lines[idx].endswith(")"):
        idx += 1
    company = (raw.raw_company or "").strip() or (lines[idx] if idx < len(lines) and len(lines[idx]) <= 120 else None)
    location = (raw.raw_location or "").strip() or extract_location_hint(description)

    return ParsedPost(
        title=title,
        company=company,
        salary=(raw.raw_salary or "").strip() or extract_raw_salary_hint(description),
        location=location,
        posted=(raw.raw_posted_at or "").strip() or None,
        deadline=(raw.raw_deadline or "").strip() or extract_raw_deadline_hint(description),
        contacts=extract_contacts_list(description),
        description=description,
        job_type=(raw.raw_job_type or "").strip() or None,
        work_arrangement=(raw.raw_work_arrangement or "").strip() or None,
        experience_level=(raw.raw_experience_level or "").strip() or None,
        application_url=raw.raw_application_url or raw.source_url,
        company_url=raw.raw_company_url,
        company_logo_url=raw.raw_company_logo_url,
    )
