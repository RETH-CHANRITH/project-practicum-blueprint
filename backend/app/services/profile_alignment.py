"""
backend/app/services/profile_alignment.py
=========================================
Strict per-user profile alignment scoring for JobMatch Cambodia.

Evaluates how well a specific job matches an individual candidate's completed
profile — independently for every user (IT/Dev, Design, Accounting, Banking,
Marketing, HR, Education, Hospitality, Operations, Healthcare, Engineering,
Legal, etc.):

  1. Generic soft/language skill detection (prevents a 1-skill job like
     `Khmer Communication` from scoring 100% for a `Frontend Developer`).
  2. Career role & domain alignment (`preferred_role` vs `job.title` &
     `job.job_category`).
  3. Preferred location alignment (`preferred_location` vs `job.location` /
     `work_arrangement == 'remote'`).
  4. Experience level alignment (`experience_level` ladder distance).
"""

from __future__ import annotations

import re
from typing import Iterable, Optional, Set, Tuple

from app.models.models import JobListing, Profile

# Generic soft/language/office skills that appear across unrelated industries.
# When a candidate has a specific technical/professional role, matching ONLY
# these skills on an unrelated job must never inflate coverage to 100%.
GENERIC_SOFT_SKILLS: Set[str] = {
    "khmer communication",
    "english communication",
    "chinese communication",
    "communication",
    "verbal communication",
    "written communication",
    "teamwork",
    "time management",
    "problem solving",
    "microsoft office",
    "ms office",
    "microsoft excel",
    "ms excel",
    "microsoft word",
    "ms word",
    "microsoft powerpoint",
    "computer literacy",
    "interpersonal skills",
    "leadership",
    "adaptability",
    "work ethic",
    "khmer",
    "english",
    "chinese",
}

# Roles where generic communication/office skills ARE primary job skills.
_SOFT_SKILL_PRIMARY_DOMAINS: Set[str] = {
    "education",
    "administration",
    "hospitality",
    "customer_service",
}

# Canonical career domains mapped to keywords (English + Khmer) and
# `job_listings.job_category` substrings.
DOMAIN_KEYWORDS: dict[str, Tuple[str, ...]] = {
    "it": (
        "frontend", "front-end", "front end", "backend", "back-end", "back end",
        "full-stack", "fullstack", "full stack", "mobile", "flutter", "dart",
        "react", "vue", "angular", "next.js", "node", "python", "fastapi",
        "django", "java", "kotlin", "swift", "ios", "android", "developer",
        "software", "programmer", "web developer", "devops", "cloud", "qa",
        "tester", "cyber", "network", "system admin", "database", "sql",
        "postgresql", "data scientist", "data engineer", "data analyst",
        "data scraping", "machine learning", "ai ", "artificial intelligence",
        "it support", "it specialist", "information technology", "tech",
        "បច្ចេកវិទ្យា", "ព័ត៌មានវិទ្យា",
    ),
    "design": (
        "ui/ux", "ui ", "ux ", "figma", "graphic", "designer", "design",
        "illustrator", "photoshop", "video editor", "multimedia", "motion",
        "creative", "រចនា",
    ),
    "finance": (
        "accountant", "accounting", "finance", "financial", "audit", "auditor",
        "tax", "bookkeeping", "cashier", "treasury", "payroll", "គណនេយ្យ",
        "ហិរញ្ញវត្ថុ",
    ),
    "banking": (
        "bank", "banking", "credit", "loan", "microfinance", "teller",
        "risk assessment", "underwriting", "ធនាគារ", "ឥណទាន",
    ),
    "marketing": (
        "marketing", "digital marketing", "social media", "content", "seo",
        "brand", "copywriter", "pr ", "public relations", "sales",
        "business development", "merchandising", "ទីផ្សារ", "លក់",
    ),
    "hr": (
        "hr", "human resource", "recruiter", "recruitment", "talent",
        "people operations", "compensation", "ធនធានមនុស្ស",
    ),
    "education": (
        "teacher", "teaching", "lecturer", "tutor", "instructor", "professor",
        "academic", "school", "education", "គ្រូបង្រៀន", "ជំនួយការគ្រូបង្រៀន",
        "អប់រំ",
    ),
    "hospitality": (
        "chef", "cook", "waiter", "waitress", "barista", "hotel", "housekeeping",
        "room attendant", "restaurant", "f&b", "tourism", "tour", "salon",
        "ចុងភៅ", "អ្នកនៅតាមផ្ទះ", "បដិសណ្ឋារកិច្ច",
    ),
    "operations": (
        "security", "guard", "driver", "logistics", "warehouse", "supply chain",
        "delivery", "fleet", "procurement", "សន្តិសុខ", "បើកបរ",
    ),
    "administration": (
        "admin", "administration", "secretary", "office clerk", "clerk",
        "receptionist", "office assistant", "coordinator", "រដ្ឋបាល",
    ),
    "customer_service": (
        "customer service", "call center", "support agent", "client service",
        "translator", "interpreter",
    ),
    "healthcare": (
        "doctor", "nurse", "pharmacist", "medical", "clinic", "hospital",
        "dental", "health", "laboratory", "ពេទ្យ", "សុខាភិបាល",
    ),
    "engineering": (
        "civil", "mechanical", "electrical", "architect", "site engineer",
        "quantity surveyor", "construction", "autocad", "វិស្វករ", "សំណង់",
    ),
    "legal": (
        "lawyer", "legal", "compliance", "paralegal", "attorney", "ច្បាប់",
    ),
}

