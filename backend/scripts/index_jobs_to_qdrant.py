"""
backend/scripts/index_jobs_to_qdrant.py
=======================================
Optional Qdrant vector sync script for JobMatch Cambodia.

Note: `RAG_VECTOR_STORE="postgres"` is the default and works out of the box
without Qdrant. Run this script only if you enable `RAG_VECTOR_STORE="qdrant"`
and set `QDRANT_URL`. When `QDRANT_URL` is empty, this script cleanly no-ops
and exits 0.

Usage:
    cd backend && PYTHONPATH=. ./venv/bin/python scripts/index_jobs_to_qdrant.py --dry-run
    cd backend && PYTHONPATH=. ./venv/bin/python scripts/index_jobs_to_qdrant.py
"""

from __future__ import annotations

import argparse
from typing import Optional

from app.core.config import settings
from app.core.database import SessionLocal
from app.models.models import JobListing
from app.services.rag_vector_store import upsert_job_to_qdrant


def sync_jobs_to_qdrant(dry_run: bool = False, limit: int = 0) -> int:
    """Index active `JobListing` rows into Qdrant, or no-op when `QDRANT_URL` is unset."""
    qdrant_url = (settings.QDRANT_URL or "").strip()
    if not qdrant_url:
        print("QDRANT_URL is not configured; RAG_VECTOR_STORE=postgres is default. Nothing to index.")
        return 0

    db = SessionLocal()
    try:
        q = (
            db.query(JobListing)
            .filter(JobListing.is_active == True)
            .order_by(JobListing.id.desc())
        )
        if limit and limit > 0:
            q = q.limit(int(limit))
        jobs = q.all()
    finally:
        db.close()

    if dry_run:
        print(
            f"[dry-run] Would index {len(jobs)} active jobs into Qdrant "
            f"collection={settings.QDRANT_COLLECTION!r} at {qdrant_url}."
        )
        return 0

    indexed = 0
    failed = 0
    for job in jobs:
        if upsert_job_to_qdrant(job):
            indexed += 1
        else:
            failed += 1

    print(f"Qdrant sync complete: total={len(jobs)} indexed={indexed} failed={failed}")
    return 0


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Index active PostgreSQL job_listings into Qdrant "
            "(optional; RAG_VECTOR_STORE=postgres is default)."
        )
    )
    parser.add_argument("--dry-run", action="store_true", help="Count active jobs without calling Qdrant")
    parser.add_argument("--limit", type=int, default=0, help="Max active jobs to index (0 = all)")
    return parser


def main(argv: Optional[list[str]] = None) -> int:
    args = build_arg_parser().parse_args(argv)
    return sync_jobs_to_qdrant(dry_run=bool(args.dry_run), limit=int(args.limit))


if __name__ == "__main__":
    raise SystemExit(main())
