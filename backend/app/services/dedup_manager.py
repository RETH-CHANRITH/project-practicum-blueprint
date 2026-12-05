"""
backend/app/services/dedup_manager.py
=====================================
Enterprise Cross-Source Duplicate Handling & Job Merge Pipeline.

Implements order-independent deduplication across Telegram and Web job sources:
- 3-tier matching:
    1. Exact SHA-256 dedup_hash
    2. Same apply contact (email/phone/telegram) + title similarity >= 80
    3. Same company + title similarity >= 90 (rapidfuzz) posted within last 30 days
- Order-independent field merging:
    - Fill only empty fields in the main job (salary, logo, contacts, deadline)
    - posted_at = earliest date
    - description = longer text
    - duplicate row saved with duplicate_of = main.id
- Always updates last_seen_at
"""

import hashlib
import re
from datetime import datetime, date, timedelta, timezone
from typing import Dict, Any, Optional, Tuple, List
from sqlalchemy.orm import Session
from sqlalchemy import func, or_
from rapidfuzz import fuzz

from app.models.models import JobListing, Skill, JobSkill
from app.services.job_cleaner import (
    canonical_job_level,
    clean_company_name,
    clean_job_title,
    clean_location,
    extract_canonical_skill_names,
    infer_category_fallback,
    infer_job_subcategory,
)

SOURCE_PRIORITY = {
    "website": 2,
    "web": 2,
    "bongthom": 2,
    "jobnet": 2,
    "cambojob": 2,
    "khmer24": 2,
    "linkedin": 2,
    "telegram": 1,
}


_KHMER_DIGITS_TRANS = str.maketrans("០១២៣៤៥៦៧៨៩", "0123456789")


def normalize_phone_digits(phone: Optional[str]) -> str:
    """Canonicalize Cambodian phone numbers (ASCII or Khmer digits) so '+855 717 831 800' and '០៧១៧ ៨៣១ ៨០០' match."""
    translated = (phone or "").translate(_KHMER_DIGITS_TRANS)
    digits = re.sub(r"\D", "", translated)
    if digits.startswith("855") and len(digits) >= 10:
        digits = "0" + digits[3:].lstrip("0")
    return digits


GENERIC_APP_URL_HOSTS = {
    "internship-hub-cambodia-social-platforms.ai.studio",
    "maps.app.goo.gl",
    "goo.gl",
    "maps.google.com",
}


def extract_specific_job_url_key(url: Optional[str]) -> Optional[str]:
    """Extract canonical host+path for specific job detail URLs (e.g. cambojob.com/jobs/jobs-show-22531-.htm)."""
    if not url or not isinstance(url, str):
        return None
    u = url.strip()
    if not u.startswith(("http://", "https://")) or "t.me/" in u.lower():
        return None
    u_no_qs = u.split("?")[0].split("#")[0].rstrip("/")
    without_scheme = re.sub(r"^https?://(?:www\.)?", "", u_no_qs, flags=re.IGNORECASE)
    parts = without_scheme.split("/", 1)
    if len(parts) < 2 or not parts[1]:
        return None
    host = parts[0].lower()
    path = parts[1].lower()
    if host in GENERIC_APP_URL_HOSTS:
        return None
    if not any(seg in path for seg in ("jobs-show", "/jobs/", "/job/", "/careers/", "/view/", "job=", "pipp-en")):
        if path.count("/") < 1 or len(path) < 12:
            return None
    return f"{host}/{path}"


def has_matching_description_fingerprint(desc_a: Optional[str], desc_b: Optional[str]) -> bool:
    """True if two job texts represent substantially the same posting announcement."""
    a = re.sub(r"\s+", " ", (desc_a or "").strip().lower())
    b = re.sub(r"\s+", " ", (desc_b or "").strip().lower())
    if len(a) < 80 or len(b) < 80:
        return False
    return fuzz.ratio(a[:350], b[:350]) >= 94


