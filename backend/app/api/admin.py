from typing import Optional
from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func
from sqlalchemy.orm import Session
from app.core.config import settings
from app.core.database import get_db
from app.api.deps import get_current_admin_user
from app.models.models import User, JobListing, Skill, RawScrapedJob
from app.schemas.schemas import (
    ScrapeResponse,
    ScrapeRequest,
    AdminStatsResponse,
    RawScrapedJobResponse,
    RawScrapedJobListResponse,
    ProcessRawJobsRequest,
    ProcessRawJobsResponse,
)
from app.pipeline.run import process_pending
from app.pipeline.tools.raw_hash import ALLOWED_STATUSES, normalize_source_platform
from app.services.scrape_service import pipeline_status, run_scrape

router = APIRouter(prefix="/admin", tags=["Admin & Data Scraping"])

@router.get("/stats", response_model=AdminStatsResponse)
def get_admin_stats(
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db)
):
    """
    Get system-wide overview statistics.
    Admin privileges required.
    """
    total_candidates = db.query(User).filter(User.role == "user").count()
    total_jobs = db.query(JobListing).count()
    total_skills = db.query(Skill).count()

    import re
    sources = [s[0] for s in db.query(JobListing.source).distinct().all()]

    # Count jobs per source (JobNet, BongThom, Khmer24, Telegram, etc.)
    jobs_by_source = {}
    for s in sources:
        jobs_by_source[s] = db.query(JobListing).filter(JobListing.source == s).count()

    # Extract distinct Telegram channel names from stored source_urls
    tg_jobs = db.query(JobListing.source_url).filter(JobListing.source == "Telegram").all()
    telegram_channels = set()
    for row in tg_jobs:
        url = row[0] or ""
        match = re.search(r't\.me/(?:s/)?([^/]+)', url)
        if match:
            telegram_channels.add(f"@{match.group(1)}")

    sched = pipeline_status(db)

    return AdminStatsResponse(
        total_candidates=total_candidates,
        total_jobs=total_jobs,
        total_skills=total_skills,
        active_sources=sources,
        jobs_by_source=jobs_by_source,
        telegram_channels=sorted(list(telegram_channels)),
        auto_scraper_status=sched["current_status"],
        last_scraped_at=sched["last_scraped_at"],
        next_scrape_in_minutes=settings.SCRAPER_INTERVAL_MINUTES
    )

from app.services.importer import import_from_json_file
import os

_DATASET_FILES = {
    "khmer24": "Khmer24_com.json",
    "cambojob": "cambojob_com.json",
    "workingna": "workingna_com.json",
    "aseanworks": "AseanWorks_com.json",
    "forval": "forval_com.json",
    "pphr": "pphr_com.json",
}


