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
import re
from typing import Any, Dict, Iterable, Optional, Tuple
from sqlalchemy.orm import Session

from app.models.models import Company, JobListing, JobSkill, RawScrapedJob
from app.services.dedup_manager import merge_into_main_job, normalize_company_name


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
        name=company_name,
        normalized_name=norm_key,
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
    raw_row.raw_job_type = values.get("job_type")
    raw_row.raw_work_arrangement = values.get("work_arrangement")
    raw_row.raw_experience_level = values.get("experience_level")
    raw_row.raw_application_url = values.get("application_url")
    raw_row.raw_email = values.get("apply_email")
    raw_row.raw_phone = values.get("apply_phone")
    raw_row.raw_telegram = values.get("apply_telegram")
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
                existing_job.title = values["title"]
                existing_job.raw_title = values.get("raw_title")
                existing_job.company = values["company"]
                existing_job.location = values.get("location") or ""
                existing_job.normalized_location = values.get("normalized_location")
                existing_job.experience_level = values.get("experience_level") or existing_job.experience_level
                existing_job.job_type = values.get("job_type") or existing_job.job_type
                existing_job.work_arrangement = values.get("work_arrangement") or existing_job.work_arrangement
                existing_job.salary_min = values.get("salary_min")
                existing_job.salary_max = values.get("salary_max")
                existing_job.salary_currency = values.get("salary_currency") or existing_job.salary_currency
                existing_job.salary_period = values.get("salary_period") or existing_job.salary_period
                existing_job.is_negotiable = bool(values.get("is_negotiable", False))
                existing_job.openings = int(values.get("openings") or 1)
                existing_job.description = values.get("description") or existing_job.description
                existing_job.application_url = values.get("application_url") or existing_job.application_url
                existing_job.apply_email = values.get("apply_email")
                existing_job.apply_phone = values.get("apply_phone")
                existing_job.apply_telegram = values.get("apply_telegram")
                existing_job.company_url = values.get("company_url") or existing_job.company_url
                existing_job.company_logo_url = values.get("company_logo_url") or existing_job.company_logo_url
                existing_job.deadline = values.get("deadline")
                existing_job.dedup_hash = values.get("dedup_hash") or existing_job.dedup_hash
                existing_job.job_category = values.get("job_category") or existing_job.job_category
                existing_job.job_subcategory = values.get("job_subcategory") or existing_job.job_subcategory
                existing_job.job_level = values.get("job_level") or existing_job.job_level
                existing_job.classification_confidence = values.get("classification_confidence")
                existing_job.classification_source = values.get("classification_source") or existing_job.classification_source
            else:
                # Cross-source duplicate: fill missing gaps only on the canonical vacancy.
                merge_into_main_job(
                    db=db,
                    main_job=existing_job,
                    incoming={
                        "description": values.get("description"),
                        "salary_min": values.get("salary_min"),
                        "salary_max": values.get("salary_max"),
                        "salary_currency": values.get("salary_currency"),
                        "salary_period": values.get("salary_period"),
                        "is_negotiable": values.get("is_negotiable"),
                        "deadline": values.get("deadline"),
                        "apply_email": values.get("apply_email"),
                        "apply_phone": values.get("apply_phone"),
                        "apply_telegram": values.get("apply_telegram"),
                        "application_url": values.get("application_url"),
                        "company_url": values.get("company_url"),
                        "company_logo_url": values.get("company_logo_url"),
                        "work_arrangement": values.get("work_arrangement"),
                        "job_category": values.get("job_category"),
                        "job_subcategory": values.get("job_subcategory"),
                        "job_level": values.get("job_level"),
                        "classification_confidence": values.get("classification_confidence"),
                        "classification_source": values.get("classification_source"),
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
                title=values["title"],
                raw_title=values.get("raw_title"),
                company=values["company"],
                company_url=values.get("company_url"),
                company_logo_url=values.get("company_logo_url"),
                location=values.get("location") or "",
                normalized_location=values.get("normalized_location"),
                experience_level=values.get("experience_level") or "entry",
                job_type=values.get("job_type") or "full_time",
                work_arrangement=values.get("work_arrangement") or "on-site",
                salary_min=values.get("salary_min"),
                salary_max=values.get("salary_max"),
                salary_currency=values.get("salary_currency") or "USD",
                salary_period=values.get("salary_period") or "monthly",
                is_negotiable=bool(values.get("is_negotiable", False)),
                openings=int(values.get("openings") or 1),
                description=values.get("description") or "",
                source=source_label,
                source_url=values.get("source_url") or raw_row.source_url or fallback_url,
                source_post_id=values.get("source_post_id"),
                application_url=values.get("application_url"),
                apply_email=values.get("apply_email"),
                apply_phone=values.get("apply_phone"),
                apply_telegram=values.get("apply_telegram"),
                dedup_hash=values.get("dedup_hash"),
                job_category=values.get("job_category") or "Unknown",
                job_subcategory=values.get("job_subcategory") or "Unknown",
                job_level=values.get("job_level") or "Unknown",
                classification_confidence=values.get("classification_confidence"),
                classification_source=values.get("classification_source") or "rule",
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
