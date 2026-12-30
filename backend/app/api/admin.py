import asyncio
from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.responses import StreamingResponse
from jose import JWTError, jwt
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
    AdminJobUpdateRequest,
    AdminUserRoleRequest,
    AdminRawRetryResponse,
    AdminRawBatchRetryRequest,
    AdminRawBatchRetryResponse,
    AdminJobListResponse,
    JobDetailResponse,
)
from app.api.jobs import format_job_item
from app.pipeline.run import process_pending
from app.pipeline.tools.raw_hash import ALLOWED_STATUSES, normalize_source_platform
from app.services.auto_scraper_scheduler import auto_scraper_scheduler
from app.services.realtime_events import format_sse, publish_admin_event, realtime_hub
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
    from app.pipeline.sources.telegram.fetch import DEFAULT_CHANNELS as TG_DEFAULT_CHANNELS

    sources = [s[0] for s in db.query(JobListing.source).distinct().all()]

    # Count jobs per source (web portals + individual Telegram @channels)
    hidden_tg = {"@workingnajob", "@bongthomcom"}
    jobs_by_source: dict[str, int] = {}
    telegram_channels = {f"@{ch}" for ch in TG_DEFAULT_CHANNELS if f"@{ch}".lower() not in hidden_tg}

    for s in sources:
        if not s:
            continue
        if s.strip().lower() == "telegram":
            # Attribute legacy generic "Telegram" rows to their exact @channel handle
            legacy_rows = db.query(JobListing.source_url).filter(JobListing.source == s).all()
            for (url,) in legacy_rows:
                m = re.search(r"t\.me/(?:s/)?([A-Za-z0-9_]+)", url or "")
                ch_key = f"@{m.group(1)}" if m else "Telegram"
                if ch_key.lower() in hidden_tg:
                    continue
                jobs_by_source[ch_key] = jobs_by_source.get(ch_key, 0) + 1
                if ch_key.startswith("@"):
                    telegram_channels.add(ch_key)
        else:
            if s.strip().lower() in hidden_tg:
                continue
            cnt = db.query(JobListing).filter(JobListing.source == s).count()
            jobs_by_source[s] = jobs_by_source.get(s, 0) + cnt
            if s.startswith("@"):
                telegram_channels.add(s)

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

    result = run_scrape(
        db,
        src_clean,
        process_immediately=request.process_immediately,
        max_process_seconds=55.0,
    )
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
    publish_admin_event(
        topic="pipeline",
        action="scrape_completed",
        summary=summary_msg,
        actor_id=admin.id,
        data={
            "source": result["label"],
            "new_jobs_added": int(proc.get("processed", 0)),
            "duplicates_skipped": int(proc.get("duplicates", 0)),
        },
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
    counts_q = db.query(RawScrapedJob.processing_status, func.count(RawScrapedJob.id))
    if source_platform:
        counts_q = counts_q.filter(
            RawScrapedJob.source_platform == normalize_source_platform(source_platform)
        )
    counts_rows = counts_q.group_by(RawScrapedJob.processing_status).all()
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
        max_seconds=55.0,
    )
    publish_admin_event(
        topic="pipeline",
        action="raw_processed",
        summary=f"Processed {result.get('processed', 0)} raw rows ({result.get('duplicates', 0)} dup, {result.get('rejected', 0)} rej)",
        actor_id=admin.id,
        data=result,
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
    publish_admin_event(
        topic="jobs",
        action="job_activated" if job.is_active else "job_hidden",
        summary=f"Job #{job.id} {action}",
        actor_id=admin.id,
        data={"job_id": job.id, "is_active": job.is_active, "status": job.status},
    )
    return AdminJobActionResponse(
        id=job.id,
        is_active=job.is_active,
        status=job.status,
        deleted=False,
        message=f"Job listing {action}",
    )


@router.get("/jobs", response_model=AdminJobListResponse, status_code=status.HTTP_200_OK)
def list_admin_jobs(
    status_filter: str = Query("all", alias="status"),
    skip: int = Query(0, ge=0),
    limit: int = Query(500, ge=1, le=500),
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-43: List all JobListings across active, hidden (closed), and trash (deleted) states."""
    active_count = db.query(JobListing).filter(JobListing.is_active == True).count()  # noqa: E712
    trash_count = db.query(JobListing).filter(JobListing.is_active == False, JobListing.status == "expired").count()  # noqa: E712
    hidden_count = db.query(JobListing).filter(JobListing.is_active == False, JobListing.status != "expired").count()  # noqa: E712

    q = db.query(JobListing)
    st = (status_filter or "all").strip().lower()
    if st == "active":
        q = q.filter(JobListing.is_active == True)  # noqa: E712
    elif st == "hidden":
        q = q.filter(JobListing.is_active == False, JobListing.status != "expired")  # noqa: E712
    elif st == "trash":
        q = q.filter(JobListing.is_active == False, JobListing.status == "expired")  # noqa: E712

    total = q.count()
    rows = q.order_by(JobListing.id.desc()).offset(skip).limit(limit).all()
    return AdminJobListResponse(
        total=total,
        active_count=active_count,
        hidden_count=hidden_count,
        trash_count=trash_count,
        jobs=[format_job_item(j) for j in rows],
    )


@router.get("/jobs/{job_id}", response_model=JobDetailResponse, status_code=status.HTTP_200_OK)
def get_admin_job_detail(
    job_id: int,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """Admin-only detail lookup that also works for hidden & trashed JobListings."""
    job = db.query(JobListing).filter(JobListing.id == job_id).first()
    if not job:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"Job listing with ID {job_id} not found", "details": []}},
        )
    item = format_job_item(job)
    return JobDetailResponse(**item.model_dump(), description=job.description, created_at=job.created_at)


@router.delete("/jobs/{job_id}", response_model=AdminJobActionResponse, status_code=status.HTTP_200_OK)
def delete_job_listing(
    job_id: int,
    soft: bool = Query(False),
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-32: Move a JobListing to Trash (`?soft=true`, undoable) or permanently delete it."""
    job = db.query(JobListing).filter(JobListing.id == job_id).first()
    if not job:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"Job listing with ID {job_id} not found", "details": []}},
        )
    if soft:
        job.is_active = False
        job.status = "expired"
        db.commit()
        db.refresh(job)
        publish_admin_event(
            topic="jobs",
            action="job_trashed",
            summary=f"Job #{job.id} moved to Trash",
            actor_id=admin.id,
            data={"job_id": job.id, "is_active": False, "status": "expired"},
        )
        return AdminJobActionResponse(
            id=job.id,
            is_active=False,
            status="expired",
            deleted=True,
            message="Job listing moved to Trash",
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
    publish_admin_event(
        topic="jobs",
        action="job_deleted",
        summary=f"Job #{job_id} permanently deleted",
        actor_id=admin.id,
        data={"job_id": job_id},
    )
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
    publish_admin_event(
        topic="skills",
        action="skill_created",
        summary=f"Skill '{skill.name}' added",
        actor_id=admin.id,
        data={"skill_id": skill.id, "name": skill.name, "category": skill.category},
    )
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
    publish_admin_event(
        topic="skills",
        action="skill_deleted",
        summary=f"Skill '{skill_name}' deleted",
        actor_id=admin.id,
        data={"skill_id": skill_id, "name": skill_name},
    )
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
    snapshot = auto_scraper_scheduler.get_snapshot(db)
    publish_admin_event(
        topic="schedule",
        action="schedule_updated",
        summary="Auto-scraper schedule updated",
        actor_id=admin.id,
        data={"enabled": snapshot.get("enabled"), "interval_minutes": snapshot.get("interval_minutes")},
    )
    return ScraperScheduleResponse(**snapshot)


@router.patch("/jobs/{job_id}", response_model=JobDetailResponse, status_code=status.HTTP_200_OK)
def edit_job_listing(
    job_id: int,
    payload: AdminJobUpdateRequest,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-38: Edit scraped fields on a JobListing directly from the Admin Dashboard."""
    job = db.query(JobListing).filter(JobListing.id == job_id).first()
    if not job:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"Job listing with ID {job_id} not found", "details": []}},
        )

    updates = payload.model_dump(exclude_unset=True)
    if "deadline" in updates:
        raw_dl = updates.pop("deadline")
        if raw_dl is None or not str(raw_dl).strip():
            job.deadline = None
        else:
            from datetime import date as _date
            try:
                job.deadline = _date.fromisoformat(str(raw_dl).strip()[:10])
            except ValueError:
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                    detail={"error": {"code": "VALIDATION_ERROR", "message": "Deadline must be YYYY-MM-DD", "details": []}},
                )

    for field, val in updates.items():
        if isinstance(val, str):
            val = val.strip()
        if field == "location" and val:
            job.location = val
            job.normalized_location = val
        elif field == "job_level" and val:
            job.job_level = val
            job.experience_level = val
        elif hasattr(job, field):
            setattr(job, field, val)

    db.commit()
    db.refresh(job)
    publish_admin_event(
        topic="jobs",
        action="job_edited",
        summary=f"Job #{job.id} updated",
        actor_id=admin.id,
        data={"job_id": job.id, "title": job.title},
    )
    item = format_job_item(job)
    return JobDetailResponse(
        **item.model_dump(),
        description=job.description,
        created_at=job.created_at,
    )


@router.patch("/users/{user_id}/role", response_model=AdminUserSummary, status_code=status.HTTP_200_OK)
def update_user_role(
    user_id: int,
    payload: AdminUserRoleRequest,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-39: Switch a user's role between 'user' and 'admin' (blocks self-demotion)."""
    user = (
        db.query(User)
        .options(selectinload(User.profile).selectinload(Profile.skills).selectinload(ProfileSkill.skill))
        .filter(User.id == user_id)
        .first()
    )
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"User with ID {user_id} not found", "details": []}},
        )
    if user.id == admin.id and payload.role != "admin":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"error": {"code": "SELF_DEMOTION_FORBIDDEN", "message": "You cannot demote your own active admin account.", "details": []}},
        )
    user.role = payload.role
    db.commit()
    db.refresh(user)
    publish_admin_event(
        topic="users",
        action="user_role_updated",
        summary=f"User #{user.id} role set to {user.role}",
        actor_id=admin.id,
        data={"user_id": user.id, "role": user.role},
    )
    prof = user.profile
    skills = sorted([ps.skill.name for ps in (prof.skills if prof else []) if ps.skill and ps.skill.name])
    return AdminUserSummary(
        id=user.id,
        email=user.email,
        phone_number=user.phone_number,
        role=user.role,
        auth_provider=getattr(user, "auth_provider", None) or "email",
        full_name=prof.full_name if prof else None,
        avatar_url=prof.avatar_url if prof else None,
        preferred_role=prof.preferred_role if prof else None,
        preferred_location=prof.preferred_location if prof else None,
        experience_level=prof.experience_level if prof else None,
        skills=skills,
        created_at=user.created_at,
    )


