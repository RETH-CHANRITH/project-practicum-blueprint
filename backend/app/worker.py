"""
backend/app/worker.py
=====================
Standalone background worker process for JobMatch Cambodia (`python -m app.worker`).

Declares the active plug-in `SOURCES` list and runs the 4-stage re-runnable
pipeline via `app.pipeline.run`:
  1. Connect           (`sources/<name>/fetch.py` -> unsaved `RawScrapedJob` -> saved by `run.py`)
  2. Parse             (`sources/<name>/parse.py` -> in-memory `ParsedPost` or `NotAJob`)
  3. Normalize & link  (`normalize.py` + `link.py` -> plain `dict` of `job_listings` values)
  4. Dedup & save      (`dedup.py` + `save.py` -> single atomic transaction)

Usage:
    # Run one full cycle by hand (ideal for live demos & testing)
    python -m app.worker --once

    # Re-run improved rules on existing raw_scraped_jobs without scraping again
    python -m app.worker --rerun

    # Run continuously every SCRAPER_INTERVAL_MINUTES (default 15 min)
    python -m app.worker
"""

from __future__ import annotations

import argparse
import logging
import signal
import sys
import time
from typing import Any, Dict, List, Optional

from app.core.config import settings
from app.core.database import SessionLocal
from app.pipeline.run import connect_all, process_pending, reset_to_pending
from app.pipeline.sources import (
    aseanworks,
    bongthom,
    cambojob,
    camhr,
    jobify,
    jobnet,
    khmer24,
    linkedin,
    reliefweb,
    telegram,
    web,
)

# Plug-in registry: to add a new source, add its folder in `app/pipeline/sources/`
# and add one entry here. Shared pipeline stages never change.
SOURCES = [
    telegram,
    bongthom,
    jobnet,
    web,
    linkedin,
    khmer24,
    cambojob,
    camhr,
    jobify,
    reliefweb,
    aseanworks,
]

logger = logging.getLogger("app.worker")

_shutdown_requested = False


def _handle_signal(signum: int, _frame: Any) -> None:
    global _shutdown_requested
    logger.info("Worker received signal %s; shutting down cleanly after current step.", signum)
    _shutdown_requested = True


def _select_sources(source_names: Optional[List[str]]) -> List[Any]:
    if not source_names:
        return list(SOURCES)
    wanted = {s.strip().lower() for s in source_names if s and s.strip()}
    return [src for src in SOURCES if getattr(src, "NAME", "").lower() in wanted]


def run_worker_cycle(
    process_limit: int = 200,
    skip_scrape: bool = False,
    rerun: bool = False,
    source_names: Optional[List[str]] = None,
) -> Dict[str, Any]:
    """Execute one 4-stage pipeline cycle over the configured `SOURCES`."""
    selected_sources = _select_sources(source_names)
    source_filter = source_names[0] if source_names and len(source_names) == 1 else None

    db = SessionLocal()
    try:
        reset_count = 0
        if rerun:
            reset_count = reset_to_pending(db, source_platform=source_filter)

        staged_summary: Dict[str, Any] = {"sources": [], "total_staged_pending": 0}
        if not skip_scrape and not rerun:
            from app.services.scrape_service import load_dynamic_fetch_kwargs

            dyn_kwargs = load_dynamic_fetch_kwargs(db)
            staged_summary = (
                connect_all(db, selected_sources, fetch_kwargs=dyn_kwargs)
                if dyn_kwargs
                else connect_all(db, selected_sources)
            )

        proc_res = process_pending(
            db,
            sources=selected_sources,
            limit=max(1, int(process_limit)),
            source_platform=source_filter,
        )
        return {
            "status": "success",
            "reset_to_pending": reset_count,
            "staged_pending": int(staged_summary.get("total_staged_pending", 0)),
            "sources": staged_summary.get("sources", []),
            "processed": int(proc_res.get("processed", 0)),
            "duplicates": int(proc_res.get("duplicates", 0)),
            "rejected": int(proc_res.get("rejected", 0)),
            "failed": int(proc_res.get("failed", 0)),
            "scanned": int(proc_res.get("scanned", 0)),
            "by_source": proc_res.get("by_source", {}),
        }
    finally:
        db.close()


