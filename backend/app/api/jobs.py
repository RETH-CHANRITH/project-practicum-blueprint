from typing import Optional, List
from datetime import datetime
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session
from sqlalchemy import func, or_, case
from app.core.database import get_db
from app.models.models import JobListing, Skill, JobSkill
from app.schemas.schemas import (
    JobListResponse, JobItemResponse, JobDetailResponse,
    JobIngestRequest, JobIngestResponse
)
from app.services.dedup_manager import save_job_with_dedup
from app.services.bilingual_search import expand_bilingual_terms
from app.services.logo_resolver import resolve_company_logo_url
from app.services.job_classifier import (
    classify_job,
    canonicalize_experience_level,
    normalize_job_type,
    normalize_work_arrangement,
)
from app.pipeline.tools.text_rules import _normalize_location, _extract_location_hint

router = APIRouter(prefix="/jobs", tags=["Job Discovery"])

def format_job_item(job: JobListing) -> JobItemResponse:
    skill_names = [js.skill.name for js in job.skills if js.skill]
    rel_logo = job.company_rel.logo_url if job.company_rel else None
    rel_web = job.company_rel.website_url if job.company_rel else None
    logo_url = resolve_company_logo_url(
        job.company_logo_url,
        rel_logo,
        job.company_url,
        rel_web,
    )
    resolved_company_url = job.company_url or rel_web

    return JobItemResponse(
        id=job.id,
        source_id=job.source_id,
        company_id=job.company_id,
        title=job.title,
        raw_title=job.raw_title,
        company=job.company,
        location=job.location,
        normalized_location=job.normalized_location,
        experience_level=job.experience_level,
        job_type=job.job_type,
        openings=job.openings or 1,
        salary_min=float(job.salary_min) if job.salary_min is not None else None,
        salary_max=float(job.salary_max) if job.salary_max is not None else None,
        salary_currency=job.salary_currency,
        salary_period=job.salary_period or "monthly",
        is_negotiable=job.is_negotiable,
        work_arrangement=job.work_arrangement,
        job_category=job.job_category,
        job_subcategory=job.job_subcategory,
        job_level=job.job_level,
        classification_confidence=job.classification_confidence,
        classification_source=job.classification_source,
        company_logo_url=logo_url,
        company_url=resolved_company_url,
        application_url=job.application_url,
        apply_email=job.apply_email,
        apply_phone=job.apply_phone,
        apply_telegram=job.apply_telegram,
        status=job.status,
        source=job.source,
        source_url=job.source_url,
        source_post_id=job.source_post_id,
        posted_at=str(job.posted_at) if job.posted_at else None,
        deadline=str(job.deadline) if job.deadline else None,
        scraped_at=job.scraped_at,
        skills=skill_names
    )

