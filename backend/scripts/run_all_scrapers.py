"""
backend/scripts/run_all_scrapers.py
===================================
Unified multi-source live scraper runner for JobMatch Cambodia.

Runs one full worker cycle over every plug-in source (Telegram, BongThom, JobNet,
generic web, authorized LinkedIn) via the shared pipeline,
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
from app.worker import run_worker_cycle
from scripts.backfill_company_logos import main as backfill_logos


def main() -> None:
    db = SessionLocal()
    try:
        print("=== MULTI-SOURCE LIVE SCRAPE (ALL ACTIVE SOURCES) ===")
        summary = run_worker_cycle(process_limit=500)
        print(
            f"  Summary: staged={summary['staged_pending']} processed={summary['processed']} "
            f"duplicates={summary['duplicates']} rejected={summary['rejected']} failed={summary['failed']}",
            flush=True,
        )
        for row in summary.get("sources", []):
            print(f"  - {row.get('source')}: staged={row.get('staged_pending', 0)} error={row.get('error')}", flush=True)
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
