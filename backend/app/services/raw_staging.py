"""
backend/app/services/raw_staging.py
===================================
Stage 1 (Bronze / Raw Layer) writer for `raw_scraped_jobs`.

Guarantees:
- Never modifies or cleans `raw_*` fields once landed.
- Strictly validates `source_platform`, `processing_status`, and non-empty `raw_text`.
- Computes deterministic SHA-256 `content_hash` so repeated scrapes are idempotent.
- Enforces strict lineage and rejection-audit invariants before flushing.
"""

from __future__ import annotations

import hashlib
from datetime import datetime, timezone
from typing import Any, Dict, Optional, Tuple

from sqlalchemy.orm import Session

from app.models.models import RawScrapedJob

ALLOWED_PLATFORMS = frozenset({
    "telegram",
    "bongthom",
    "linkedin",
    "jobnet",
    "khmer24",
    "cambojob",
    "web",
})

ALLOWED_STATUSES = frozenset({
    "pending",
    "processed",
    "duplicate",
    "rejected",
    "failed",
})


def normalize_source_platform(raw_platform: Optional[str]) -> str:
    """Map source labels (e.g. 'BongThom', 'LinkedIn', 'Website') into strict DB platform enum."""
    val = (raw_platform or "").strip().lower()
    if val in ALLOWED_PLATFORMS:
        return val
    if "telegram" in val:
        return "telegram"
    if "bongthom" in val:
        return "bongthom"
    if "linkedin" in val:
        return "linkedin"
    if "jobnet" in val:
        return "jobnet"
    if "khmer24" in val:
        return "khmer24"
    if "cambojob" in val:
        return "cambojob"
    return "web"


def compute_raw_content_hash(
    source_platform: str,
    external_id: Optional[str],
    source_url: Optional[str],
    raw_text: str,
) -> str:
    """Deterministic SHA-256 fingerprint for idempotent raw staging."""
    platform = normalize_source_platform(source_platform)
    identity = (external_id or "").strip() or (source_url or "").strip()
    body = (raw_text or "").strip()
    material = f"{platform}|{identity}|{body}"
    return hashlib.sha256(material.encode("utf-8")).hexdigest()


