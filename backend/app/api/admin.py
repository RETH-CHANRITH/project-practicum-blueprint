from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.api.deps import get_current_admin_user
from app.models.models import User, JobListing, Skill
from app.schemas.schemas import ScrapeResponse, ScrapeRequest, AdminStatsResponse
from app.services.scraper import scrape_and_ingest_telegram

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

    from app.services.scheduler import get_scheduler_status
    sched = get_scheduler_status()

    return AdminStatsResponse(
        total_candidates=total_candidates,
        total_jobs=total_jobs,
        total_skills=total_skills,
        active_sources=sources,
        jobs_by_source=jobs_by_source,
        telegram_channels=sorted(list(telegram_channels)),
        auto_scraper_status=sched["current_status"],
        last_scraped_at=sched["last_scraped_at"],
        next_scrape_in_minutes=60
    )

from app.services.importer import import_from_json_file
from app.services.scraper import (
    scrape_all_active_sources,
    scrape_and_ingest_bongthom,
    scrape_and_ingest_linkedin,
    scrape_and_ingest_telegram,
    scrape_and_ingest_web_portal,
    scrape_and_ingest_web_url,
)
import os

@router.post("/scrape", response_model=ScrapeResponse, status_code=status.HTTP_200_OK)
def trigger_scrape(
    request: ScrapeRequest = ScrapeRequest(),
    admin: User = Depends(get_current_admin_user),
    db: Session = Depends(get_db)
):
    """
    EP-13: Trigger live data ingestion from specified sources:
    - Public LinkedIn Cambodia ('linkedin', 'linkedin:developer', or LinkedIn search URL)
    - Web job URL (e.g. https://www.bongthom.com/job/123 or public LinkedIn job view URL)
    - Telegram channel / URL (e.g. 'internshipscambodia', '@channel', 'https://t.me/s/...')
    - Historical dataset ('khmer24', 'bongthom', 'jobnet', 'cambojob', etc.)
    Admin privileges required.
    """
    src_clean = request.source.strip()
    src_lower = src_clean.lower()
    poc_dir = "/Users/microstore/Documents/RUPP_YEAR_4/PP/POC"

    # 0. Multi-source orchestrator: 'all' runs every active source (Telegram + Web Portals + LinkedIn)
    if src_lower == "all":
        all_res = scrape_all_active_sources(db)
        return ScrapeResponse(
            status=all_res.get("status", "success"),
            source="All Active Sources",
            new_jobs_added=all_res.get("new_jobs_added", 0),
            duplicates_skipped=all_res.get("duplicates_skipped", 0),
            total_jobs=all_res.get("total_jobs", db.query(JobListing).count()),
            channel=None,
            message=all_res.get("message"),
        )

    # 0b. Live BongThom portal crawl
    if src_lower == "bongthom":
        bt_res = scrape_and_ingest_bongthom(db)
        return ScrapeResponse(
            status=bt_res.get("status", "success"),
            source="BongThom",
            new_jobs_added=bt_res.get("new_jobs_added", 0),
            duplicates_skipped=bt_res.get("duplicates_skipped", 0),
            total_jobs=bt_res.get("total_jobs", db.query(JobListing).count()),
            channel=None,
            message=f"BongThom live crawl: {bt_res.get('new_jobs_added', 0)} added, {bt_res.get('duplicates_skipped', 0)} skipped.",
        )

    # 1. Public LinkedIn Cambodia guest scraper ('linkedin', 'linkedin:<keywords>', or search URL)
    if (
        src_lower == "linkedin"
        or src_lower.startswith("linkedin:")
        or "linkedin.com/jobs/search" in src_lower
    ):
        keywords = None
        search_url = None
        if src_lower.startswith("linkedin:"):
            keywords = src_clean.split(":", 1)[1].strip() or None
        elif "linkedin.com/jobs/search" in src_lower:
            search_url = src_clean

        li_res = scrape_and_ingest_linkedin(
            db=db,
            keywords=keywords,
            search_url=search_url,
            dry_run=request.dry_run,
        )
        return ScrapeResponse(
            status=li_res.get("status", "success"),
            source="LinkedIn",
            new_jobs_added=li_res.get("new_jobs_added", 0),
            duplicates_skipped=li_res.get("duplicates_skipped", 0),
            total_jobs=li_res.get("total_jobs", db.query(JobListing).count()),
            channel=None,
            saved_job=li_res.get("job"),
            message=li_res.get("message"),
        )

    # 2. Direct Web Scraping: Supports ANY public job URL or listing/careers portal URL
    if (src_lower.startswith("http://") or src_lower.startswith("https://")) and "t.me" not in src_lower:
        try:
            url_path = src_lower.split("?", 1)[0].rstrip("/")
            is_portal_list = (
                url_path.endswith(("/jobs", "/careers", "/vacancies", ".com", ".com.kh", ".org", ".org.kh"))
                or "/jobs/search" in url_path
            )
            web_res = (
                scrape_and_ingest_web_portal(db=db, portal_url=src_clean)
                if is_portal_list
                else scrape_and_ingest_web_url(db=db, web_url=src_clean)
            )
        except Exception as exc:
            return ScrapeResponse(
                status="error",
                source="Web",
                new_jobs_added=0,
                duplicates_skipped=0,
                total_jobs=db.query(JobListing).count(),
                channel=None,
                message=f"Could not fetch URL cleanly: {exc}",
            )
        return ScrapeResponse(
            status=web_res.get("status", "success"),
            source=web_res.get("source", "Web"),
            new_jobs_added=web_res.get("new_jobs_added", 0),
            duplicates_skipped=web_res.get("duplicates_skipped", 0),
            total_jobs=web_res.get("total_jobs", db.query(JobListing).count()),
            channel=None,
            saved_job=web_res.get("job"),
            message=web_res.get("message"),
        )

    # 2. Local POC dataset imports (if file exists)
    source_files = {
        "khmer24": "Khmer24_com.json",
        "bongthom": "BongThom_com.json",
        "jobnet": "JobNet_com_kh.json",
        "cambojob": "cambojob_com.json",
        "workingna": "workingna_com.json",
        "aseanworks": "AseanWorks_com.json",
        "forval": "forval_com.json",
        "pphr": "pphr_com.json",
        "all": "jobs_all.json",
    }

    matched_key = None
    for key in source_files:
        if key == src_lower or f"{key}.com" in src_lower:
            matched_key = key
            break

    if matched_key:
        filepath = os.path.join(poc_dir, source_files[matched_key])
        if os.path.exists(filepath):
            res = import_from_json_file(db, filepath, dry_run=request.dry_run)
            total_jobs = db.query(JobListing).count()
            return ScrapeResponse(
                status="completed" if not request.dry_run else "dry_run",
                source=matched_key.capitalize(),
                new_jobs_added=res["inserted"],
                duplicates_skipped=res["updated"],
                total_jobs=total_jobs,
                channel=None
            )
        return ScrapeResponse(
            status="unavailable",
            source=matched_key.capitalize(),
            new_jobs_added=0,
            duplicates_skipped=0,
            total_jobs=db.query(JobListing).count(),
            channel=None,
            message=f"Local dataset file {source_files[matched_key]} not found; provide a live job URL or Telegram channel instead.",
        )

    # 3. Default to live Telegram scraping
    tg_result = scrape_and_ingest_telegram(db=db, channel_or_url=src_clean)
    return ScrapeResponse(
        status=tg_result.get("status", "success"),
        source="Telegram",
        new_jobs_added=tg_result.get("new_jobs_added", 0),
        duplicates_skipped=tg_result.get("duplicates_skipped", 0),
        total_jobs=tg_result.get("total_jobs", db.query(JobListing).count()),
        channel=tg_result.get("channel")
    )
