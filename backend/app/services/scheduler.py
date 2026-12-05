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
    """Delegate scheduled sync cycles to the standalone 4-stage pipeline worker."""
    from app.worker import run_worker_cycle

    summary = run_worker_cycle(process_limit=200, skip_scrape=False)
    sources_scraped: List[str] = [
        f"{item.get('source', 'unknown')} (staged={item.get('staged_pending', 0)})"
        for item in summary.get("sources", [])
    ]
    return {
        "status": "success",
        "total_new_added": int(summary.get("processed", 0)),
        "sources_scraped": sources_scraped,
    }


def get_scheduler_status() -> Dict[str, Any]:
    """Returns current scheduler state for the Admin API/UI."""
    return scheduler_state
