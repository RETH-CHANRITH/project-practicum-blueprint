from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func
from sqlalchemy.orm import Session, selectinload
from app.core.config import settings
from app.core.database import get_db
from app.api.deps import get_current_admin_user
from app.models.models import User, JobListing, JobSkill, SavedJob, Profile, ProfileSkill, Skill, RawScrapedJob
from app.schemas.schemas import (
    ScrapeResponse,
    ScrapeRequest,
    AdminStatsResponse,
    RawScrapedJobResponse,
    RawScrapedJobListResponse,
    ProcessRawJobsRequest,
    ProcessRawJobsResponse,
    AdminJobStatusRequest,
    AdminJobActionResponse,
    AdminUserSummary,
    AdminUserListResponse,
    AdminSkillCreateRequest,
    SkillResponse,
    ScraperScheduleResponse,
    ScraperScheduleUpdateRequest,
)
from app.pipeline.run import process_pending
from app.pipeline.tools.raw_hash import ALLOWED_STATUSES, normalize_source_platform
from app.services.auto_scraper_scheduler import auto_scraper_scheduler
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
    auto_scraper_scheduler.register_custom_source(src_clean)
    conn, proc = result["connect"], result["process"]
    errors = [f"{r['source']}: {r['error']}" for r in conn.get("sources", []) if r.get("error")]
    summary_msg = (
        f"{result['label']} pipeline: {conn.get('total_staged_pending', 0)} staged, "
        f"{proc.get('processed', 0)} processed, {proc.get('duplicates', 0)} duplicates, "
        f"{proc.get('rejected', 0)} rejected." + (f" Errors: {'; '.join(errors)}" if errors else "")
    )
    auto_scraper_scheduler.record_manual_run(
        sources=[src_clean or "all"],
        staged=int(conn.get("total_staged_pending", 0)),
        processed=int(proc.get("processed", 0)),
        duplicates=int(proc.get("duplicates", 0)),
        rejected=int(proc.get("rejected", 0)),
        status="success" if not errors else "partial",
        message=summary_msg,
    )
    return ScrapeResponse(
        status="success" if not errors else "partial",
        source=result["label"],
        new_jobs_added=int(proc.get("processed", 0)),
        duplicates_skipped=int(proc.get("duplicates", 0)),
        total_jobs=db.query(JobListing).count(),
        channel=None,
        message=summary_msg,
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


@router.patch("/jobs/{job_id}/status", response_model=AdminJobActionResponse, status_code=status.HTTP_200_OK)
def update_job_status(
    job_id: int,
    payload: AdminJobStatusRequest,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-31: Activate or deactivate a JobListing without deleting staging history."""
    job = db.query(JobListing).filter(JobListing.id == job_id).first()
    if not job:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"Job listing with ID {job_id} not found", "details": []}},
        )
    job.is_active = bool(payload.is_active)
    job.status = "active" if payload.is_active else "closed"
    db.commit()
    db.refresh(job)
    action = "activated" if job.is_active else "deactivated"
    return AdminJobActionResponse(
        id=job.id,
        is_active=job.is_active,
        status=job.status,
        deleted=False,
        message=f"Job listing {action}",
    )


@router.delete("/jobs/{job_id}", response_model=AdminJobActionResponse, status_code=status.HTTP_200_OK)
def delete_job_listing(
    job_id: int,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-32: Permanently delete a JobListing after unlinking raw rows & duplicates."""
    job = db.query(JobListing).filter(JobListing.id == job_id).first()
    if not job:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"Job listing with ID {job_id} not found", "details": []}},
        )
    db.query(RawScrapedJob).filter(RawScrapedJob.processed_job_id == job.id).update(
        {
            "processed_job_id": None,
            "processing_status": "rejected",
            "rejection_reason": "deleted_by_admin",
        },
        synchronize_session=False,
    )
    db.query(JobListing).filter(JobListing.duplicate_of == job.id).update(
        {"duplicate_of": None}, synchronize_session=False
    )
    db.query(JobSkill).filter(JobSkill.job_id == job.id).delete(synchronize_session=False)
    db.query(SavedJob).filter(SavedJob.job_id == job.id).delete(synchronize_session=False)
    db.delete(job)
    db.commit()
    return AdminJobActionResponse(id=job_id, deleted=True, message="Job listing deleted")


