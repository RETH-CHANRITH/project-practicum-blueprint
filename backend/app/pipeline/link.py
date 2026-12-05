"""
backend/app/pipeline/link.py
============================
Stage 3b (Link) — shared by all sources, READ-ONLY database lookups.

Enriches the plain `dict` of `job_listings` values produced by `normalize.py`
with:
  - `company_id` (read-only match against `companies` + `company_aliases`)
  - `company_needs_create` (flag for `save.py` to create inside the transaction)
  - `skill_ids` (read-only match against `skills` catalogue)
  - `job_category`, `job_subcategory`, `job_level`, `classification_confidence`,
    `classification_source`

Writes NOTHING to the database and NEVER names a source.
"""

from __future__ import annotations

import re
from typing import Any, Dict, List, Optional, Tuple
from sqlalchemy.orm import Session

from app.models.models import Company, CompanyAlias, Skill
from app.services.dedup_manager import normalize_company_name
from app.services.job_classifier import (
    canonicalize_experience_level,
    classify_job,
    normalize_work_arrangement,
)
from app.services.job_cleaner import (
    canonical_job_level,
    infer_category_fallback,
    infer_job_subcategory,
)


def lookup_company_readonly(db: Session, company_name: str) -> Tuple[Optional[int], Optional[str], bool]:
    """Read-only lookup against `companies` and `company_aliases`. Never writes.
    Returns `(company_id, canonical_company_name, needs_create)`.
    """
    norm_key = normalize_company_name(company_name or "")
    if not norm_key or (company_name or "").strip().lower() in {
        "cambodia hiring organization",
        "hiring organization",
    }:
        return None, None, False

    comp = db.query(Company).filter(Company.normalized_name == norm_key).first()
    if comp is not None:
        return comp.id, comp.name, False

    alias = db.query(CompanyAlias).filter(CompanyAlias.normalized_alias == norm_key).first()
    if alias is not None:
        canonical = db.query(Company).filter(Company.id == alias.company_id).first()
        return alias.company_id, (canonical.name if canonical is not None else None), False

    return None, None, True


def match_skill_ids_readonly(db: Session, title: str, description: str) -> List[int]:
    """Read-only scan of the `skills` catalogue against title + description."""
    raw_haystack = f"{title or ''} {description or ''}".lower()
    # Normalize common morphology variants (e.g. "RESTful API" -> "rest api")
    normalized_haystack = re.sub(r"\brestful\b", "rest", raw_haystack)
    haystack = f"{raw_haystack} {normalized_haystack}"
    matched: List[int] = []
    for sk in db.query(Skill).all():
        name_low = (sk.name or "").strip().lower()
        if not name_low:
            continue
        pattern = r"(?<![a-z0-9])" + re.escape(name_low) + r"(?![a-z0-9])"
        if re.search(pattern, haystack):
            matched.append(sk.id)
    return matched


def link(db: Session, values: Dict[str, Any]) -> Dict[str, Any]:
    """
    Read-only enrichment of a normalized `job_listings` values dict.
    Returns a new dict with `company_id`, `company_needs_create`, `skill_ids`,
    `job_category`, `job_subcategory`, `job_level`, and classification metadata.
    """
    enriched = dict(values)
    title = str(enriched.get("title") or "")
    description = str(enriched.get("description") or "")
    company = str(enriched.get("company") or "")
    work_arrangement = str(enriched.get("work_arrangement") or "on-site")
    job_type = str(enriched.get("job_type") or "full-time")

    classification = classify_job(
        title=title,
        description=description,
        company=company,
        existing_work_arrangement=work_arrangement,
    )
    final_work_arr = normalize_work_arrangement(
        raw_val=classification.get("work_arrangement"),
        default=work_arrangement,
    )
    experience_level = canonicalize_experience_level(
        level_raw=enriched.get("experience_level") or classification.get("job_level"),
        title=title,
        fallback="internship" if job_type == "internship" else "entry",
    )
    final_category = infer_category_fallback(
        classification.get("job_category"), title, description
    )
    final_subcategory = infer_job_subcategory(
        final_category, title, description, classification.get("job_subcategory")
    )
    final_job_level = canonical_job_level(
        classification.get("job_level"), experience_level, title
    )

    company_id, canonical_company_name, company_needs_create = lookup_company_readonly(db, company)
    skill_ids = match_skill_ids_readonly(db, title, description)

    if canonical_company_name:
        enriched["company"] = canonical_company_name[:150]

    enriched.update(
        {
            "company_id": company_id,
            "company_needs_create": company_needs_create,
            "skill_ids": skill_ids,
            "work_arrangement": final_work_arr,
            "experience_level": experience_level,
            "job_category": final_category,
            "job_subcategory": final_subcategory,
            "job_level": final_job_level,
            "classification_confidence": float(classification.get("classification_confidence", 0.7)),
            "classification_source": str(classification.get("classification_source", "rule")),
        }
    )
    return enriched
