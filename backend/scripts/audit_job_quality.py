"""
backend/scripts/audit_job_quality.py
====================================
Read-only dry-run audit of existing `job_listings` rows against the Stage 3c
Quality & Completeness Gate (`app.pipeline.validate.validate_job_values`).

Performs ZERO database writes or deletions.

Usage:
    cd backend && PYTHONPATH=. ./venv/bin/python scripts/audit_job_quality.py
"""

from __future__ import annotations

import argparse
from collections import Counter
from typing import Any, Dict, List, Tuple

from sqlalchemy.orm import selectinload

from app.core.database import SessionLocal
from app.models.models import JobListing, JobSkill
from app.pipeline.parsed_post import NotAJob
from app.pipeline.validate import validate_job_values


def _job_to_values(job: JobListing) -> Dict[str, Any]:
    skill_ids = [js.skill_id for js in (job.skills or []) if getattr(js, "skill_id", None)]
    return {
        "title": job.title or "",
        "description": job.description or "",
        "company": job.company or "",
        "location": job.location or "",
        "normalized_location": job.normalized_location or "",
        "job_type": job.job_type or "",
        "job_category": job.job_category or "",
        "experience_level": job.experience_level or "",
        "salary_min": job.salary_min,
        "salary_max": job.salary_max,
        "application_url": job.application_url,
        "source_url": job.source_url,
        "apply_email": job.apply_email,
        "apply_phone": job.apply_phone,
        "apply_telegram": job.apply_telegram,
        "skill_ids": skill_ids,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Read-only dry-run quality audit on job_listings.")
    parser.add_argument("--limit", type=int, default=0, help="Optional max rows to inspect (0 = all active)")
    args = parser.parse_args()

    db = SessionLocal()
    try:
        q = (
            db.query(JobListing)
            .options(selectinload(JobListing.skills).selectinload(JobSkill.skill))
            .filter(JobListing.is_active == True)
            .order_by(JobListing.id.desc())
        )
        if args.limit > 0:
            q = q.limit(args.limit)
        jobs = q.all()
    finally:
        db.close()

    passed = 0
    rejected_reasons: Counter[str] = Counter()
    rejected_samples: List[Tuple[int, str, str]] = []

    for job in jobs:
        try:
            validate_job_values(_job_to_values(job))
            passed += 1
        except NotAJob as exc:
            rejected_reasons[exc.reason] += 1
            if len(rejected_samples) < 10:
                rejected_samples.append((job.id, (job.title or "")[:60], exc.reason))

    total = len(jobs)
    rejected = total - passed
    print(f"Dry-run quality audit (active jobs): total={total} passed={passed} rejected={rejected}")
    if rejected_reasons:
        print("Rejection reasons:")
        for reason, count in rejected_reasons.most_common():
            print(f"  - {reason}: {count}")
    if rejected_samples:
        print("Sample rejected jobs (up to 10):")
        for jid, title, reason in rejected_samples:
            print(f"  - id={jid} | {title!r} -> {reason}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