# Pairs of closely adjacent career domains (e.g., Frontend Dev ↔ UI/UX Design).
ADJACENT_DOMAINS: dict[str, Set[str]] = {
    "it": {"design", "engineering"},
    "design": {"it", "marketing"},
    "finance": {"banking"},
    "banking": {"finance", "marketing"},
    "marketing": {"design", "customer_service"},
    "hr": {"administration"},
    "administration": {"hr", "customer_service"},
    "customer_service": {"administration", "marketing", "hospitality"},
    "hospitality": {"customer_service"},
    "operations": {"engineering", "administration"},
    "engineering": {"it", "operations"},
    "education": {"administration"},
    "healthcare": set(),
    "legal": {"administration", "finance"},
}

CATEGORY_TO_DOMAIN: dict[str, str] = {
    "information technology": "it",
    "technology": "it",
    "software": "it",
    "design": "design",
    "creative": "design",
    "finance": "finance",
    "accounting": "finance",
    "banking": "banking",
    "sales": "marketing",
    "marketing": "marketing",
    "human resources": "hr",
    "education": "education",
    "hospitality": "hospitality",
    "tourism": "hospitality",
    "operations": "operations",
    "security": "operations",
    "logistics": "operations",
    "administration": "administration",
    "customer service": "customer_service",
    "healthcare": "healthcare",
    "medical": "healthcare",
    "engineering": "engineering",
    "construction": "engineering",
    "legal": "legal",
}

EXPERIENCE_LADDER: dict[str, int] = {
    "internship": 0,
    "intern": 0,
    "entry": 1,
    "entry-level": 1,
    "junior": 2,
    "mid": 3,
    "mid-level": 3,
    "senior": 4,
    "lead": 5,
    "manager": 6,
    "executive": 7,
}

_STOP_WORDS: Set[str] = {
    "a", "an", "the", "and", "or", "for", "of", "in", "at", "to", "with",
    "candidate", "job", "position", "staff", "officer", "specialist", "assistant",
}


def is_generic_soft_skill(skill_name: str) -> bool:
    """Return True if *skill_name* is a generic language/office/soft skill."""
    return skill_name.strip().lower() in GENERIC_SOFT_SKILLS


def _detect_domains_from_text(text: str) -> Set[str]:
    low = f" {text.strip().lower()} "
    if not low.strip():
        return set()
    matched: Set[str] = set()
    for domain, keywords in DOMAIN_KEYWORDS.items():
        for kw in keywords:
            if kw in low:
                matched.add(domain)
                break
    return matched


def _detect_job_domains(job: JobListing) -> Set[str]:
    domains: Set[str] = set()
    cat = (getattr(job, "job_category", None) or "").strip().lower()
    if cat and cat != "unknown":
        for cat_key, dom in CATEGORY_TO_DOMAIN.items():
            if cat_key in cat:
                domains.add(dom)
    title_domains = _detect_domains_from_text(job.title or "")
    domains.update(title_domains)
    if not domains:
        # Fallback to job skills if title & category were generic
        skill_text = " ".join(
            js.skill.name for js in (job.skills or []) if getattr(js, "skill", None)
        )
        domains.update(_detect_domains_from_text(skill_text))
    return domains


def detect_candidate_domains(
    profile: Optional[Profile],
    candidate_skills: Iterable[str],
) -> Tuple[Set[str], bool]:
    """
    Returns `(domains, has_explicit_role)` for a specific candidate.
    Prioritizes `profile.preferred_role`; falls back to non-generic skills.
    """
    role = (profile.preferred_role or "").strip() if profile else ""
    has_explicit_role = bool(role) and role.lower() not in {"candidate", "user", "any", "general"}

    role_domains = _detect_domains_from_text(role) if has_explicit_role else set()
    if role_domains:
        return role_domains, True

    core_skills = [s for s in candidate_skills if not is_generic_soft_skill(s)]
    skill_domains = _detect_domains_from_text(" ".join(core_skills))
    return skill_domains, has_explicit_role


