from typing import List, Optional
from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session
from sqlalchemy import or_, func, case

from app.core.database import get_db
from app.models.models import Company, CompanyAlias, JobListing
from app.schemas.schemas import (
    CompanyResponse,
    CompanyDetailResponse,
    CompanyAliasResponse,
    CompanyResolveRequest,
    CompanyResolveResponse,
    JobItemResponse
)
from app.services.bilingual_search import expand_company_terms
from app.services.company_resolver import resolve_company, normalize_company_name
from app.services.job_cleaner import clean_company_name

router = APIRouter(prefix="/companies", tags=["Companies"])


@router.get("", response_model=List[CompanyResponse])
def list_companies(
    q: Optional[str] = Query(None, description="Search company name or keyword"),
    industry: Optional[str] = Query(None, description="Filter by industry"),
    is_verified: Optional[bool] = Query(None, description="Filter verified employers"),
    limit: int = Query(20, ge=1, le=100),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db)
):
    """List canonical hiring companies with active job counts."""
    query = db.query(Company)

    if q and q.strip():
        clean_q = q.strip()
        expanded = expand_company_terms(clean_q)
        company_clauses = []
        for term in expanded:
            norm_term = normalize_company_name(term)
            is_short = term.isascii() and len(term) <= 3
            if is_short:
                company_clauses.extend([
                    Company.name.ilike(f"{term}%"),
                    Company.name.ilike(f"% {term}%"),
                    Company.name.ilike(f"%({term}%"),
                    Company.normalized_name.ilike(f"{norm_term}%"),
                    Company.normalized_name.ilike(f"% {norm_term}%"),
                    Company.aliases.any(CompanyAlias.alias_name.ilike(f"{term}%")),
                    Company.aliases.any(CompanyAlias.alias_name.ilike(f"% {term}%")),
                ])
            else:
                company_clauses.extend([
                    Company.name.ilike(f"%{term}%"),
                    Company.normalized_name.ilike(f"%{norm_term}%"),
                    Company.slug.ilike(f"%{norm_term}%"),
                    Company.aliases.any(CompanyAlias.alias_name.ilike(f"%{term}%")),
                ])
        if company_clauses:
            query = query.filter(or_(*company_clauses))

    if industry:
        query = query.filter(Company.industry.ilike(f"%{industry.strip()}%"))

    if is_verified is not None:
        query = query.filter(Company.is_verified == is_verified)

    if q and q.strip():
        clean_q = q.strip()
        relevance = case(
            (Company.name.ilike(f"{clean_q}%"), 0),
            (Company.name.ilike(f"% {clean_q}%"), 1),
            else_=2,
        )
        companies = (
            query.order_by(relevance.asc(), Company.name.asc())
            .offset(offset)
            .limit(limit)
            .all()
        )
    else:
        companies = query.order_by(Company.name.asc()).offset(offset).limit(limit).all()

    # Enrich with active job counts
    result = []
    for c in companies:
        count = db.query(func.count(JobListing.id)).filter(
            JobListing.company_id == c.id,
            JobListing.is_active == True,
            JobListing.duplicate_of.is_(None)
        ).scalar() or 0
        c_dict = CompanyResponse.model_validate(c)
        c_dict.active_jobs_count = count
        result.append(c_dict)

    return result


@router.get("/{id}", response_model=CompanyDetailResponse)
def get_company(id: int, db: Session = Depends(get_db)):
    """Retrieve full company profile with aliases and active job count."""
    company = db.query(Company).filter(Company.id == id).first()
    if not company:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error": {
                    "code": "COMPANY_NOT_FOUND",
                    "message": f"Company with ID {id} not found",
                    "details": []
                }
            }
        )

    count = db.query(func.count(JobListing.id)).filter(
        JobListing.company_id == company.id,
        JobListing.is_active == True,
        JobListing.duplicate_of.is_(None)
    ).scalar() or 0

    response = CompanyDetailResponse.model_validate(company)
    response.active_jobs_count = count
    return response


@router.get("/{id}/jobs", response_model=List[JobItemResponse])
def get_company_jobs(
    id: int,
    limit: int = Query(20, ge=1, le=100),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db)
):
    """Retrieve active canonical job listings published by a specific company."""
    company = db.query(Company).filter(Company.id == id).first()
    if not company:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error": {
                    "code": "COMPANY_NOT_FOUND",
                    "message": f"Company with ID {id} not found",
                    "details": []
                }
            }
        )

    jobs = db.query(JobListing).filter(
        JobListing.company_id == company.id,
        JobListing.is_active == True,
        JobListing.duplicate_of.is_(None)
    ).order_by(JobListing.posted_at.desc()).offset(offset).limit(limit).all()

    from app.api.jobs import format_job_item
    return [format_job_item(j) for j in jobs]


@router.post("/resolve", response_model=CompanyResolveResponse)
def resolve_company_name_endpoint(
    payload: CompanyResolveRequest,
    db: Session = Depends(get_db)
):
    """Utility endpoint to test and execute 4-tier company entity resolution."""
    raw = (payload.raw_name or payload.company or payload.name or "ABA Bank (Cambodia) Plc.").strip()
    norm = normalize_company_name(clean_company_name(raw))

    comp, is_new = resolve_company(
        db=db,
        raw_company_name=raw,
        source_id=payload.source_id,
        auto_create=True
    )
    db.commit()

    if comp:
        comp_resp = CompanyResponse.model_validate(comp)
        return CompanyResolveResponse(
            raw_name=raw,
            normalized_name=comp.normalized_name or norm,
            resolved=True,
            is_new=is_new,
            company=comp_resp
        )
    else:
        return CompanyResolveResponse(
            raw_name=raw,
            normalized_name=norm,
            resolved=False,
            is_new=False,
            company=None
        )