def normalize_text_for_matching(text: Optional[str]) -> str:
    """Lowercase, trim, collapse whitespace, and strip common noise words and emojis."""
    if not text:
        return ""
    # Strip emojis and punctuation noise
    s = re.sub(r'[\[\]\(\)‼️🔴🟢🟡⚡💼📢📣🔔⭐🌟✨🎯💡🚀!]', ' ', str(text))
    # Strip common recruitment prefix noise
    s = re.sub(r'^\s*(?:urgent|hiring|immediate|announcement|we\s+are\s+(?:looking\s+for|hiring)|vacancy|hot\s*job)\s*[:\-–\s]*', '', s, flags=re.IGNORECASE)
    # Strip site name suffixes (e.g. " - BongThom", " | JobNet")
    s = re.sub(r'\s*[-|–]\s*(?:BongThom|JobNet|CamboJob|Khmer24|Telegram|Careers|Jobs).*$', '', s, flags=re.IGNORECASE)
    # Standardize common cross-industry job abbreviations
    # Pattern: match abbreviation + optional dot (including trailing dot before space/end)
    s = re.sub(r'\bdevs?\b', 'developer', s, flags=re.IGNORECASE)
    s = re.sub(r'\bsr\.?(?=\s|$)', 'senior', s, flags=re.IGNORECASE)
    s = re.sub(r'\bjr\.?(?=\s|$)', 'junior', s, flags=re.IGNORECASE)
    s = re.sub(r'\beng\.?(?=\s|$)', 'engineer', s, flags=re.IGNORECASE)
    s = re.sub(r'\bmgr\.?(?=\s|$)', 'manager', s, flags=re.IGNORECASE)
    s = re.sub(r'\bacct\.?(?=\s|$)|\bacctng\b', 'accountant', s, flags=re.IGNORECASE)
    s = re.sub(r'\basst\.?(?=\s|$)', 'assistant', s, flags=re.IGNORECASE)
    s = re.sub(r'\bexec\.?(?=\s|$)', 'executive', s, flags=re.IGNORECASE)
    s = re.sub(r'\badmin\.?(?=\s|$)', 'administrator', s, flags=re.IGNORECASE)
    s = re.sub(r'\btech\.?(?=\s|$)', 'technician', s, flags=re.IGNORECASE)
    s = re.sub(r'\brep\.?(?=\s|$)', 'representative', s, flags=re.IGNORECASE)
    # Strip any stray dots left behind after abbreviation expansion
    s = re.sub(r'(?<=\w)\.(?=\s|$)', '', s)

    # Standardize Khmer job title equivalents for cross-language matching
    s = re.sub(r'អ្នកហាត់ការ|កម្មសិក្សាការី|កម្មសិក្សា', ' intern ', s)
    s = re.sub(r'គ្រូបង្រៀន|សាស្ត្រាចារ្យ', ' teacher ', s)
    s = re.sub(r'គណនេយ្យករ|គណនេយ្យ', ' accountant ', s)
    s = re.sub(r'វិស្វករ', ' engineer ', s)
    s = re.sub(r'អ្នកលក់|បុគ្គលិកលក់', ' sales ', s)
    s = re.sub(r'អ្នកគ្រប់គ្រង|ប្រធានផ្នែក', ' manager ', s)
    s = re.sub(r'វេជ្ជបណ្ឌិត|គ្រូពេទ្យ|គិលានុបដ្ឋាយិកា', ' nurse ', s)
    s = re.sub(r'បុគ្គលិកការិយាល័យ', ' office clerk ', s)

    # Collapse duplicate adjacent/bilingual repeated tokens (e.g. 'office clerk office clerk' -> 'office clerk')
    tokens = re.sub(r'\s+', ' ', s).strip().lower().split()
    deduped_tokens = list(dict.fromkeys(tokens))
    return " ".join(deduped_tokens)


def normalize_company_name(comp: Optional[str]) -> str:
    """Strip business suffixes, country qualifiers, and recruitment phrases from company name."""
    if not comp:
        return ""
    c = normalize_text_for_matching(comp)
    c = re.sub(r'\s*(?:is\s+seeking|is\s+looking\s+for|looking\s+for|needs|is\s+hiring|company:|employer:).*$', '', c, flags=re.IGNORECASE)
    # Strip country qualifiers like (cambodia) or cambodia
    c = re.sub(r'\b(?:cambodia|khmer)\b', '', c, flags=re.IGNORECASE)
    # Strip corporate legal suffixes, preserving brand words like Bank/Group/Cement
    c = re.sub(r'\b(?:co\.?,?\s*ltd|plc|inc\.|corp\.?|llc|ltd)\b', '', c, flags=re.IGNORECASE)
    # Clean up trailing/embedded punctuation
    c = re.sub(r'[\.,\-_/]', ' ', c)
    c = re.sub(r'\s+', ' ', c).strip()
    return c