@router.get("/users", response_model=AdminUserListResponse, status_code=status.HTTP_200_OK)
def list_admin_users(
    role: Optional[str] = Query(None),
    search: Optional[str] = Query(None),
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-33: Read-only directory of User accounts with linked Profile & Skill names (no password_hash)."""
    candidates = db.query(User).filter(User.role == "user").count()
    admins = db.query(User).filter(User.role == "admin").count()

    q = (
        db.query(User)
        .options(selectinload(User.profile).selectinload(Profile.skills).selectinload(ProfileSkill.skill))
        .order_by(User.id.desc())
    )
    if role and role.strip():
        q = q.filter(User.role == role.strip().lower())

    users = q.all()
    term = (search or "").strip().lower()
    items = []
    for u in users:
        prof = u.profile
        full_name = prof.full_name if prof else None
        if term:
            haystack = " ".join(str(x or "").lower() for x in (u.email, u.phone_number, full_name))
            if term not in haystack:
                continue
        skills = sorted(
            [ps.skill.name for ps in (prof.skills if prof else []) if ps.skill and ps.skill.name]
        )
        items.append(
            AdminUserSummary(
                id=u.id,
                email=u.email,
                phone_number=u.phone_number,
                role=u.role,
                auth_provider=getattr(u, "auth_provider", None) or "email",
                full_name=full_name,
                avatar_url=prof.avatar_url if prof else None,
                preferred_role=prof.preferred_role if prof else None,
                preferred_location=prof.preferred_location if prof else None,
                experience_level=prof.experience_level if prof else None,
                skills=skills,
                created_at=u.created_at,
            )
        )

    return AdminUserListResponse(
        total=candidates + admins,
        candidates=candidates,
        admins=admins,
        items=items,
    )


@router.post("/skills", response_model=SkillResponse, status_code=status.HTTP_201_CREATED)
def create_admin_skill(
    payload: AdminSkillCreateRequest,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-34: Create a normalized Skill tag in the master taxonomy."""
    clean_name = payload.name.strip()
    clean_cat = payload.category.strip() or "General"
    if not clean_name:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={"error": {"code": "VALIDATION_ERROR", "message": "Skill name cannot be blank", "details": []}},
        )
    existing = db.query(Skill).filter(func.lower(Skill.name) == clean_name.lower()).first()
    if existing:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={"error": {"code": "CONFLICT", "message": f"Skill '{clean_name}' already exists", "details": []}},
        )
    skill = Skill(name=clean_name, category=clean_cat)
    db.add(skill)
    db.commit()
    db.refresh(skill)
    return skill


@router.delete("/skills/{skill_id}", response_model=AdminJobActionResponse, status_code=status.HTTP_200_OK)
def delete_admin_skill(
    skill_id: int,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-37: Permanently delete a normalized Skill tag after unlinking job_skills & profile_skills."""
    skill = db.query(Skill).filter(Skill.id == skill_id).first()
    if not skill:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"Skill with ID {skill_id} not found", "details": []}},
        )
    skill_name = skill.name
    db.query(JobSkill).filter(JobSkill.skill_id == skill_id).delete(synchronize_session=False)
    db.query(ProfileSkill).filter(ProfileSkill.skill_id == skill_id).delete(synchronize_session=False)
    db.delete(skill)
    db.commit()
    return AdminJobActionResponse(
        id=skill_id,
        deleted=True,
        message=f"Skill '{skill_name}' deleted",
    )


@router.get("/scraper-schedule", response_model=ScraperScheduleResponse, status_code=status.HTTP_200_OK)
def get_scraper_schedule(
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-35: Return live Auto-Scraper schedule configuration, countdowns, and recent run history."""
    return ScraperScheduleResponse(**auto_scraper_scheduler.get_snapshot(db))


@router.put("/scraper-schedule", response_model=ScraperScheduleResponse, status_code=status.HTTP_200_OK)
def update_scraper_schedule(
    payload: ScraperScheduleUpdateRequest,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-36: Update Auto-Scraper enabled state, interval, selected sources, and ETL behavior."""
    if payload.selected_sources is not None and len(payload.selected_sources) == 0:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={
                "error": {
                    "code": "VALIDATION_ERROR",
                    "message": "Select at least one job source for scheduled scraping.",
                    "details": [],
                }
            },
        )
    auto_scraper_scheduler.update_schedule(
        enabled=payload.enabled,
        interval_minutes=payload.interval_minutes,
        selected_sources=payload.selected_sources,
        process_immediately=payload.process_immediately,
    )
    return ScraperScheduleResponse(**auto_scraper_scheduler.get_snapshot(db))