def _log_per_source_summary(summary: Dict[str, Any]) -> None:
    """Emit one concise INFO summary line per source for Render cron observability."""
    by_source = summary.get("by_source") or {}
    connect_sources = summary.get("sources") or []
    seen = set()

    for src_res in connect_sources:
        name = str(src_res.get("source") or "unknown")
        seen.add(name)
        proc = by_source.get(name) or {}
        fetched = int(src_res.get("inserted", 0)) + int(src_res.get("updated", 0)) + int(src_res.get("unchanged", 0))
        staged = int(src_res.get("staged_pending", 0))
        unchanged = int(src_res.get("unchanged", 0))
        err = src_res.get("error")
        status = f"blocked:{err}" if err else "ok"
        logger.info(
            "Source summary [%s]: fetched=%s staged=%s unchanged=%s parsed=%s duplicates=%s rejected=%s failed=%s status=%s",
            name,
            fetched,
            staged,
            unchanged,
            int(proc.get("processed", 0)),
            int(proc.get("duplicates", 0)),
            int(proc.get("rejected", 0)),
            int(proc.get("failed", 0)),
            status,
        )

    for name, proc in by_source.items():
        if name in seen:
            continue
        logger.info(
            "Source summary [%s]: fetched=0 staged=0 unchanged=0 parsed=%s duplicates=%s rejected=%s failed=%s status=ok",
            name,
            int(proc.get("processed", 0)),
            int(proc.get("duplicates", 0)),
            int(proc.get("rejected", 0)),
            int(proc.get("failed", 0)),
        )


def run_worker_loop(
    interval_minutes: Optional[int] = None,
    process_limit: int = 200,
    once: bool = False,
    skip_scrape: bool = False,
    rerun: bool = False,
    source_names: Optional[List[str]] = None,
) -> int:
    """Run one cycle (`once=True`) or loop every `interval_minutes` until signalled."""
    global _shutdown_requested
    _shutdown_requested = False

    interval_sec = max(60, int((interval_minutes or settings.SCRAPER_INTERVAL_MINUTES or 120) * 60))

    if once:
        logger.info("Running single JobMatch worker cycle (limit=%s, rerun=%s)...", process_limit, rerun)
        summary = run_worker_cycle(
            process_limit=process_limit,
            skip_scrape=skip_scrape,
            rerun=rerun,
            source_names=source_names,
        )
        _log_per_source_summary(summary)
        logger.info(
            "Worker cycle complete: staged=%s, reset=%s, scanned=%s, processed=%s, duplicates=%s, rejected=%s, failed=%s",
            summary["staged_pending"],
            summary["reset_to_pending"],
            summary["scanned"],
            summary["processed"],
            summary["duplicates"],
            summary["rejected"],
            summary["failed"],
        )
        return 0

    logger.info(
        "Starting JobMatch standalone worker loop (interval=%s min, limit=%s)...",
        interval_sec // 60,
        process_limit,
    )
    while not _shutdown_requested:
        try:
            summary = run_worker_cycle(
                process_limit=process_limit,
                skip_scrape=skip_scrape,
                rerun=False,
                source_names=source_names,
            )
            _log_per_source_summary(summary)
            logger.info(
                "Worker cycle complete: staged=%s, scanned=%s, processed=%s, duplicates=%s, rejected=%s, failed=%s",
                summary["staged_pending"],
                summary["scanned"],
                summary["processed"],
                summary["duplicates"],
                summary["rejected"],
                summary["failed"],
            )
        except Exception as exc:
            logger.exception("Worker cycle failed: %s", exc)

        for _ in range(interval_sec):
            if _shutdown_requested:
                break
            time.sleep(1)

    logger.info("JobMatch worker stopped cleanly.")
    return 0


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="python -m app.worker",
        description="JobMatch Cambodia standalone 4-stage scraping & ETL worker.",
    )
    parser.add_argument(
        "--once",
        action="store_true",
        help="Run a single 4-stage cycle and exit (ideal for manual demos).",
    )
    parser.add_argument(
        "--process-only",
        action="store_true",
        help="Skip Stage 1 Connect and only process pending rows in raw_scraped_jobs.",
    )
    parser.add_argument(
        "--rerun",
        action="store_true",
        help="Reset existing raw_scraped_jobs rows to pending and re-run rules without scraping again.",
    )
    parser.add_argument(
        "--sources",
        type=str,
        default=None,
        help="Optional comma-separated source names (e.g. telegram,bongthom,jobnet).",
    )
    parser.add_argument(
        "--interval-minutes",
        type=int,
        default=None,
        help="Override SCRAPER_INTERVAL_MINUTES for loop mode (default: 120).",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=200,
        help="Maximum pending raw_scraped_jobs rows to process per cycle (default: 200).",
    )
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
    )
    signal.signal(signal.SIGINT, _handle_signal)
    signal.signal(signal.SIGTERM, _handle_signal)

    args = build_arg_parser().parse_args(argv)
    parsed_sources = (
        [s.strip().lower() for s in args.sources.split(",") if s.strip()]
        if args.sources
        else None
    )
    return run_worker_loop(
        interval_minutes=args.interval_minutes,
        process_limit=args.limit,
        once=args.once or args.rerun,
        skip_scrape=args.process_only,
        rerun=args.rerun,
        source_names=parsed_sources,
    )


if __name__ == "__main__":
    sys.exit(main())
