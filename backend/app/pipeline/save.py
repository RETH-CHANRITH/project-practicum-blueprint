"""
backend/app/pipeline/save.py
============================
Stage 4b (Save) — shared by all sources, ONE atomic transaction.

Guarantees:
  - One row per real vacancy in `job_listings` (zero duplicate rows).
  - Cross-source duplicates update `raw_scraped_jobs` with
    `processing_status='duplicate'`, `processed_job_id=match.id`, `match_reason`,
    and fill missing gaps (or edited longer descriptions / earlier `posted_at`)
    on the canonical `job_listings` row.
  - Unknown `posted_at` stays `None` (never faked with `date.today()`).
  - Writes `companies` (if new), `job_listings`, `job_skills`, and
    `raw_scraped_jobs` inside one transaction so a crash never leaves half a job.
  - NEVER names a source.
"""

from __future__ import annotations

from datetime import datetime, timezone
import hashlib
import re
from typing import Any, Dict, Iterable, Optional, Tuple
from sqlalchemy.orm import Session

from app.models.models import Company, JobListing, JobSkill, RawScrapedJob
from app.services.dedup_manager import merge_into_main_job, normalize_company_name


def _fit(val: Any, max_len: int) -> Optional[str]:
    """Safely truncate optional text to a bounded PostgreSQL VARCHAR(N) column width."""
    if val is None:
        return None
    s = str(val).strip()
    if not s:
        return None
    return s[:max_len]


def _fit_required(val: Any, max_len: int, default: str = "") -> str:
    s = str(val or "").strip() or default
    return s[:max_len]


def _fit_post_id(val: Any, max_len: int = 100) -> Optional[str]:
    """Fit `source_post_id` into VARCHAR(100) without losing uniqueness on long URLs/IDs."""
    if val is None:
        return None
    s = str(val).strip()
    if not s:
        return None
    if len(s) <= max_len:
        return s
    digest = hashlib.sha256(s.encode("utf-8")).hexdigest()[:48]
    return f"sha256:{digest}"[:max_len]


def _ensure_company_in_tx(db: Session, values: Dict[str, Any]) -> Optional[int]:
    if values.get("company_id") is not None:
        return int(values["company_id"])
    if not values.get("company_needs_create"):
        return None
    company_name = str(values.get("company") or "").strip()
    norm_key = normalize_company_name(company_name)
    if not norm_key:
        return None
    existing = db.query(Company).filter(Company.normalized_name == norm_key).first()
    if existing is not None:
        return existing.id

    base_slug = re.sub(r"[^a-z0-9]+", "-", norm_key.lower()).strip("-") or "company"
    slug = base_slug
    idx = 2
    while db.query(Company).filter(Company.slug == slug).first() is not None:
        slug = f"{base_slug}-{idx}"
        idx += 1

    comp = Company(
        name=company_name[:255],
        normalized_name=norm_key[:255],
        slug=slug[:220],
        website_url=values.get("company_url"),
        logo_url=values.get("company_logo_url"),
    )
    db.add(comp)
    db.flush()
    return comp.id


def _link_skills_in_tx(db: Session, job_id: int, skill_ids: Iterable[int]) -> None:
    ids = list(skill_ids or [])
    if not ids:
        return
    existing_ids = {
        row[0]
        for row in db.query(JobSkill.skill_id).filter(JobSkill.job_id == job_id).all()
    }
    for sid in ids:
        if sid not in existing_ids:
            db.add(JobSkill(job_id=job_id, skill_id=sid))
            existing_ids.add(sid)


def _sync_raw_row(
    raw_row: RawScrapedJob,
    values: Dict[str, Any],
    status: str,
    job_id: int,
    match_reason: str,
    now: datetime,
) -> None:
    raw_row.raw_title = values.get("raw_title") or values.get("title")
    raw_row.raw_company = values.get("company")
    raw_row.raw_location = values.get("normalized_location") or values.get("location") or None
    raw_row.raw_job_type = _fit(values.get("job_type"), 80)
    raw_row.raw_work_arrangement = _fit(values.get("work_arrangement"), 80)
    raw_row.raw_experience_level = _fit(values.get("experience_level"), 80)
    raw_row.raw_application_url = values.get("application_url")
    raw_row.raw_email = _fit(values.get("apply_email"), 255)
    raw_row.raw_phone = _fit(values.get("apply_phone"), 100)
    raw_row.raw_telegram = _fit(values.get("apply_telegram"), 100)
    raw_row.processing_status = status
    raw_row.processed_job_id = job_id
    raw_row.match_reason = match_reason[:100]
    raw_row.rejection_reason = None
    raw_row.processed_at = now
    raw_row.last_seen_at = now