def candidate_prefers_soft_skill_domain(
    profile: Optional[Profile],
    candidate_skills: Iterable[str],
) -> bool:
    domains, _ = detect_candidate_domains(profile, candidate_skills)
    return bool(domains & _SOFT_SKILL_PRIMARY_DOMAINS)


def _tokenize_role(text: str) -> Set[str]:
    tokens = re.findall(r"[a-zA-Z0-9+#/]+", (text or "").lower())
    return {t for t in tokens if len(t) >= 2 and t not in _STOP_WORDS}


def compute_role_alignment(
    profile: Optional[Profile],
    candidate_skills: Iterable[str],
    job: JobListing,
) -> float:
    """
    Compute strict per-user role/domain alignment in [0.0, 1.0].

    - Direct role/title overlap → 0.90–1.00
    - Same career domain (e.g. IT job for Frontend Developer) → 0.75
    - Adjacent domain (e.g. Design for Frontend Developer) → 0.45
    - Unrelated domain (e.g. Teaching Assistant for Frontend Developer) → 0.08
    - Unknown/no user preference → neutral 0.55
    """
    user_domains, has_explicit_role = detect_candidate_domains(profile, candidate_skills)
    role_text = (profile.preferred_role or "").strip() if profile else ""
    job_title = (job.title or "").strip()

    # 1. Direct token overlap between user's preferred_role and job title
    if has_explicit_role and job_title:
        role_tokens = _tokenize_role(role_text)
        title_tokens = _tokenize_role(job_title)
        if role_tokens and title_tokens:
            overlap = role_tokens & title_tokens
            if overlap:
                ratio = len(overlap) / len(role_tokens)
                return round(min(1.0, 0.82 + 0.18 * ratio), 4)

    if not user_domains:
        return 0.55

    job_domains = _detect_job_domains(job)
    if not job_domains:
        return 0.35

    # 2. Same primary career domain
    if user_domains & job_domains:
        return 0.78

    # 3. Adjacent career domain
    for ud in user_domains:
        if ADJACENT_DOMAINS.get(ud, set()) & job_domains:
            return 0.45

    # 4. Completely unrelated career domain
    return 0.08


def compute_location_alignment(profile: Optional[Profile], job: JobListing) -> float:
    """Compare candidate's preferred_location against job location / remote flag."""
    work_arr = (getattr(job, "work_arrangement", None) or "").strip().lower()
    if work_arr == "remote":
        return 1.0

    pref = (profile.preferred_location or "").strip().lower() if profile else ""
    if not pref or pref in {"any", "all", "cambodia"}:
        return 0.85

    job_loc = " ".join(
        part for part in (
            getattr(job, "normalized_location", None) or "",
            job.location or "",
        )
        if part
    ).strip().lower()

    if not job_loc or job_loc in {"cambodia", "head office"}:
        return 0.65

    if pref in job_loc or job_loc in pref:
        return 1.0

    return 0.25


def compute_level_alignment(profile: Optional[Profile], job: JobListing) -> float:
    """Compare candidate's experience_level against job experience_level."""
    user_lvl_raw = (profile.experience_level or "").strip().lower() if profile else ""
    job_lvl_raw = (job.experience_level or "").strip().lower()

    if not user_lvl_raw or not job_lvl_raw:
        return 0.75

    u_idx = EXPERIENCE_LADDER.get(user_lvl_raw)
    j_idx = EXPERIENCE_LADDER.get(job_lvl_raw)
    if u_idx is None or j_idx is None:
        return 0.75

    diff = abs(u_idx - j_idx)
    if diff == 0:
        return 1.0
    if diff == 1:
        return 0.85
    if diff == 2:
        return 0.50
    return 0.15


def compute_profile_alignment(
    profile: Optional[Profile],
    candidate_skills: Iterable[str],
    job: JobListing,
) -> Tuple[float, float]:
    """
    Returns `(profile_score, role_score)` both in [0.0, 1.0].
    Role/domain carries the highest weight (65%) so unrelated industries
    cannot outrank jobs matching the user's career goal.
    """
    role_score = compute_role_alignment(profile, candidate_skills, job)
    loc_score = compute_location_alignment(profile, job)
    lvl_score = compute_level_alignment(profile, job)
    profile_score = (0.65 * role_score) + (0.20 * loc_score) + (0.15 * lvl_score)
    return round(max(0.0, min(1.0, profile_score)), 4), role_score