@router.delete("/users/{user_id}", response_model=AdminJobActionResponse, status_code=status.HTTP_200_OK)
def delete_admin_user(
    user_id: int,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-40: Permanently delete a user account and its linked profile/saved jobs (blocks self-delete)."""
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"User with ID {user_id} not found", "details": []}},
        )
    if user.id == admin.id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={"error": {"code": "SELF_DELETE_FORBIDDEN", "message": "You cannot delete your own active admin account.", "details": []}},
        )
    label = user.email or user.phone_number or f"User #{user.id}"
    prof = db.query(Profile).filter(Profile.user_id == user_id).first()
    if prof:
        db.delete(prof)
    db.query(SavedJob).filter(SavedJob.user_id == user_id).delete(synchronize_session=False)
    db.delete(user)
    db.commit()
    publish_admin_event(
        topic="users",
        action="user_deleted",
        summary=f"Account '{label}' deleted",
        actor_id=admin.id,
        data={"user_id": user_id},
    )
    return AdminJobActionResponse(
        id=user_id,
        deleted=True,
        message=f"Account '{label}' deleted",
    )


@router.post("/raw-jobs/{raw_id}/retry", response_model=AdminRawRetryResponse, status_code=status.HTTP_200_OK)
def retry_raw_scraped_job(
    raw_id: int,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-41: Reset a single raw staging row to pending and immediately re-run Stage 2–4 ETL."""
    row = db.query(RawScrapedJob).filter(RawScrapedJob.id == raw_id).first()
    if not row:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"Raw job #{raw_id} not found", "details": []}},
        )
    row.processing_status = "pending"
    row.rejection_reason = None
    row.processed_at = None
    db.commit()

    from app.worker import SOURCES
    process_pending(db, sources=SOURCES, limit=1, raw_id=raw_id)
    db.refresh(row)

    st = row.processing_status
    if st == "processed":
        msg = f"Raw #{raw_id} re-processed and published as Job #{row.processed_job_id}."
    elif st == "duplicate":
        msg = f"Raw #{raw_id} matched existing listing (Job #{row.processed_job_id or 'duplicate'})."
    else:
        msg = f"Raw #{raw_id} finished as '{st}' ({row.rejection_reason or 'no detail'})."

    publish_admin_event(
        topic="pipeline",
        action="raw_retried",
        summary=msg,
        actor_id=admin.id,
        data={"raw_id": row.id, "processing_status": st, "processed_job_id": row.processed_job_id},
    )
    return AdminRawRetryResponse(
        id=row.id,
        processing_status=st,
        processed_job_id=row.processed_job_id,
        rejection_reason=row.rejection_reason,
        message=msg,
    )