def compute_dedup_hash(title: str, company: str, location: str) -> str:
    """
    SHA-256 of normalized title|company|location.
    Never hash an empty string.
    """
    t = normalize_text_for_matching(title)
    c = normalize_company_name(company)
    l = normalize_text_for_matching(re.sub(r',?\s*cambodia', '', (location or '').lower()))
    
    key = f"{t}|{c}|{l}"
    if not key.replace("|", "").strip():
        # Fallback to avoid hashing empty
        key = f"{title.strip().lower()}|{company.strip().lower()}|{location.strip().lower()}"
    return hashlib.sha256(key.encode("utf-8")).hexdigest()[:64]


GENERIC_COMPANIES = {
    "cambodia hiring organization", "hiring organization", "confidential",
    "unknown", "unknown company", "general staff", ""
}
GENERIC_TITLES = {"general staff", "job vacancy", "untitled job", ""}

ROLE_MODIFIER_GROUPS = [
    {"personal", "operations", "executive", "administrative", "admin", "sales", "marketing", "finance", "accounting", "legal", "hr"},
    {"frontend", "backend", "fullstack", "mobile", "ios", "android", "devops", "qa", "data", "security"},
    {"junior", "senior", "lead", "manager", "director", "intern", "internship", "trainee"},
    {"english", "chinese", "japanese", "korean", "khmer", "french", "thai", "vietnamese"},
]


def _has_conflicting_role_modifier(norm_a: str, norm_b: str) -> bool:
    """
    Prevent false duplicate merges between two genuinely distinct positions posted by the same company/HR
    (e.g. 'Personal Assistant' vs 'Operations Assistant', or 'Frontend' vs 'Backend').
    """
    tokens_a = set(re.findall(r'[a-z]+', norm_a.lower()))
    tokens_b = set(re.findall(r'[a-z]+', norm_b.lower()))
    if not tokens_a or not tokens_b or tokens_a == tokens_b:
        return False
    for group in ROLE_MODIFIER_GROUPS:
        in_a = tokens_a & group
        in_b = tokens_b & group
        if in_a != in_b and (in_a or in_b):
            return True
    return False