@router.post("/scrape", response_model=ScrapeResponse, status_code=status.HTTP_200_OK)
def trigger_scrape(
    request: ScrapeRequest = ScrapeRequest(),
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db)
):
    """
    EP-13: Trigger ingestion NOW through the shared 4-stage pipeline (same path as
    `python -m app.worker`). `source` may be:
    - 'all', 'telegram', 'bongthom', 'jobnet', 'web', 'linkedin' (authorized API/feed only)
    - 'linkedin:<keywords>' (authorized API/feed only)
    - a public job-site URL (listing or single job page; robots.txt respected)
    - a Telegram channel ('@name', 'name' or a t.me link)
    - a local historical dataset key (e.g. 'khmer24')
    Admin privileges required.
    """
    src_clean = request.source.strip()
    src_lower = src_clean.lower()

    # Local historical dataset imports (file-based, not scraping)
    if src_lower in _DATASET_FILES:
        poc_dir = os.getenv(
            "POC_DATA_DIR",
            os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "data")),
        )
        filepath = os.path.join(poc_dir, _DATASET_FILES[src_lower])
        if not os.path.exists(filepath):
            return ScrapeResponse(
                status="unavailable",
                source=src_lower.capitalize(),
                new_jobs_added=0,
                duplicates_skipped=0,
                total_jobs=db.query(JobListing).count(),
                channel=None,
                message=f"Local dataset file {_DATASET_FILES[src_lower]} not found.",
            )
        res = import_from_json_file(db, filepath, dry_run=request.dry_run)
        return ScrapeResponse(
            status="completed" if not request.dry_run else "dry_run",
            source=src_lower.capitalize(),
            new_jobs_added=res["inserted"],
            duplicates_skipped=res["updated"],
            total_jobs=db.query(JobListing).count(),
            channel=None,
        )

    if request.dry_run:
        return ScrapeResponse(
            status="dry_run",
            source=src_clean or "all",
            new_jobs_added=0,
            duplicates_skipped=0,
            total_jobs=db.query(JobListing).count(),
            channel=None,
            message="Dry run: nothing fetched or saved.",
        )

    result = run_scrape(db, src_clean, process_immediately=request.process_immediately)
    conn, proc = result["connect"], result["process"]
    errors = [f"{r['source']}: {r['error']}" for r in conn.get("sources", []) if r.get("error")]
    return ScrapeResponse(
        status="success" if not errors else "partial",
        source=result["label"],
        new_jobs_added=int(proc.get("processed", 0)),
        duplicates_skipped=int(proc.get("duplicates", 0)),
        total_jobs=db.query(JobListing).count(),
        channel=None,
        message=(
            f"{result['label']} pipeline: {conn.get('total_staged_pending', 0)} staged, "
            f"{proc.get('processed', 0)} processed, {proc.get('duplicates', 0)} duplicates, "
            f"{proc.get('rejected', 0)} rejected." + (f" Errors: {'; '.join(errors)}" if errors else "")
        ),
    )


@router.get("/raw-jobs", response_model=RawScrapedJobListResponse, status_code=status.HTTP_200_OK)
def list_raw_scraped_jobs(
    processing_status: Optional[str] = Query(None, alias="status"),
    source_platform: Optional[str] = Query(None),
    skip: int = Query(0, ge=0),
    limit: int = Query(20, ge=1, le=100),
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """
    EP-29: Inspect the strict raw staging table (`raw_scraped_jobs`) with status counts and pagination.
    Admin privileges required.
    """
    counts_rows = (
        db.query(RawScrapedJob.processing_status, func.count(RawScrapedJob.id))
        .group_by(RawScrapedJob.processing_status)
        .all()
    )
    counts_by_status = {st: 0 for st in sorted(ALLOWED_STATUSES)}
    for st, cnt in counts_rows:
        counts_by_status[st] = cnt

    q = db.query(RawScrapedJob)
    if processing_status:
        q = q.filter(RawScrapedJob.processing_status == processing_status.strip().lower())
    if source_platform:
        q = q.filter(RawScrapedJob.source_platform == normalize_source_platform(source_platform))

    total = q.count()
    items = q.order_by(RawScrapedJob.id.desc()).offset(skip).limit(limit).all()

    return RawScrapedJobListResponse(
        total=total,
        counts_by_status=counts_by_status,
        items=[RawScrapedJobResponse.model_validate(item) for item in items],
    )


@router.post("/raw-jobs/process", response_model=ProcessRawJobsResponse, status_code=status.HTTP_200_OK)
def trigger_process_raw_jobs(
    request: ProcessRawJobsRequest = ProcessRawJobsRequest(),
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """
    EP-30: Run Stage 2 ETL processor on `pending` rows in `raw_scraped_jobs`,
    normalizing, classifying, deduplicating, and loading clean records into `job_listings`.
    Admin privileges required.
    """
    from app.worker import SOURCES

    result = process_pending(
        db,
        sources=SOURCES,
        limit=request.limit,
        source_platform=request.source_platform,
    )
    return ProcessRawJobsResponse(status="completed", **result)
