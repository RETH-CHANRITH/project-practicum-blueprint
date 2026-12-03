"""
backend/app/services/scheduler.py
=================================
Automated Background Scraping Worker for JobMatch.

Periodically syncs Telegram channels and external job sources on a configurable interval.
Provides live status tracking (idle, running, last_scraped_at) for the Admin UI.
"""

import asyncio
import logging
import os
from datetime import datetime
from typing import Optional, Dict, Any, List

from app.core.config import settings
from app.core.database import SessionLocal
from app.services.scraper import scrape_and_ingest_telegram

logger = logging.getLogger(__name__)

# State tracker for UI display
scheduler_state: Dict[str, Any] = {
    "is_running": False,
    "current_status": "active",  # 'active', 'scraping_in_progress', 'idle'
    "last_scraped_at": None,
    "last_run_jobs_added": 0,
    "last_sources": [],           # list of sources scraped in last cycle
    "last_error": None,
}

async def auto_scrape_loop():
    """Background task that runs continuously while the FastAPI server is alive."""
    logger.info(
        "Auto-scraper background task initiated. Interval: %s minutes",
        settings.SCRAPER_INTERVAL_MINUTES
    )
    
    # Short delay on boot to allow DB connection pool to settle
    await asyncio.sleep(5)

    while True:
        try:
            scheduler_state["current_status"] = "scraping_in_progress"
            logger.info("Executing scheduled job scraping cycle...")

            # Run in worker thread so it doesn't block FastAPI async event loop
            loop = asyncio.get_running_loop()
            result = await loop.run_in_executor(None, _execute_scrape_sync)

            scheduler_state["last_scraped_at"] = datetime.utcnow().isoformat() + "Z"
            scheduler_state["last_run_jobs_added"] = result.get("total_new_added", 0)
            scheduler_state["last_sources"] = result.get("sources_scraped", [])
            scheduler_state["current_status"] = "active"
            scheduler_state["last_error"] = None

            logger.info("Auto-scrape cycle completed: %s new jobs", result.get("total_new_added", 0))

        except Exception as exc:
            logger.error("Auto-scrape cycle failed: %s", exc)
            scheduler_state["current_status"] = "idle"
            scheduler_state["last_error"] = str(exc)

        # Sleep for configured interval
        interval_seconds = max(60, settings.SCRAPER_INTERVAL_MINUTES * 60)
        await asyncio.sleep(interval_seconds)


def _execute_scrape_sync() -> Dict[str, Any]:
    """
    Strict 2-stage Bronze -> Gold ETL cycle — runs on every scheduler tick.
    1. Stage 1 (Scraper ONLY): scrapes all active sources into `raw_scraped_jobs` (`status='pending'`, 0 writes to `job_listings`)
    2. Stage 2 (Classify + Normalize): `raw_processor.py` cleans, classifies, deduplicates, and promotes valid rows -> `job_listings`
    """
    from app.services.raw_processor import process_pending_raw_jobs
    from app.services.scraper import scrape_all_active_sources

    db = SessionLocal()
    try:
        # Stage 1: Fetch raw data ONLY -> raw_scraped_jobs (status='pending')
        all_res = scrape_all_active_sources(db, process_immediately=False)
        sources_scraped: List[str] = []
        for item in all_res.get("results", []):
            src_label = item.get("name") or item.get("code") or "unknown"
            staged = item.get("staged_pending", 0)
            st = item.get("status", "ok")
            sources_scraped.append(f"{src_label} (staged={staged}, {st})")

        # Stage 2: Classify + Normalize pending rows -> Master Clean `job_listings`
        proc_res = process_pending_raw_jobs(db, limit=200)
        total_new_added = int(proc_res.get("processed", 0))
        if proc_res.get("scanned", 0) > 0:
            sources_scraped.append(
                f"raw_processor (+{proc_res['processed']}, dup={proc_res['duplicates']}, rej={proc_res['rejected']})"
            )

        return {
            "status": "success",
            "sources_scraped": sources_scraped,
            "total_new_added": total_new_added,
        }
    finally:
        db.close()


def get_scheduler_status() -> Dict[str, Any]:
    """Returns current scheduler state for the Admin API/UI."""
    return scheduler_state
