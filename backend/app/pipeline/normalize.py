"""
backend/app/pipeline/normalize.py
=================================
Pure Stage 3a (Normalize) — shared by all sources, ZERO database access.

Takes a `ParsedPost` (in the source's own words) and its `RawScrapedJob`
metadata, turns them into standard JobMatch values, and returns a plain `dict`
of `job_listings` values.

Strict module rules:
  - NEVER touches the database.
  - NEVER names a source.
  - Unknown stays empty: no fake date of today, no default Phnom Penh.
"""

from __future__ import annotations

import re
from typing import Any, Dict, Optional, Tuple

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import ParsedPost
from app.pipeline.tools.text_rules import (
    CAMBODIA_PROVINCE_REGISTRY,
    _normalize_location,
    parse_date_or_none,
    parse_deadline_date,
    parse_openings,
    parse_salary_values,
    split_contacts,
)
from app.services.dedup_manager import compute_dedup_hash
from app.services.job_classifier import (
    canonicalize_experience_level,
    normalize_job_type,
    normalize_work_arrangement,
)
from app.services.job_cleaner import clean_company_name, clean_job_title

_LOCATION_PREFIX_RE = re.compile(
    r"^(?:location|work\s*location|place|address|ទីតាំង(?:រោងចក្រ|ការងារ)?)\s*[:៖\-–]\s*",
    re.IGNORECASE,
)
_BOGUS_LOCATION_RE = re.compile(
    r"^(?:google\s*maps?|maps?|map\s+link|link|click\s+here|see\s+(?:poster|map|below)|tba|tbd|n/?a|none|null|unknown)$",
    re.IGNORECASE,
)


def normalize_location_value(raw_location: Optional[str]) -> Tuple[str, Optional[str]]:
    """
    Normalize a location ONLY when the post explicitly names a place.
    Unknown stays empty (`""`, `None`) — never fakes `'Phnom Penh'`.
    """
    raw = _LOCATION_PREFIX_RE.sub("", (raw_location or "").strip()).strip()
    if not raw:
        return "", None

    low = raw.lower()
    if (
        _BOGUS_LOCATION_RE.match(raw)
        or low.startswith(("http://", "https://"))
        or "maps.app.goo.gl" in low
        or "goo.gl/maps" in low
    ):
        return "", None
    explicit_cambodia_match = False
    for variations in CAMBODIA_PROVINCE_REGISTRY.values():
        if any(v in low for v in variations):
            explicit_cambodia_match = True
            break

    if explicit_cambodia_match:
        norm = _normalize_location(low)
        display = norm.replace(", Cambodia", "").strip() or raw
        return display[:100], norm[:100]

    if "remote" in low:
        return "Remote", "Remote"

    return raw[:100], raw[:100]


def normalize(
    parsed: ParsedPost,
    raw: Optional[RawScrapedJob] = None,
) -> Dict[str, Any]:
    """
    Convert a `ParsedPost` (the post's own words) into a plain `dict` of
    standardized `job_listings` values. Zero DB access, zero source names.
    """
    cleaned_title = clean_job_title(parsed.title or "") or (parsed.title or "Untitled Vacancy")
    cleaned_company = clean_company_name(parsed.company or "") or "Cambodia Hiring Organization"

    location_display, normalized_location = normalize_location_value(parsed.location)

    work_arrangement = normalize_work_arrangement(
        raw_val=parsed.work_arrangement,
        title=cleaned_title,
        text=parsed.description,
        default="on-site",
    )
    job_type = normalize_job_type(
        job_type_raw=parsed.job_type,
        title=cleaned_title,
        text=parsed.description,
    )
    experience_level = canonicalize_experience_level(
        level_raw=parsed.experience_level,
        title=cleaned_title,
        fallback="internship" if job_type == "internship" else "entry",
    )

    salary_source = f"{parsed.salary or ''}\n{parsed.description or ''}"
    sal_min, sal_max, sal_curr, sal_period, sal_neg = parse_salary_values(salary_source)

    apply_email, apply_phone, apply_telegram = split_contacts(parsed.contacts)

    posted_at = parse_date_or_none(parsed.posted)
    deadline = parse_deadline_date(parsed.deadline) or parse_deadline_date(parsed.description)
    openings = max(1, int(parse_openings(f"{parsed.title or ''}\n{parsed.description or ''}") or 1))

    source_platform = (raw.source_platform if raw is not None else "") or ""
    source_name = (raw.source_name if raw is not None else "") or source_platform
    source_url = (raw.source_url if raw is not None else None) or parsed.application_url or ""
    source_post_id = (raw.external_id if raw is not None else None) or None

    dedup_hash = compute_dedup_hash(
        cleaned_title,
        cleaned_company,
        normalized_location or location_display,
    )

    return {
        "source_platform": source_platform,
        "source": source_name,
        "source_url": source_url,
        "source_post_id": str(source_post_id) if source_post_id else None,
        "title": cleaned_title[:200],
        "raw_title": (parsed.title or cleaned_title)[:255],
        "company": cleaned_company[:150],
        "company_url": parsed.company_url,
        "company_logo_url": parsed.company_logo_url,
        "location": location_display,
        "normalized_location": normalized_location,
        "experience_level": experience_level,
        "job_type": job_type,
        "work_arrangement": work_arrangement,
        "salary_min": sal_min,
        "salary_max": sal_max,
        "salary_currency": sal_curr or "USD",
        "salary_period": sal_period or "monthly",
        "is_negotiable": bool(sal_neg),
        "openings": openings,
        "description": parsed.description or "",
        "application_url": parsed.application_url or source_url or None,
        "apply_email": apply_email,
        "apply_phone": apply_phone,
        "apply_telegram": apply_telegram,
        "posted_at": posted_at,
        "deadline": deadline,
        "dedup_hash": dedup_hash,
    }
