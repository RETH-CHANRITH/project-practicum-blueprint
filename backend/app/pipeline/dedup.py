"""
backend/app/pipeline/dedup.py
=============================
Stage 4a (Dedup) — shared by all sources, READ-ONLY lookup.

Finds whether an incoming normalized+linked `job_listings` values dict matches
an existing canonical vacancy in `job_listings`, returning `(match, match_reason)`.
Writes NOTHING to the database and NEVER names a source.
"""

from __future__ import annotations

from typing import Any, Dict, Optional, Tuple
from sqlalchemy.orm import Session

from app.models.models import JobListing
from app.services.dedup_manager import find_matching_main_job


def find_match(
    db: Session,
    values: Dict[str, Any],
) -> Tuple[Optional[JobListing], Optional[str]]:
    """Locate an existing canonical `JobListing` for this vacancy if one exists."""
    source_url = values.get("source_url")
    if source_url:
        by_url = db.query(JobListing).filter(JobListing.source_url == source_url).first()
        if by_url is not None:
            return by_url, "exact_source_url"

    source_label = values.get("source")
    source_post_id = values.get("source_post_id")
    if source_label and source_post_id:
        by_post_id = (
            db.query(JobListing)
            .filter(
                JobListing.source == str(source_label),
                JobListing.source_post_id == str(source_post_id),
            )
            .first()
        )
        if by_post_id is not None:
            return by_post_id, "exact_source_post_id"

    dedup_hash = values.get("dedup_hash")
    if dedup_hash:
        by_hash = db.query(JobListing).filter(JobListing.dedup_hash == dedup_hash).first()
        if by_hash is not None:
            return by_hash, "exact_dedup_hash"

    dup_job = find_matching_main_job(
        db=db,
        title=str(values.get("title") or ""),
        company=str(values.get("company") or ""),
        location=str(values.get("normalized_location") or values.get("location") or ""),
        dedup_hash=str(dedup_hash or ""),
        apply_email=values.get("apply_email"),
        apply_phone=values.get("apply_phone"),
        apply_telegram=values.get("apply_telegram"),
        posted_at=values.get("posted_at"),
        description=str(values.get("description") or ""),
        application_url=values.get("application_url"),
    )
    if dup_job is not None:
        return dup_job, "cross_source_contact_or_fuzzy_match"

    return None, None