@router.post("/raw-jobs/retry-batch", response_model=AdminRawBatchRetryResponse, status_code=status.HTTP_200_OK)
def retry_raw_scraped_jobs_batch(
    payload: AdminRawBatchRetryRequest,
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-45: Reset multiple selected (or status-filtered) raw staging rows to pending and re-run Stage 2–4 ETL."""
    target_rows = []
    if payload.raw_ids:
        unique_ids = list(dict.fromkeys(int(i) for i in payload.raw_ids if int(i) > 0))[:200]
        if unique_ids:
            target_rows = (
                db.query(RawScrapedJob)
                .filter(RawScrapedJob.id.in_(unique_ids))
                .order_by(RawScrapedJob.id.desc())
                .all()
            )
    elif payload.status_filter:
        statuses = (
            ["rejected", "failed", "pending"]
            if payload.status_filter == "all_retryable"
            else [payload.status_filter]
        )
        target_rows = (
            db.query(RawScrapedJob)
            .filter(RawScrapedJob.processing_status.in_(statuses))
            .order_by(RawScrapedJob.id.desc())
            .limit(payload.limit)
            .all()
        )
    else:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "error": {
                    "code": "BAD_REQUEST",
                    "message": "Provide either raw_ids or status_filter.",
                    "details": [],
                }
            },
        )

    if not target_rows:
        return AdminRawBatchRetryResponse(
            retried=0,
            processed=0,
            duplicates=0,
            rejected=0,
            failed=0,
            message="No matching raw rows found to retry.",
            results=[],
        )

    target_ids = [r.id for r in target_rows]
    for row in target_rows:
        row.processing_status = "pending"
        row.rejection_reason = None
        row.processed_at = None
    db.commit()

    from app.worker import SOURCES

    summary = process_pending(db, sources=SOURCES, limit=len(target_ids), raw_ids=target_ids)

    refreshed = (
        db.query(RawScrapedJob)
        .filter(RawScrapedJob.id.in_(target_ids))
        .order_by(RawScrapedJob.id.desc())
        .all()
    )
    items = [
        AdminRawRetryResponse(
            id=r.id,
            processing_status=r.processing_status,
            processed_job_id=r.processed_job_id,
            rejection_reason=r.rejection_reason,
            message=f"Raw #{r.id} -> {r.processing_status}",
        )
        for r in refreshed
    ]

    retried = len(refreshed)
    processed_n = int(summary.get("processed", 0))
    dup_n = int(summary.get("duplicates", 0))
    rej_n = int(summary.get("rejected", 0))
    fail_n = int(summary.get("failed", 0))
    msg = (
        f"Retried {retried} raw row(s): {processed_n} processed, "
        f"{dup_n} duplicate, {rej_n} rejected, {fail_n} failed."
    )

    publish_admin_event(
        topic="pipeline",
        action="raw_batch_retried",
        summary=msg,
        actor_id=admin.id,
        data={
            "retried": retried,
            "processed": processed_n,
            "duplicates": dup_n,
            "rejected": rej_n,
            "failed": fail_n,
        },
    )
    return AdminRawBatchRetryResponse(
        retried=retried,
        processed=processed_n,
        duplicates=dup_n,
        rejected=rej_n,
        failed=fail_n,
        message=msg,
        results=items,
    )


@router.delete("/scraper-schedule/sources", response_model=ScraperScheduleResponse, status_code=status.HTTP_200_OK)
def remove_custom_schedule_source(
    key: str = Query(..., min_length=1),
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """EP-42: Permanently remove a custom Telegram channel or website URL from the Auto-Scraper schedule."""
    removed = auto_scraper_scheduler.remove_custom_source(key)
    if not removed:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={"error": {"code": "NOT_FOUND", "message": f"Custom source '{key}' not found in schedule.", "details": []}},
        )
    snapshot = auto_scraper_scheduler.get_snapshot(db)
    publish_admin_event(
        topic="schedule",
        action="schedule_source_removed",
        summary=f"Removed custom source '{key}'",
        actor_id=admin.id,
        data={"key": key},
    )
    return ScraperScheduleResponse(**snapshot)


def _authenticate_admin_sse(request: Request, token: Optional[str], db: Session) -> User:
    """Authenticate SSE stream via `Authorization: Bearer` header or optional `?token=` query param."""
    raw_token = (token or "").strip()
    if not raw_token:
        auth_header = request.headers.get("authorization") or ""
        if auth_header.lower().startswith("bearer "):
            raw_token = auth_header[7:].strip()

    if not raw_token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"error": {"code": "UNAUTHORIZED", "message": "Missing admin Bearer token", "details": []}},
        )

    try:
        payload = jwt.decode(raw_token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        user_id_str = payload.get("sub")
        if user_id_str is None:
            raise ValueError("Missing subject")
        user_id = int(user_id_str)
    except (JWTError, ValueError):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"error": {"code": "UNAUTHORIZED", "message": "Invalid or expired token", "details": []}},
        )

    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"error": {"code": "UNAUTHORIZED", "message": "User not found", "details": []}},
        )
    if user.role != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail={"error": {"code": "FORBIDDEN", "message": "Admin privileges required", "details": []}},
        )
    return user


@router.get("/events", status_code=status.HTTP_200_OK)
async def stream_admin_events(
    request: Request,
    token: Optional[str] = Query(None),
    once: bool = Query(False),
):
    """
    EP-44: Real-time Server-Sent Events (`text/event-stream`) stream for the Admin Web Dashboard.
    Delivers `<100ms` push updates when jobs, raw queue items, users/profiles, skills,
    or auto-scraper schedules change anywhere in the backend.

    Uses a short-lived DB session solely for initial JWT/role verification so open SSE
    streams hold ZERO PostgreSQL pool connections.
    """
    db_dep = request.app.dependency_overrides.get(get_db, get_db)
    db_gen = db_dep()
    db = next(db_gen)
    try:
        admin = _authenticate_admin_sse(request, token, db)
        admin_id = admin.id
    finally:
        try:
            next(db_gen)
        except StopIteration:
            pass
        except Exception:
            try:
                db.close()
            except Exception:
                pass

    async def event_generator():
        sub = realtime_hub.subscribe()
        _, queue = sub
        try:
            yield format_sse(
                "connected",
                {
                    "type": "connected",
                    "admin_id": admin_id,
                    "subscribers": realtime_hub.subscriber_count,
                },
            )
            if once:
                return
            while True:
                if await request.is_disconnected():
                    break
                try:
                    event = await asyncio.wait_for(queue.get(), timeout=20.0)
                    yield format_sse("admin_event", event, event_id=event.get("id"))
                except asyncio.TimeoutError:
                    # Keepalive comment prevents proxy/Cloudflare idle disconnects
                    yield ": ping\n\n"
        except asyncio.CancelledError:
            return
        finally:
            realtime_hub.unsubscribe(sub)

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache, no-transform",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )
