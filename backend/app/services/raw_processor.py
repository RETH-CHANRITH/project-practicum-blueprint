"""
backend/app/services/raw_processor.py
=====================================
Stage 2 (Bronze -> Silver/Gold) ETL processor.

Reads strictly `processing_status = 'pending'` rows from `raw_scraped_jobs`,
applies quality gates, cleaning, normalization, AI classification
(Rule -> MiniLM -> Gemini), company resolution, canonical skill extraction,
and cross-source deduplication, and loads ONLY clean validated jobs into
`job_listings` while updating strict lineage on `raw_scraped_jobs`.
"""

from __future__ import annotations

import logging
import re
from datetime import date, datetime, timezone
from typing import Any, Dict, Optional

from sqlalchemy.orm import Session

from app.models.models import RawScrapedJob, Skill
from app.services.company_resolver import resolve_company
from app.services.dedup_manager import save_job_with_dedup
from app.services.job_classifier import classify_job
from app.services.job_cleaner import (
    canonical_job_level,
    clean_company_name,
    clean_job_title,
    clean_location,
    extract_canonical_skill_names,
    infer_category_fallback,
    infer_job_subcategory,
    is_non_job_post,
    recover_title_from_description,
)
from app.services.raw_staging import (
    mark_raw_job_failed,
    mark_raw_job_processed,
    mark_raw_job_rejected,
    normalize_source_platform,
)

logger = logging.getLogger(__name__)

_PLATFORM_DISPLAY_NAME = {
    "telegram": "Telegram",
    "bongthom": "BongThom",
    "linkedin": "LinkedIn",
    "jobnet": "JobNet",
    "khmer24": "Khmer24",
    "cambojob": "CamboJob",
    "web": "Web",
}

_EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
_PHONE_RE = re.compile(r"(?:\+?855[\s\-]?|0)(?:\d[\s\-]?){7,9}\d")
_TG_RE = re.compile(r"(?:https?://)?t\.me/([A-Za-z0-9_]{4,32})|@([A-Za-z0-9_]{4,32})")
_SKIP_TG_HANDLES = frozenset({
    "internshipscambodia",
    "cbjobopportunity",
    "cambodiajobopportunity",
    "camhr_jobs",
    "bongthom",
    "jobnetcambodia",
})


def _extract_contacts(raw_text: str, raw_payload: Optional[Dict[str, Any]]) -> Dict[str, Optional[str]]:
    payload = raw_payload if isinstance(raw_payload, dict) else {}
    email = payload.get("apply_email")
    phone = payload.get("apply_phone")
    tg = payload.get("apply_telegram")

    if not email:
        m = _EMAIL_RE.search(raw_text)
        if m:
            email = m.group(0).strip()
    if not phone:
        m = _PHONE_RE.search(raw_text)
        if m:
            phone = re.sub(r"\s+", " ", m.group(0)).strip()
    if not tg:
        for m in _TG_RE.finditer(raw_text):
            handle = (m.group(1) or m.group(2) or "").strip()
            if handle and handle.lower() not in _SKIP_TG_HANDLES:
                # Guard against email domain false positives
                if f"@{handle}" in (email or ""):
                    continue
                tg = f"@{handle}"
                break

    return {
        "apply_email": email,
        "apply_phone": phone,
        "apply_telegram": tg,
    }


def _parse_iso_date(raw_value: Optional[str]) -> Optional[date]:
    if not raw_value:
        return None
    text = str(raw_value).strip()
    m = re.search(r"(\d{4}-\d{2}-\d{2})", text)
    if m:
        try:
            return date.fromisoformat(m.group(1))
        except ValueError:
            return None
    return None


def _split_bongthom_with_company(title: str, company: Optional[str]) -> tuple[str, Optional[str]]:
    """Split BongThom's '<Role> with <Company>' pattern if company is generic/missing."""
    generic = not company or company.strip().lower() in {
        "", "unknown", "cambodia hiring organization", "confidential",
    }
    if generic and re.search(r"\s+with\s+", title, flags=re.IGNORECASE):
        matches = list(re.finditer(r"\s+with\s+", title, flags=re.IGNORECASE))
        if matches:
            last = matches[-1]
            left = title[: last.start()].strip(" -–—|,.")
            right = title[last.end() :].strip(" -–—|,.")
            if len(left) >= 3 and len(right) >= 2:
                return left, right
    return title, company


