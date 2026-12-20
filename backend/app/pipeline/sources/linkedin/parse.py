"""
backend/app/pipeline/sources/linkedin/parse.py
==============================================
Stage 2 (Parse) for LinkedIn raw rows: maps the authorized JSON record's keys to
`ParsedPost` fields in the source's own words. No database access.
"""

from __future__ import annotations

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.text_rules import extract_contacts_list
from app.services.monid_linkedin_client import (
    is_ai_training_gig_spam,
    is_valid_cambodia_linkedin_location,
)


def _salary_text(rec: dict) -> str | None:
    raw_sal = str(rec.get("salary_raw") or rec.get("salary") or "").strip()
    if raw_sal:
        return raw_sal
    lo, hi, cur, per = rec.get("salary_min"), rec.get("salary_max"), rec.get("salary_currency"), rec.get("salary_period")
    if lo is None and hi is None:
        return None
    span = f"{lo} - {hi}" if lo is not None and hi is not None else str(lo if lo is not None else hi)
    return " ".join(p for p in (str(cur or ""), span, f"/ {per}" if per else "") if p).strip() or None


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Map an authorized LinkedIn JSON record to `ParsedPost`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    rec = payload.get("record") if isinstance(payload.get("record"), dict) else None
    if rec is None:
        raise NotAJob("linkedin_record_missing")

    title = (rec.get("raw_title") or rec.get("title") or "").strip()
    if len(title) < 3:
        raise NotAJob("missing_job_title")
    company = (rec.get("company") or "").strip()
    if is_ai_training_gig_spam(title, company):
        raise NotAJob("ai_training_gig_spam")
    location = (rec.get("location") or "").strip()
    if rec.get("source_provider") == "monid_crawl4ai" and location and not is_valid_cambodia_linkedin_location(location):
        raise NotAJob("invalid_cambodia_location")
    description = (raw.raw_text or "").strip()
    if len(description) < 20:
        raise NotAJob("text_too_short")

    return ParsedPost(
        title=title,
        company=company or None,
        salary=_salary_text(rec),
        location=location or None,
        posted=str(rec.get("posted_at") or rec.get("posted_on") or "") or None,
        deadline=None,
        contacts=extract_contacts_list(description),
        description=description,
        job_type=(rec.get("employment_type") or "").strip() or None,
        experience_level=(rec.get("seniority") or "").strip() or None,
        application_url=rec.get("source_url") or raw.source_url,
        company_url=rec.get("company_url"),
        company_logo_url=rec.get("company_logo_url"),
    )