def save_in_transaction(
    db: Session,
    raw_row: RawScrapedJob,
    values: Dict[str, Any],
    existing_job: Optional[JobListing],
    match_reason: Optional[str],
) -> Tuple[JobListing, str, str]:
    """
    Atomically persist either a gap-fill merge into `existing_job` (`duplicate`)
    or a new canonical `JobListing` (`processed`), plus `Company`, `JobSkill`,
    and `RawScrapedJob` lineage in ONE transaction.
    """
    now = datetime.now(timezone.utc)
    source_label = str(values.get("source") or raw_row.source_name or raw_row.source_platform)

    with db.begin_nested():
        company_id = _ensure_company_in_tx(db, values)

        if existing_job is not None:
            is_same_source_edit_or_rerun = (
                raw_row.processed_job_id == existing_job.id
                or match_reason in ("exact_source_url", "exact_source_post_id")
            )
            if is_same_source_edit_or_rerun:
                # Edited post (new immutable raw row for same URL/post ID) or improved-rules re-run:
                # refresh canonical fields directly so edits (e.g. new salary/title/description) apply.
                existing_job.title = _fit_required(values["title"], 200, existing_job.title)
                existing_job.raw_title = _fit(values.get("raw_title"), 255)
                existing_job.company = _fit_required(values["company"], 255, existing_job.company)
                existing_job.location = _fit_required(values.get("location"), 255, "")
                existing_job.normalized_location = _fit(values.get("normalized_location"), 255)
                existing_job.experience_level = _fit_required(values.get("experience_level"), 50, existing_job.experience_level)
                existing_job.job_type = _fit_required(values.get("job_type"), 50, existing_job.job_type)
                existing_job.work_arrangement = _fit(values.get("work_arrangement") or existing_job.work_arrangement, 50)
                existing_job.salary_min = values.get("salary_min")
                existing_job.salary_max = values.get("salary_max")
                existing_job.salary_currency = _fit_required(values.get("salary_currency"), 10, existing_job.salary_currency)
                existing_job.salary_period = _fit(values.get("salary_period") or existing_job.salary_period, 20)
                existing_job.is_negotiable = bool(values.get("is_negotiable", False))
                existing_job.openings = int(values.get("openings") or 1)
                existing_job.description = values.get("description") or existing_job.description
                existing_job.application_url = values.get("application_url") or existing_job.application_url
                existing_job.apply_email = _fit(values.get("apply_email"), 255)
                existing_job.apply_phone = _fit(values.get("apply_phone"), 100)
                existing_job.apply_telegram = _fit(values.get("apply_telegram"), 100)
                existing_job.company_url = values.get("company_url") or existing_job.company_url
                existing_job.company_logo_url = values.get("company_logo_url") or existing_job.company_logo_url
                existing_job.deadline = values.get("deadline")
                existing_job.dedup_hash = _fit(values.get("dedup_hash") or existing_job.dedup_hash, 64)
                existing_job.job_category = _fit_required(values.get("job_category"), 100, existing_job.job_category)
                existing_job.job_subcategory = _fit_required(values.get("job_subcategory"), 100, existing_job.job_subcategory)
                existing_job.job_level = _fit_required(values.get("job_level"), 50, existing_job.job_level)
                existing_job.classification_confidence = values.get("classification_confidence")
                existing_job.classification_source = _fit_required(values.get("classification_source"), 20, existing_job.classification_source)
            else:
                # Cross-source duplicate: fill missing gaps only on the canonical vacancy.
                merge_into_main_job(
                    db=db,
                    main_job=existing_job,
                    incoming={
                        "description": values.get("description"),
                        "salary_min": values.get("salary_min"),
                        "salary_max": values.get("salary_max"),
                        "salary_currency": _fit(values.get("salary_currency"), 10),
                        "salary_period": _fit(values.get("salary_period"), 20),
                        "is_negotiable": values.get("is_negotiable"),
                        "deadline": values.get("deadline"),
                        "apply_email": _fit(values.get("apply_email"), 255),
                        "apply_phone": _fit(values.get("apply_phone"), 100),
                        "apply_telegram": _fit(values.get("apply_telegram"), 100),
                        "application_url": values.get("application_url"),
                        "company_url": values.get("company_url"),
                        "company_logo_url": values.get("company_logo_url"),
                        "work_arrangement": _fit(values.get("work_arrangement"), 50),
                        "job_category": _fit(values.get("job_category"), 100),
                        "job_subcategory": _fit(values.get("job_subcategory"), 100),
                        "job_level": _fit(values.get("job_level"), 50),
                        "classification_confidence": values.get("classification_confidence"),
                        "classification_source": _fit(values.get("classification_source"), 20),
                    },
                )
            incoming_posted = values.get("posted_at")
            if incoming_posted is not None and (
                existing_job.posted_at is None or incoming_posted < existing_job.posted_at
            ):
                existing_job.posted_at = incoming_posted
            if company_id and not existing_job.company_id:
                existing_job.company_id = company_id
            existing_job.last_seen_at = now
            existing_job.scraped_at = now
            existing_job.is_active = True

            _link_skills_in_tx(db, existing_job.id, values.get("skill_ids") or [])
            if is_same_source_edit_or_rerun:
                outcome = "processed"
                final_reason = "updated_canonical_vacancy"
            else:
                outcome = "duplicate"
                final_reason = match_reason or "duplicate_vacancy"
            _sync_raw_row(
                raw_row=raw_row,
                values=values,
                status=outcome,
                job_id=existing_job.id,
                match_reason=final_reason,
                now=now,
            )
            canonical_job = existing_job
        else:
            fallback_url = f"raw://{raw_row.source_platform}/{raw_row.external_id}"
            new_job = JobListing(
                source_id=values.get("source_id"),
                company_id=company_id,
                title=_fit_required(values["title"], 200, "Untitled Vacancy"),
                raw_title=_fit(values.get("raw_title"), 255),
                company=_fit_required(values["company"], 255, "Unknown Company"),
                company_url=values.get("company_url"),
                company_logo_url=values.get("company_logo_url"),
                location=_fit_required(values.get("location"), 255, ""),
                normalized_location=_fit(values.get("normalized_location"), 255),
                experience_level=_fit_required(values.get("experience_level"), 50, "entry"),
                job_type=_fit_required(values.get("job_type"), 50, "full_time"),
                work_arrangement=_fit(values.get("work_arrangement") or "on-site", 50),
                salary_min=values.get("salary_min"),
                salary_max=values.get("salary_max"),
                salary_currency=_fit_required(values.get("salary_currency"), 10, "USD"),
                salary_period=_fit(values.get("salary_period") or "monthly", 20),
                is_negotiable=bool(values.get("is_negotiable", False)),
                openings=int(values.get("openings") or 1),
                description=values.get("description") or "",
                source=_fit_required(source_label, 50, "unknown"),
                source_url=values.get("source_url") or raw_row.source_url or fallback_url,
                source_post_id=_fit_post_id(values.get("source_post_id"), 100),
                application_url=values.get("application_url"),
                apply_email=_fit(values.get("apply_email"), 255),
                apply_phone=_fit(values.get("apply_phone"), 100),
                apply_telegram=_fit(values.get("apply_telegram"), 100),
                dedup_hash=_fit(values.get("dedup_hash"), 64),
                job_category=_fit_required(values.get("job_category"), 100, "Unknown"),
                job_subcategory=_fit_required(values.get("job_subcategory"), 100, "Unknown"),
                job_level=_fit_required(values.get("job_level"), 50, "Unknown"),
                classification_confidence=values.get("classification_confidence"),
                classification_source=_fit_required(values.get("classification_source"), 20, "rule"),
                posted_at=values.get("posted_at"),  # Unknown stays None!
                deadline=values.get("deadline"),
                is_active=True,
                last_seen_at=now,
                scraped_at=now,
            )
            db.add(new_job)
            db.flush()
            _link_skills_in_tx(db, new_job.id, values.get("skill_ids") or [])
            final_reason = "new_vacancy"
            _sync_raw_row(
                raw_row=raw_row,
                values=values,
                status="processed",
                job_id=new_job.id,
                match_reason=final_reason,
                now=now,
            )
            canonical_job = new_job
            outcome = "processed"

    db.commit()
    return canonical_job, outcome, final_reason