def find_matching_main_job(
    db: Session,
    title: str,
    company: str,
    location: str,
    dedup_hash: str,
    apply_email: Optional[str] = None,
    apply_phone: Optional[str] = None,
    apply_telegram: Optional[str] = None,
    posted_at: Optional[date] = None,
    description: Optional[str] = None,
    application_url: Optional[str] = None,
) -> Optional[JobListing]:
    """
    Look for an existing main job (duplicate_of IS NULL and is_active = True),
    in strict order:
      1. Same dedup_hash (for generic fallbacks, require matching description fingerprint too)
      2. Same contact (email / normalized phone / @telegram) or specific job detail URL AND title similarity >= 80
      3. Same company AND title similarity >= 94 (rapidfuzz), posted within last 30 days
    """
    norm_title = normalize_text_for_matching(title)
    norm_comp = normalize_company_name(company)
    is_generic_pair = norm_title in GENERIC_TITLES and norm_comp in GENERIC_COMPANIES
    # Generic company with a specific title: two anonymous employers can post the same job title
    # (e.g. "Sales Executive") independently. Require contact match or description fingerprint
    # before merging on hash alone.
    is_generic_company = norm_comp in GENERIC_COMPANIES

    # 1. Exact dedup_hash match (main job only; generic fallback pairs require matching posting text)
    hash_candidates = db.query(JobListing).filter(
        JobListing.duplicate_of.is_(None),
        JobListing.is_active == True,
        JobListing.dedup_hash == dedup_hash
    ).all()
    if not is_generic_company:
        # Specific company: same hash → definite duplicate
        if hash_candidates:
            return hash_candidates[0]
    else:
        # Generic company (e.g. "Cambodia Hiring Organization"): need description fingerprint
        if description:
            for cand in hash_candidates:
                if has_matching_description_fingerprint(cand.description, description):
                    return cand

    # 2. Same contact (email, normalized phone, case-insensitive telegram) or specific job URL + title >= 80
    contact_candidates: List[JobListing] = []
    seen_cand_ids = set()

    def _add_candidate(row: JobListing) -> None:
        if row.id not in seen_cand_ids:
            seen_cand_ids.add(row.id)
            contact_candidates.append(row)

    if apply_email and len(apply_email.strip()) > 4:
        for r in db.query(JobListing).filter(
            JobListing.duplicate_of.is_(None),
            JobListing.is_active == True,
            func.lower(JobListing.apply_email) == apply_email.strip().lower(),
        ).all():
            _add_candidate(r)

    norm_phone = normalize_phone_digits(apply_phone)
    if norm_phone and len(norm_phone) >= 7:
        for r in db.query(JobListing).filter(
            JobListing.duplicate_of.is_(None),
            JobListing.is_active == True,
            JobListing.apply_phone.isnot(None),
        ).all():
            if normalize_phone_digits(r.apply_phone) == norm_phone:
                _add_candidate(r)

    if apply_telegram and len(apply_telegram.strip()) > 3:
        for r in db.query(JobListing).filter(
            JobListing.duplicate_of.is_(None),
            JobListing.is_active == True,
            func.lower(JobListing.apply_telegram) == apply_telegram.strip().lower(),
        ).all():
            _add_candidate(r)

    app_url_key = extract_specific_job_url_key(application_url)
    if app_url_key:
        for r in db.query(JobListing).filter(
            JobListing.duplicate_of.is_(None),
            JobListing.is_active == True,
            JobListing.application_url.isnot(None),
        ).all():
            if extract_specific_job_url_key(r.application_url) == app_url_key:
                _add_candidate(r)

    for cand in contact_candidates:
        cand_comp_norm = normalize_company_name(cand.company)
        # Never merge across two clearly different known companies on Tier 2 alone
        if (
            norm_comp
            and cand_comp_norm
            and norm_comp not in GENERIC_COMPANIES
            and cand_comp_norm not in GENERIC_COMPANIES
            and fuzz.token_sort_ratio(cand_comp_norm, norm_comp) < 80
        ):
            continue

        cand_title_norm = normalize_text_for_matching(cand.title)
        if _has_conflicting_role_modifier(cand_title_norm, norm_title):
            continue

        # Two generic 'General Staff' titles from same HR contact still require same job URL or text similarity
        same_url = bool(app_url_key and extract_specific_job_url_key(cand.application_url) == app_url_key)
        if norm_title in GENERIC_TITLES and cand_title_norm in GENERIC_TITLES:
            if not same_url and description and cand.description and not has_matching_description_fingerprint(cand.description, description):
                continue

        ratio = fuzz.token_sort_ratio(cand_title_norm, norm_title)
        if same_url:
            ratio = max(ratio, fuzz.token_set_ratio(cand_title_norm, norm_title))
        if ratio >= 80:
            return cand

    # 3. Same company + title similarity >= 94% (posted within 30 days of incoming posted_at)
    if norm_comp and len(norm_comp) >= 3 and norm_comp not in GENERIC_COMPANIES:
        # Use incoming posted_at as reference; fall back to today for live scrapes
        ref_date = posted_at if posted_at else date.today()
        window_start = ref_date - timedelta(days=30)
        window_end   = ref_date + timedelta(days=30)
        company_candidates = db.query(JobListing).filter(
            JobListing.duplicate_of.is_(None),
            JobListing.is_active == True,
            or_(
                JobListing.company.ilike(f"%{norm_comp}%"),
                JobListing.company == company
            )
        ).all()

        for cand in company_candidates:
            cand_comp_norm = normalize_company_name(cand.company)
            if cand_comp_norm != norm_comp and fuzz.token_sort_ratio(cand_comp_norm, norm_comp) < 92:
                continue
            # Check date within ±30 days of the incoming posted_at
            if cand.posted_at and not (window_start <= cand.posted_at <= window_end):
                continue

            cand_title_norm = normalize_text_for_matching(cand.title)
            if _has_conflicting_role_modifier(cand_title_norm, norm_title):
                continue
            ratio = fuzz.token_sort_ratio(cand_title_norm, norm_title)
            if ratio >= 94:
                return cand

    return None


