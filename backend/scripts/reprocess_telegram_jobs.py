"""
backend/scripts/reprocess_telegram_jobs.py
==========================================
Reprocesses pending or failed rows in the unified `raw_scraped_jobs` table
through Stage 2 (`raw_processor.py`) into clean `job_listings`.
"""

from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.core.database import SessionLocal
from app.models.models import RawScrapedJob
from app.services.raw_processor import process_pending_raw_jobs


def main() -> None:
    db = SessionLocal()
    try:
        # Reset any failed rows back to pending for a clean retry
        reset_count = (
            db.query(RawScrapedJob)
            .filter(RawScrapedJob.processing_status == "failed")
            .update(
                {"processing_status": "pending", "rejection_reason": None},
                synchronize_session=False,
            )
        )
        db.commit()
        res = process_pending_raw_jobs(db, limit=500)
        print(f"Reset failed rows: {reset_count} | Stage 2 result: {res}")
    finally:
        db.close()


if __name__ == "__main__":
    main()