@router.get("", response_model=JobListResponse)
def list_jobs(
    search: Optional[str] = Query(None, description="Search keyword in title, company, or description"),
    source: Optional[str] = Query(None, description="Filter by source name/portal"),
    source_id: Optional[int] = Query(None, description="Filter by master source ID"),
    experience_level: Optional[str] = Query(None, description="Filter: entry, junior, mid, senior"),
    job_category: Optional[str] = Query(None, description="Filter by job category (e.g. Information Technology)"),
    location: Optional[str] = Query(None, description="Filter by location (e.g. Phnom Penh)"),
    min_salary: Optional[float] = Query(None, description="Minimum expected salary"),
    since: Optional[str] = Query(None, description="Filter jobs created/seen since timestamp (ISO 8601 or YYYY-MM-DD)"),
    skip: int = Query(0, ge=0),
    limit: int = Query(20, ge=1, le=100),
    db: Session = Depends(get_db)
):
    """EP-07: Search and filter aggregated jobs with pagination (returns unique main jobs only)"""
    query = db.query(JobListing).filter(
        JobListing.is_active == True,
        JobListing.duplicate_of.is_(None)
    )

    if since:
        try:
            clean_since = since.strip().replace(" ", "+").replace("Z", "+00:00")
            since_dt = datetime.fromisoformat(clean_since)
            query = query.filter(JobListing.created_at >= since_dt)
        except Exception:
            pass

    if source_id is not None:
        query = query.filter(JobListing.source_id == source_id)

    if source:
        clean_source = source.strip()
        if clean_source.lower() == "telegram":
            query = query.filter(
                or_(
                    JobListing.source.ilike("%telegram%"),
                    JobListing.source.ilike("@%"),
                    JobListing.source_url.ilike("%t.me/%"),
                )
            )
        else:
            query = query.filter(JobListing.source.ilike(f"%{clean_source}%"))

    if search:
        cleaned_search = search.strip()
        expanded_terms = expand_bilingual_terms(cleaned_search)

        def _word_start_ilike(column, word: str):
            """Portable case-insensitive word-start match (PostgreSQL + SQLite).
            Prevents short queries like 'aba'/'ABA' matching 'database' or
            'ac'/'AC' matching 'contact'/'track'."""
            return or_(
                column.ilike(f"{word}%"),
                column.ilike(f"% {word}%"),
                column.ilike(f"%({word}%"),
                column.ilike(f"%-{word}%"),
                column.ilike(f"%/{word}%"),
            )

        search_clauses = []
        for raw_term in expanded_terms:
            is_short_ascii = raw_term.isascii() and len(raw_term) <= 3
            if is_short_ascii:
                search_clauses.extend([
                    _word_start_ilike(JobListing.title, raw_term),
                    _word_start_ilike(JobListing.company, raw_term),
                    _word_start_ilike(JobListing.job_category, raw_term),
                    _word_start_ilike(JobListing.job_subcategory, raw_term),
                    _word_start_ilike(JobListing.location, raw_term),
                    JobListing.skills.any(
                        JobSkill.skill.has(_word_start_ilike(Skill.name, raw_term))
                    ),
                ])
            else:
                term = f"%{raw_term}%"
                search_clauses.extend([
                    JobListing.title.ilike(term),
                    JobListing.company.ilike(term),
                    JobListing.description.ilike(term),
                    JobListing.job_category.ilike(term),
                    JobListing.job_subcategory.ilike(term),
                    JobListing.location.ilike(term),
                    JobListing.skills.any(JobSkill.skill.has(Skill.name.ilike(term))),
                ])
        if search_clauses:
            query = query.filter(or_(*search_clauses))

    if experience_level:
        exp_key = canonicalize_experience_level(experience_level.strip().lower(), fallback=experience_level.strip().lower())
        query = query.filter(func.lower(JobListing.experience_level) == exp_key)

    if job_category:
        query = query.filter(JobListing.job_category.ilike(f"%{job_category.strip()}%"))

    if location:
        loc_terms = expand_bilingual_terms(location)
        loc_clauses = []
        for lt in loc_terms:
            loc_pattern = f"%{lt}%"
            loc_clauses.append(JobListing.location.ilike(loc_pattern))
            loc_clauses.append(JobListing.normalized_location.ilike(loc_pattern))
            if lt.lower() == "remote":
                loc_clauses.append(JobListing.work_arrangement.ilike("%remote%"))
        query = query.filter(or_(*loc_clauses))

    if min_salary is not None:
        query = query.filter(
            or_(
                JobListing.salary_max >= min_salary,
                JobListing.is_negotiable == True
            )
        )

    total = query.count()
    if search and search.strip():
        q_clean = search.strip()
        relevance = case(
            (
                or_(
                    JobListing.company.ilike(f"{q_clean}%"),
                    JobListing.title.ilike(f"{q_clean}%"),
                ),
                0,
            ),
            (
                or_(
                    JobListing.company.ilike(f"% {q_clean}%"),
                    JobListing.title.ilike(f"% {q_clean}%"),
                ),
                1,
            ),
            else_=2,
        )
        jobs = (
            query.order_by(relevance.asc(), JobListing.created_at.desc())
            .offset(skip)
            .limit(limit)
            .all()
        )
    else:
        jobs = query.order_by(JobListing.created_at.desc()).offset(skip).limit(limit).all()

    items = [format_job_item(j) for j in jobs]
    return JobListResponse(total=total, jobs=items)