def merge_into_main_job(
    db: Session,
    main_job: JobListing,
    incoming: Dict[str, Any]
) -> None:
    """
    Merge incoming job fields into main_job:
    - Fill only EMPTY fields (salary, deadline, apply_*, description, company_logo_url, skills)
    - posted_at = earliest date
    - description = longer one
    - Always update last_seen_at
    """
    now_utc = datetime.now(timezone.utc)
    main_job.last_seen_at = now_utc
    main_job.is_active = True

    # Salary: fill if empty in main
    if main_job.salary_min is None and incoming.get("salary_min") is not None:
        main_job.salary_min = incoming["salary_min"]
        main_job.salary_max = incoming.get("salary_max")
        main_job.salary_currency = incoming.get("salary_currency", "USD")
        main_job.salary_period = incoming.get("salary_period", "monthly")
        main_job.is_negotiable = bool(incoming.get("is_negotiable", False))
    elif main_job.salary_max is None and incoming.get("salary_max") is not None:
        main_job.salary_max = incoming["salary_max"]

    # Company logo & URL
    if not main_job.company_logo_url and incoming.get("company_logo_url"):
        main_job.company_logo_url = incoming["company_logo_url"]
    if not main_job.company_url and incoming.get("company_url"):
        main_job.company_url = incoming["company_url"]

    # Note: Contact info (apply_email, apply_phone, apply_telegram, application_url)
    # is intentionally NOT copied from duplicates to protect the main job from phishing/scams.

    # Work arrangement & openings
    if not main_job.work_arrangement and incoming.get("work_arrangement"):
        main_job.work_arrangement = incoming["work_arrangement"]
    if (not main_job.openings or main_job.openings <= 1) and incoming.get("openings"):
        main_job.openings = incoming["openings"]

    # Deadline: fill if empty
    if not main_job.deadline and incoming.get("deadline"):
        main_job.deadline = incoming["deadline"]

    # posted_at: keep earliest date
    inc_posted = incoming.get("posted_at")
    if inc_posted:
        if main_job.posted_at:
            if inc_posted < main_job.posted_at:
                main_job.posted_at = inc_posted
        else:
            main_job.posted_at = inc_posted

    # Description: keep the longer, more informative description
    inc_desc = incoming.get("description") or ""
    if len(inc_desc) > len(main_job.description or ""):
        main_job.description = inc_desc

    # Classification: enrich if main job was Unknown
    if (not main_job.job_category or main_job.job_category == "Unknown") and incoming.get("job_category") and incoming.get("job_category") != "Unknown":
        main_job.job_category = incoming["job_category"]
        main_job.job_subcategory = incoming.get("job_subcategory") or main_job.job_subcategory
        main_job.job_level = incoming.get("job_level") or main_job.job_level
        main_job.classification_confidence = incoming.get("classification_confidence")
        main_job.classification_source = incoming.get("classification_source", "rule")

    # Skills: sync any new skills from incoming job
    inc_skills = incoming.get("skills") or []
    existing_skill_ids = {js.skill_id for js in main_job.skills}
    for sk in inc_skills:
        skill_obj = db.query(Skill).filter(Skill.name.ilike(sk.strip())).first()
        if skill_obj and skill_obj.id not in existing_skill_ids:
            db.add(JobSkill(job_id=main_job.id, skill_id=skill_obj.id))
            existing_skill_ids.add(skill_obj.id)


