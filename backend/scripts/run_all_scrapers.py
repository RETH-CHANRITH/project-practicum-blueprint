"""
backend/scripts/run_all_scrapers.py
===================================
Unified multi-source live scraper runner for JobMatch Cambodia.

Reads every active record from PostgreSQL `sources` (Telegram channels,
Web portals like BongThom / any public website, and LinkedIn Cambodia),
runs them through `job_cleaner` + `job_classifier` + `dedup_manager`,
then enriches companies and backfills genuine company logos.

Usage:
    cd backend && GEMINI_ENABLED=false tests/venv/bin/python scripts/run_all_scrapers.py
"""

from __future__ import annotations

import os
import sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.core.database import SessionLocal
from app.models.models import JobListing
from app.services.scraper import scrape_all_active_sources
from scripts.backfill_company_logos import main as backfill_logos


def main() -> None:
    db = SessionLocal()
    try:
        print("=== MULTI-SOURCE LIVE SCRAPE (ALL ACTIVE SOURCES) ===")
        summary = scrape_all_active_sources(db)
        print(f"  Summary: {summary.get('message')}", flush=True)
        for row in summary.get("results", []):
            print(
                f"  - [{row['platform_type']}] {row['name']} ({row['code']}): "
                f"status={row['status']} +{row['new_jobs_added']} dups={row['duplicates_skipped']}",
                flush=True,
            )
    finally:
        db.close()

    print("=== REAL LOGO BACKFILL ===")
    backfill_logos()

    db = SessionLocal()
    try:
        jobs = (
            db.query(JobListing)
            .filter(JobListing.is_active == True, JobListing.duplicate_of == None)  # noqa: E712
            .all()
        )
        desc_lens = [len((j.description or "").strip()) for j in jobs]
        stubs = sum(1 for n in desc_lens if n < 120)
        unk_cat = sum(1 for j in jobs if (j.job_category or "Unknown") in ("Unknown", "Other"))
        unk_sub = sum(1 for j in jobs if (j.job_subcategory or "Unknown") == "Unknown")
        unk_lvl = sum(1 for j in jobs if (j.job_level or "Unknown") == "Unknown")

        print("=== SUMMARY REPORT ===")
        print(f"  Active unique jobs : {len(jobs)}")
        print(f"  By source          : {dict(Counter(j.source for j in jobs))}")
        print(f"  Min desc len       : {min(desc_lens) if desc_lens else 0} chars (1-line stubs: {stubs})")
        print(f"  Unknown cat/sub/lvl: {unk_cat} / {unk_sub} / {unk_lvl}")
    finally:
        db.close()


if __name__ == "__main__":
    main()
