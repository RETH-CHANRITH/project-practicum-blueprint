"""
backend/app/pipeline/sources/camhr/parse.py
===========================================
Stage 2 (Parse) for CamHR raw posts.
Reads CamHR's public JSON payload when present, or falls back to the shared
HTML / JSON-LD page reader (`tools/job_page.py`), returning an in-memory
`ParsedPost` or raising `NotAJob`.

Unknown fields (such as missing date or missing location) stay `None`.
"""

from __future__ import annotations

from typing import Any, List, Optional

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.job_page import parse_job_page
from app.pipeline.tools.text_rules import extract_contacts_list


def _label(obj: Any) -> Optional[str]:
    if isinstance(obj, dict):
        val = obj.get("label") or obj.get("name")
        return str(val).strip() if val else None
    if isinstance(obj, str) and obj.strip():
        return obj.strip()
    return None


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from a CamHR `RawScrapedJob`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    if payload.get("format") == "json" and isinstance(payload.get("job"), dict):
        item = payload["job"]
        title = str(item.get("title") or "").strip()
        if len(title) < 3:
            raise NotAJob("missing_job_title")

        employer = item.get("employer") if isinstance(item.get("employer"), dict) else {}
        company = (
            str(employer.get("company") or "").strip()
            or (raw.raw_company or "").strip()
            or None
        )
        logo_url = (
            str(employer.get("logo") or "").strip()
            or raw.raw_company_logo_url
            or None
        )

        locs: List[str] = []
        for loc in item.get("locations") or []:
            if isinstance(loc, dict):
                loc_lbl = _label(loc.get("locationId"))
                if loc_lbl and loc_lbl not in locs:
                    locs.append(loc_lbl)
        location = ", ".join(locs) if locs else (str(item.get("address") or "").strip() or None)

        description = (raw.raw_text or "").strip() or title
        posted = str(item.get("pubdate") or item.get("firstPubdate") or raw.raw_posted_at or "").strip() or None
        deadline = str(item.get("expdate") or raw.raw_deadline or "").strip() or None
        salary = _label(item.get("salaryId")) or (raw.raw_salary or "").strip() or None
        job_type = _label(item.get("termId")) or (raw.raw_job_type or "").strip() or None
        experience_level = _label(item.get("jobLevelId")) or (raw.raw_experience_level or "").strip() or None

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
            company_logo_url=logo_url,
        )

    return parse_job_page(raw)