@router.get("/{id}", response_model=JobDetailResponse)
def get_job_detail(id: int, db: Session = Depends(get_db)):
    """EP-08: Get detailed job view with full requirements and external apply link"""
    job = db.query(JobListing).filter(JobListing.id == id, JobListing.is_active == True).first()
    if not job:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error": {
                    "code": "NOT_FOUND",
                    "message": f"Job listing with ID {id} not found",
                    "details": []
                }
            }
        )

    item = format_job_item(job)
    return JobDetailResponse(
        **item.model_dump(),
        description=job.description,
        created_at=job.created_at
    )


@router.post("/ingest", response_model=JobIngestResponse, status_code=status.HTTP_201_CREATED)
def ingest_job_endpoint(
    payload: JobIngestRequest,
    db: Session = Depends(get_db)
):
    """EP-26: Automated Job Ingestion Endpoint for n8n, crawlers, and external pipelines."""
    # 1. Automatic Multilingual Job Classification
    classification = classify_job(
        title=payload.title,
        description=payload.description or "",
        company=payload.company
    )

    # 2. Prepare structured and normalized dictionary
    raw_loc = payload.location or "Phnom Penh"
    loc_hint = _extract_location_hint(f"{raw_loc}\n{payload.description or ''}")
    norm_loc = _normalize_location(raw_loc.lower())
    if norm_loc == "Phnom Penh, Cambodia" and "phnom penh" not in raw_loc.lower() and loc_hint:
        norm_loc = _normalize_location(loc_hint.lower())
    clean_loc = norm_loc.replace(", Cambodia", "").strip() or raw_loc

    norm_job_type = normalize_job_type(payload.job_type, title=payload.title, text=payload.description or "")
    norm_work_arr = normalize_work_arrangement(
        payload.work_arrangement or classification.get("work_arrangement"),
        title=payload.title,
        text=payload.description or "",
        default="on-site",
    )
    norm_exp = canonicalize_experience_level(
        payload.experience_level or classification.get("job_level"),
        title=payload.title,
        fallback="internship" if norm_job_type == "internship" else "entry",
    )

    job_dict = {
        "title": payload.title,
        "company": payload.company,
        "location": clean_loc,
        "normalized_location": norm_loc,
        "description": payload.description or "",
        "source": payload.source or "Telegram",
        "source_url": payload.source_url or f"https://t.me/internshipscambodia/{payload.title.lower().replace(' ', '_')}",
        "salary_min": payload.salary_min,
        "salary_max": payload.salary_max,
        "salary_currency": payload.salary_currency or "USD",
        "is_negotiable": payload.is_negotiable,
        "job_type": norm_job_type,
        "experience_level": norm_exp,
        "work_arrangement": norm_work_arr,
        "apply_email": payload.apply_email,
        "apply_phone": payload.apply_phone,
        "apply_telegram": payload.apply_telegram,
        "skills": payload.skills,
        "job_category": classification.get("job_category", "Information Technology"),
        "job_subcategory": classification.get("job_subcategory", "General"),
        "job_level": classification.get("job_level", "Junior"),
        "classification_confidence": classification.get("classification_confidence", 0.9),
        "classification_source": classification.get("classification_source", "rule")
    }

    # 3. Save with 3-tier Deduplication and 3NF Company Resolution
    target_job, is_new_record, duplicate_of_id = save_job_with_dedup(db=db, job_data=job_dict)
    db.commit()
    db.refresh(target_job)

    is_dup = (duplicate_of_id is not None) or (not is_new_record)
    dup_id = duplicate_of_id or (target_job.id if not is_new_record else None)

    if duplicate_of_id is not None:
        status_str = "merged_duplicate"
    elif not is_new_record:
        status_str = "existing_duplicate"
    else:
        status_str = "created"

    return JobIngestResponse(
        job_id=target_job.id,
        title=target_job.title,
        company=target_job.company,
        canonical_company_id=target_job.company_id,
        is_duplicate=is_dup,
        duplicate_of=dup_id,
        job_category=target_job.job_category or classification.get("job_category", "Information Technology"),
        job_subcategory=target_job.job_subcategory or classification.get("job_subcategory", "General"),
        job_level=target_job.job_level or classification.get("job_level", "Junior"),
        status=status_str
    )
