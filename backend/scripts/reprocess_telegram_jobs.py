"""
backend/scripts/reprocess_telegram_jobs.py
==========================================
Reprocesses pending or failed rows in `raw_scraped_jobs` through the shared
pipeline (parse -> normalize/link -> dedup/save) without scraping again.
Equivalent to: `python -m app.worker --process-only` after resetting failed rows.
"""

from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.core.database import SessionLocal
from app.models.models import RawScrapedJob
from app.pipeline.run import process_pending
from app.worker import SOURCES


def main() -> None:
    db = SessionLocal()
    try:
        reset_count = (
            db.query(RawScrapedJob)
            .filter(RawScrapedJob.processing_status == "failed")
            .update({"processing_status": "pending", "rejection_reason": None}, synchronize_session=False)
        )
        db.commit()
        res = process_pending(db, sources=SOURCES, limit=500)
        print(f"Reset failed rows: {reset_count} | Pipeline result: {res}")
    finally:
        db.close()


if __name__ == "__main__":
    main()
