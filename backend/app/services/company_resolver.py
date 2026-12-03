"""Company Resolution Service

Implements 4-tier Company Entity Resolution (3NF) for JobMatch Cambodia:
  1. Text Normalization & Corporate Suffix Stripping
  2. Exact Canonical Match (normalized_name)
  3. Verified Alias Lookup (company_aliases)
  4. Controlled Fuzzy Candidate Detection / Canonical Ingestion
"""
import re
from typing import Optional, Tuple
from sqlalchemy.orm import Session
from rapidfuzz import fuzz

from app.models.models import Company, CompanyAlias
from app.services.dedup_manager import normalize_company_name
from app.services.job_cleaner import clean_company_name


_GARBAGE_COMPANY_RE = re.compile(
    r'\(\s*function\s*\(|window\.__cf|contentDocument|createElement\s*\(|<script|</script>',
    re.IGNORECASE,
)


def _is_garbage_company_string(name: str) -> bool:
    return bool(_GARBAGE_COMPANY_RE.search(name or ""))


def generate_company_slug(name: str) -> str:
    """Generate a clean, URL-safe slug bounded to DB column width."""
    slug = name.lower()
    slug = re.sub(r"[^\w\s-]", "", slug)
    slug = re.sub(r"[\s_-]+", "-", slug).strip("-")
    return (slug or "company")[:200]


def resolve_company(
    db: Session,
    raw_company_name: str,
    source_id: Optional[int] = None,
    logo_url: Optional[str] = None,
    website_url: Optional[str] = None,
    auto_create: bool = True
) -> Tuple[Optional[Company], bool]:
    """
    Resolve an incoming raw company name string into a canonical Company entity.
    Returns: (Company, is_newly_created)
    """
    if not raw_company_name or not raw_company_name.strip() or _is_garbage_company_string(raw_company_name):
        return None, False

    clean_name = clean_company_name(raw_company_name)[:195]
    norm_name = normalize_company_name(clean_name)[:195]
    if not norm_name or len(norm_name) < 2:
        return None, False

    # Tier 1: Exact Match on Canonical normalized_name
    canonical = db.query(Company).filter(Company.normalized_name == norm_name).first()
    if canonical:
        # Enrich missing logo or website
        if not canonical.logo_url and logo_url:
            canonical.logo_url = logo_url
        if not canonical.website_url and website_url:
            canonical.website_url = website_url
        return canonical, False

    # Tier 2: Match on Verified Company Alias
    alias_match = db.query(CompanyAlias).filter(
        CompanyAlias.normalized_alias == norm_name
    ).first()
    if alias_match and alias_match.company:
        return alias_match.company, False

    # Tier 3: Controlled Fuzzy Match against canonical companies
    all_companies = db.query(Company).all()
    for comp in all_companies:
        score = fuzz.token_sort_ratio(comp.normalized_name, norm_name)
        if score >= 95:  # High confidence match
            return comp, False

    # Tier 4: Create New Canonical Company Record
    if not auto_create:
        return None, False

    # Generate unique slug bounded cleanly within VARCHAR(220)
    base_slug = generate_company_slug(norm_name)[:200]
    slug = base_slug
    counter = 1
    while db.query(Company).filter(Company.slug == slug).first():
        suffix = f"-{counter}"
        slug = f"{base_slug[:220 - len(suffix)]}{suffix}"
        counter += 1

    display_name = clean_name
    # Strip obvious noise emoji or prefixes and enforce VARCHAR(200) limit
    display_name = re.sub(r"^[🔥⚡📢\s]+", "", display_name).strip()[:195] or "Hiring Organization"

    new_company = Company(
        name=display_name,
        normalized_name=norm_name[:195],
        slug=slug[:220],
        logo_url=logo_url,
        website_url=website_url,
        is_verified=False,
        verification_status="unverified"
    )
    db.add(new_company)
    db.flush()  # Flush to get new_company.id

    # If raw name differed significantly from display name, register as observed alias
    if source_id and clean_name.lower() != display_name.lower():
        alias_record = CompanyAlias(
            company_id=new_company.id,
            source_id=source_id,
            alias_name=clean_name[:195],
            normalized_alias=norm_name[:195],
            is_verified=False
        )
        db.add(alias_record)

    return new_company, True