def save_job_with_dedup(
    db: Session,
    job_data: Dict[str, Any]
) -> Tuple[JobListing, bool, Optional[int]]:
    """
    Save or update a job record following the professional duplicate handling specification.
    Returns: (target_job, is_new_record, duplicate_of_id)
    """
    source = job_data.get("source") or "Web"
    if job_data.get("company"):
        job_data = {**job_data, "company": clean_company_name(job_data.get("company"))}
    source_post_id = job_data.get("source_post_id")
    source_url = job_data.get("source_url") or ""
    now_utc = datetime.now(timezone.utc)

    # 1. Check if EXACT same post already exists under (source, source_post_id) or source_url
    exact_existing = None
    if source and source_post_id:
        exact_existing = db.query(JobListing).filter(
            JobListing.source == source,
            JobListing.source_post_id == str(source_post_id)
        ).first()

    if not exact_existing and source_url:
        exact_existing = db.query(JobListing).filter(
            JobListing.source_url == source_url
        ).first()

    if exact_existing:
        # Just update last_seen_at and refreshed fields
        exact_existing.last_seen_at = now_utc
        exact_existing.is_active = True
        if not exact_existing.source_id and job_data.get("source_id"):
            exact_existing.source_id = job_data["source_id"]
        return exact_existing, False, exact_existing.duplicate_of

    # 2. Compute dedup_hash
    title = job_data.get("title") or "Untitled Job"
    company = job_data.get("company") or "Hiring Organization"
    location = job_data.get("normalized_location") or job_data.get("location") or "Phnom Penh"
    dedup_hash = compute_dedup_hash(title, company, location)

    # 3. Look for a matching main job (duplicate_of IS NULL)
    main_match = find_matching_main_job(
        db=db,
        title=title,
        company=company,
        location=location,
        dedup_hash=dedup_hash,
        apply_email=job_data.get("apply_email"),
        apply_phone=job_data.get("apply_phone"),
        apply_telegram=job_data.get("apply_telegram"),
        posted_at=job_data.get("posted_at"),
        description=job_data.get("description"),
        application_url=job_data.get("application_url"),
    )

    duplicate_of_id = None
    if main_match:
        # Match found: link this new record as a duplicate of main_match
        duplicate_of_id = main_match.id
        merge_into_main_job(db=db, main_job=main_match, incoming=job_data)
        db.flush()
        return main_match, False, main_match.id

    # 3.5 Resolve canonical company entity (3NF)
    company_id = job_data.get("company_id")
    if not company_id and company:
        try:
            from app.services.company_resolver import resolve_company
            resolved_comp, _ = resolve_company(
                db=db,
                raw_company_name=company,
                source_id=job_data.get("source_id"),
                logo_url=job_data.get("company_logo_url"),
                website_url=job_data.get("company_url"),
                auto_create=True
            )
            if resolved_comp:
                company_id = resolved_comp.id
        except Exception:
            company_id = None

    # 4. Insert new record
    new_job = JobListing(
        title=title,
        raw_title=job_data.get("raw_title") or title,
        company=company,
        company_id=company_id,
        source_id=job_data.get("source_id"),
        company_url=job_data.get("company_url"),
        company_logo_url=job_data.get("company_logo_url"),
        location=clean_location(job_data.get("location") or "Phnom Penh"),
        normalized_location=clean_location(job_data.get("normalized_location") or "Phnom Penh, Cambodia"),
        experience_level=job_data.get("experience_level") or "entry",
        job_type=job_data.get("job_type") or "full_time",
        salary_min=job_data.get("salary_min"),
        salary_max=job_data.get("salary_max"),
        salary_currency=job_data.get("salary_currency") or "USD",
        salary_period=job_data.get("salary_period") or "monthly",
        is_negotiable=bool(job_data.get("is_negotiable", False)),
        openings=job_data.get("openings") or 1,
        description=job_data.get("description") or title,
        source=source,
        source_url=source_url,
        source_post_id=str(source_post_id) if source_post_id else None,
        application_url=job_data.get("application_url"),
        apply_email=job_data.get("apply_email"),
        apply_phone=job_data.get("apply_phone"),
        apply_telegram=job_data.get("apply_telegram"),
        work_arrangement=job_data.get("work_arrangement") or "on-site",
        job_category=(
            final_cat := infer_category_fallback(
                job_data.get("job_category"), title, job_data.get("description")
            )
        ),
        job_subcategory=infer_job_subcategory(
            final_cat, title, job_data.get("description"), job_data.get("job_subcategory")
        ),
        job_level=canonical_job_level(
            job_data.get("job_level"), job_data.get("experience_level"), title
        ),
        classification_confidence=job_data.get("classification_confidence"),
        classification_source=job_data.get("classification_source") or "rule",
        posted_at=job_data.get("posted_at") or date.today(),
        deadline=job_data.get("deadline"),
        dedup_hash=dedup_hash,
        duplicate_of=duplicate_of_id,
        scraped_at=now_utc,
        last_seen_at=now_utc,
        status="active",
        is_active=True
    )
    db.add(new_job)
    db.flush()

    # Link skills using synonym-aware canonical skill extractor
    explicit_skills = job_data.get("skills") or []
    all_skills = db.query(Skill).all()
    skill_by_lower = {sk.name.strip().lower(): sk for sk in all_skills if sk.name}
    matched_names = extract_canonical_skill_names(
        title=clean_job_title(title) or title,
        description=job_data.get("description"),
        available_skill_names=list(skill_by_lower.keys()),
        explicit_skills=explicit_skills,
    )
    for skill_name in matched_names:
        sk = skill_by_lower.get(skill_name.lower())
        if sk:
            db.add(JobSkill(job_id=new_job.id, skill_id=sk.id))

    return new_job, True, duplicate_of_id