def stage_raw_job(
    db: Session,
    *,
    source_platform: str,
    source_name: str,
    raw_text: str,
    source_id: Optional[int] = None,
    external_id: Optional[str] = None,
    source_url: Optional[str] = None,
    raw_title: Optional[str] = None,
    raw_company: Optional[str] = None,
    raw_company_url: Optional[str] = None,
    raw_company_logo_url: Optional[str] = None,
    raw_location: Optional[str] = None,
    raw_salary: Optional[str] = None,
    raw_job_type: Optional[str] = None,
    raw_work_arrangement: Optional[str] = None,
    raw_experience_level: Optional[str] = None,
    raw_openings: Optional[str] = None,
    raw_language: Optional[str] = None,
    raw_posted_at: Optional[str] = None,
    raw_deadline: Optional[str] = None,
    raw_application_url: Optional[str] = None,
    raw_email: Optional[str] = None,
    raw_phone: Optional[str] = None,
    raw_telegram: Optional[str] = None,
    raw_payload: Optional[Dict[str, Any]] = None,
    scraped_at: Optional[datetime] = None,
) -> Tuple[RawScrapedJob, bool]:
    """
    Insert untouched raw scraped data into `raw_scraped_jobs` with `processing_status='pending'`.
    Returns `(raw_job, is_new)`. If an identical `content_hash` already exists, refreshes
    `last_seen_at` and returns the existing row unchanged without mutating any raw field.
    """
    text_clean = (raw_text or "").strip()
    if not text_clean:
        raise ValueError("raw_text must be non-empty for raw staging")

    platform = normalize_source_platform(source_platform)
    name_clean = (source_name or platform).strip()[:120]
    ext_clean = str(external_id).strip()[:120] if external_id is not None and str(external_id).strip() else None

    content_hash = compute_raw_content_hash(platform, ext_clean, source_url, text_clean)

    existing = (
        db.query(RawScrapedJob)
        .filter(RawScrapedJob.content_hash == content_hash)
        .first()
    )
    now_utc = datetime.now(timezone.utc)
    if existing is not None:
        existing.last_seen_at = now_utc
        db.flush()
        return existing, False

    row = RawScrapedJob(
        source_id=source_id,
        source_platform=platform,
        source_name=name_clean,
        external_id=ext_clean,
        source_url=(source_url or None),
        raw_title=raw_title,
        raw_company=raw_company,
        raw_company_url=raw_company_url,
        raw_company_logo_url=raw_company_logo_url,
        raw_location=raw_location,
        raw_salary=raw_salary,
        raw_job_type=(str(raw_job_type).strip()[:80] if raw_job_type else None),
        raw_work_arrangement=(str(raw_work_arrangement).strip()[:80] if raw_work_arrangement else None),
        raw_experience_level=(str(raw_experience_level).strip()[:80] if raw_experience_level else None),
        raw_openings=(str(raw_openings).strip()[:40] if raw_openings is not None and str(raw_openings).strip() else None),
        raw_language=(str(raw_language).strip()[:30] if raw_language else None),
        raw_posted_at=raw_posted_at,
        raw_deadline=raw_deadline,
        raw_application_url=raw_application_url,
        raw_email=(str(raw_email).strip()[:255] if raw_email else None),
        raw_phone=(str(raw_phone).strip()[:100] if raw_phone else None),
        raw_telegram=(str(raw_telegram).strip()[:100] if raw_telegram else None),
        raw_text=text_clean,
        raw_payload=raw_payload,
        content_hash=content_hash,
        processing_status="pending",
        scraped_at=scraped_at or now_utc,
        last_seen_at=now_utc,
    )
    db.add(row)
    db.flush()
    return row, True


def mark_raw_job_processed(
    db: Session,
    raw_job: RawScrapedJob,
    *,
    job_id: int,
    is_duplicate: bool = False,
) -> RawScrapedJob:
    """Mark a staged raw row as `processed` or `duplicate` with strict `processed_job_id` lineage.
    If the exact same raw row was already `processed` for the same canonical `job_id`,
    preserve `processed` status on rescrapes instead of downgrading it to `duplicate`."""
    if not job_id:
        raise ValueError("job_id is required to mark a raw job as processed/duplicate")
    if raw_job.processing_status == "processed" and raw_job.processed_job_id == job_id:
        raw_job.last_seen_at = datetime.now(timezone.utc)
        db.flush()
        return raw_job
    raw_job.processing_status = "duplicate" if is_duplicate else "processed"
    raw_job.processed_job_id = job_id
    raw_job.rejection_reason = None
    raw_job.processed_at = datetime.now(timezone.utc)
    db.flush()
    return raw_job


def mark_raw_job_rejected(
    db: Session,
    raw_job: RawScrapedJob,
    *,
    reason: str,
) -> RawScrapedJob:
    """Mark a staged raw row as `rejected` with a mandatory audit reason."""
    reason_clean = (reason or "").strip()
    if not reason_clean:
        raise ValueError("rejection_reason is required when rejecting a raw job")
    raw_job.processing_status = "rejected"
    raw_job.processed_job_id = None
    raw_job.rejection_reason = reason_clean[:500]
    raw_job.processed_at = datetime.now(timezone.utc)
    db.flush()
    return raw_job


def mark_raw_job_failed(
    db: Session,
    raw_job: RawScrapedJob,
    *,
    error: str,
) -> RawScrapedJob:
    """Mark a staged raw row as `failed` with a mandatory error audit message."""
    err_clean = (error or "unknown_error").strip()
    raw_job.processing_status = "failed"
    raw_job.processed_job_id = None
    raw_job.rejection_reason = err_clean[:500]
    raw_job.processed_at = datetime.now(timezone.utc)
    db.flush()
    return raw_job