def process_single_raw_job(db: Session, raw_job: RawScrapedJob) -> str:
    """
    Transform a single `pending` RawScrapedJob into a clean `job_listings` record
    (or strictly mark it `rejected`, `duplicate`, or `failed`).
    Returns the final `processing_status`.
    """
    from app.pipeline.tools.text_rules import _normalize_location, _parse_salary_from_text

    raw_text = (raw_job.raw_text or "").strip()
    raw_title = (raw_job.raw_title or "").strip()
    raw_company = (raw_job.raw_company or "").strip() or None
    payload = raw_job.raw_payload if isinstance(raw_job.raw_payload, dict) else {}

    try:
        with db.begin_nested():
            # 1. Strict quality gates: reject stubs & non-job announcements BEFORE job_listings
            if len(raw_text) < 60:
                mark_raw_job_rejected(db, raw_job, reason="stub_description")
                return "rejected"

            candidate_title = raw_title
            candidate_company = raw_company
            if raw_job.source_platform == "bongthom" and candidate_title:
                candidate_title, candidate_company = _split_bongthom_with_company(
                    candidate_title, candidate_company
                )

            is_non_job, non_job_reason = is_non_job_post(
                candidate_title or "",
                candidate_company,
                raw_text,
                raw_title=raw_title or None,
            )
            if is_non_job:
                mark_raw_job_rejected(db, raw_job, reason=non_job_reason or "non_job_post")
                return "rejected"

            cleaned_title = clean_job_title(candidate_title) if candidate_title else ""
            if not cleaned_title or cleaned_title.lower() in {"unknown", "job vacancy", "hiring"}:
                cleaned_title = recover_title_from_description(raw_text) or ""
            cleaned_title = clean_job_title(cleaned_title) if cleaned_title else ""

            if not cleaned_title or len(cleaned_title) < 3:
                mark_raw_job_rejected(db, raw_job, reason="missing_title")
                return "rejected"

            # 2. Clean location, salary & contacts
            loc_normalized = clean_location(
                _normalize_location(raw_job.raw_location or "Phnom Penh")
            )
            loc_display = re.sub(r",?\s*Cambodia\s*$", "", loc_normalized, flags=re.IGNORECASE).strip() or loc_normalized
            salary_source_text = f"{raw_job.raw_salary or ''}\n{raw_text}"
            s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(salary_source_text)
            contacts = _extract_contacts(raw_text, payload)

            # 3. AI + rule classification (Rule -> MiniLM -> Gemini)
            cls = classify_job(
                title=cleaned_title,
                description=raw_text,
                company=candidate_company or "",
            )
            job_category = cls.get("job_category") or infer_category_fallback(cleaned_title, raw_text)
            job_subcategory = cls.get("job_subcategory") or infer_job_subcategory(
                job_category, cleaned_title, raw_text
            )
            job_level = canonical_job_level(
                cls.get("job_level") or payload.get("job_level"),
                cleaned_title,
                raw_text,
            )

            # 4. Company resolution & canonical skills extraction
            company_name = clean_company_name(candidate_company)
            comp_obj, _method = resolve_company(db, company_name)
            canonical_company = comp_obj.name if comp_obj else company_name
            company_id = comp_obj.id if comp_obj else None

            available_skills = [row[0] for row in db.query(Skill.name).all()]
            skills = extract_canonical_skill_names(cleaned_title, raw_text, available_skills)

            # 5. Build clean job payload & deduplicate into `job_listings`
            source_display = _PLATFORM_DISPLAY_NAME.get(raw_job.source_platform, "Web")
            posted_at = _parse_iso_date(raw_job.raw_posted_at) or date.today()
            deadline = _parse_iso_date(raw_job.raw_deadline)

            from app.services.job_classifier import (
                canonicalize_experience_level,
                normalize_job_type,
                normalize_work_arrangement,
            )

            raw_wa = cls.get("work_arrangement") or raw_job.raw_work_arrangement or payload.get("work_arrangement")
            canonical_wa = normalize_work_arrangement(
                raw_val=None if str(raw_wa or "").strip().lower() == "unknown" else raw_wa,
                title=cleaned_title,
                text=raw_text,
                default=None,
            )
            canonical_jt = normalize_job_type(
                job_type_raw=cls.get("job_type") or raw_job.raw_job_type or payload.get("job_type"),
                title=cleaned_title,
                text=raw_text,
            )
            canonical_exp = canonicalize_experience_level(
                level_raw=cls.get("experience_level") or raw_job.raw_experience_level or job_level,
                title=cleaned_title,
                fallback="internship" if canonical_jt == "internship" else "entry",
            )

            job_data: Dict[str, Any] = {
                "title": cleaned_title,
                "raw_title": raw_title or cleaned_title,
                "company": canonical_company,
                "company_id": company_id,
                "company_url": raw_job.raw_company_url or payload.get("company_url"),
                "company_logo_url": raw_job.raw_company_logo_url or payload.get("company_logo_url"),
                "source_id": raw_job.source_id,
                "source": source_display,
                "source_post_id": raw_job.external_id,
                "source_url": raw_job.source_url or f"raw://{raw_job.source_platform}/{raw_job.id}",
                "application_url": raw_job.raw_application_url or payload.get("application_url") or raw_job.source_url,
                "location": loc_display,
                "normalized_location": loc_normalized,
                "description": raw_text,
                "salary_min": s_min,
                "salary_max": s_max,
                "salary_currency": s_curr or "USD",
                "salary_period": s_period or "monthly",
                "is_negotiable": bool(is_neg),
                "job_type": canonical_jt,
                "work_arrangement": canonical_wa,
                "experience_level": canonical_exp,
                "job_category": job_category,
                "job_subcategory": job_subcategory,
                "job_level": job_level,
                "classification_confidence": cls.get("classification_confidence"),
                "classification_source": cls.get("classification_source") or "rule",
                "apply_email": raw_job.raw_email or contacts["apply_email"],
                "apply_phone": raw_job.raw_phone or contacts["apply_phone"],
                "apply_telegram": raw_job.raw_telegram or contacts["apply_telegram"],
                "posted_at": posted_at,
                "deadline": deadline,
                "skills": skills,
            }

            target_job, is_new, duplicate_of_id = save_job_with_dedup(db, job_data)
            is_dup = (not is_new) or (duplicate_of_id is not None)
            mark_raw_job_processed(
                db,
                raw_job,
                job_id=target_job.id,
                is_duplicate=is_dup,
            )
            return "duplicate" if is_dup else "processed"

    except Exception as exc:
        logger.exception("Stage 2 processing failed for raw_scraped_jobs.id=%s", raw_job.id)
        mark_raw_job_failed(db, raw_job, error=str(exc))
        return "failed"


def process_pending_raw_jobs(
    db: Session,
    *,
    limit: int = 50,
    source_platform: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Process up to `limit` pending rows from `raw_scraped_jobs` through Stage 2.
    Commits cleanly and returns summary metrics.
    """
    q = db.query(RawScrapedJob).filter(RawScrapedJob.processing_status == "pending")
    if source_platform:
        q = q.filter(
            RawScrapedJob.source_platform == normalize_source_platform(source_platform)
        )
    pending_rows = q.order_by(RawScrapedJob.id.asc()).limit(limit).all()

    counts = {
        "processed": 0,
        "duplicates": 0,
        "rejected": 0,
        "failed": 0,
    }
    for row in pending_rows:
        outcome = process_single_raw_job(db, row)
        if outcome == "processed":
            counts["processed"] += 1
        elif outcome == "duplicate":
            counts["duplicates"] += 1
        elif outcome == "rejected":
            counts["rejected"] += 1
        else:
            counts["failed"] += 1

    db.commit()
    return {
        "status": "completed",
        "scanned": len(pending_rows),
        "processed": counts["processed"],
        "duplicates": counts["duplicates"],
        "rejected": counts["rejected"],
        "failed": counts["failed"],
    }
