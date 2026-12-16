"""
backend/app/services/profile_alignment.py
=========================================
Strict per-user profile alignment & seniority eligibility for JobMatch Cambodia.

Evaluates how well a specific job matches an individual candidate's completed
profile — independently for every user (IT/Dev, Design, Accounting, Banking,
Marketing, HR, Education, Hospitality, Operations, Healthcare, Engineering,
Legal, etc.):

  1. Generic soft/language skill detection (prevents a 1-skill job like
     `Khmer Communication` from scoring 100% for a `Frontend Developer`).
  2. Fine-grained career role, IT sub-track, & domain alignment
     (`preferred_role` vs `job.title` & `job.job_category`).
  3. Preferred location alignment (`preferred_location` vs `job.location` /
     `work_arrangement == 'remote'`).
  4. Strict experience-level inference & eligibility gate (inspecting title
     seniority cues, `job_level`, `experience_level`, and Cambodia salary tier
     so Junior/Entry/Intern users are NEVER recommended Senior/Staff/Principal/
     Lead/Manager/Executive roles).
"""

from __future__ import annotations

import re
from typing import Iterable, Optional, Set, Tuple

from app.models.models import JobListing, Profile

# Generic soft/language/office skills that appear across unrelated industries.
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

# Canonical career domains mapped to keywords (English + Khmer).
DOMAIN_KEYWORDS: dict[str, Tuple[str, ...]] = {
    "it": (
        "frontend", "front-end", "front end", "backend", "back-end", "back end",
        "full-stack", "fullstack", "full stack", "mobile", "flutter", "dart",
        "react", "vue", "angular", "next.js", "node", "python", "fastapi",
        "django", "java", "kotlin", "swift", "ios", "android", "developer",
        "software", "programmer", "web developer", "devops", "cloud", "qa",
        "tester", "cyber", "network engineer", "network admin", "system admin", "database", "sql",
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

# Fine-grained IT sub-tracks so e.g. Frontend Dev prefers Front-End / Full-Stack /
# Mobile (if Flutter skills exist) over Data Engineering or SOC / Network Admin.
IT_SUBTRACKS: dict[str, Tuple[str, ...]] = {
    "frontend": (
        "frontend", "front-end", "front end", "web developer", "ui developer",
        "react", "vue", "angular", "next.js", "nuxt", "tailwind", "javascript", "typescript",
    ),
    "mobile": (
        "mobile", "flutter", "dart", "ios", "android", "swift", "kotlin", "react native",
    ),
    "fullstack": (
        "full-stack", "fullstack", "full stack", "software developer", "software engineer",
        "application developer", "programmer",
    ),
    "backend": (
        "backend", "back-end", "back end", "fastapi", "django", "node", "express",
        "laravel", "php", "java developer", "spring", "golang", ".net", "c#", "api developer",
    ),
    "data": (
        "data engineer", "data scientist", "data analyst", "machine learning",
        "ml engineer", "ai engineer", "etl", "analytics", "bi developer",
    ),
    "infra": (
        "devops", "sre", "cloud engineer", "network engineer", "system admin",
        "sysadmin", "soc engineer", "cybersecurity", "security engineer", "it support",
        "helpdesk", "infrastructure", "technical engineer",
    ),
    "qa": (
        "qa", "quality assurance", "tester", "test engineer", "sdet", "automation test",
    ),
}

ADJACENT_IT_SUBTRACKS: dict[str, Set[str]] = {
    "frontend": {"fullstack", "mobile"},
    "mobile": {"frontend", "fullstack"},
    "fullstack": {"frontend", "backend", "mobile"},
    "backend": {"fullstack", "data", "infra"},
    "data": {"backend"},
    "infra": {"backend"},
    "qa": {"fullstack", "frontend", "backend"},
}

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
    "trainee": 0,
    "entry": 1,
    "entry-level": 1,
    "entry level": 1,
    "fresh": 1,
    "fresh graduate": 1,
    "junior": 2,
    "junior level": 2,
    "junior-level": 2,
    "jr": 2,
    "mid": 3,
    "mid-level": 3,
    "mid level": 3,
    "middle": 3,
    "intermediate": 3,
    "senior": 4,
    "senior level": 4,
    "senior-level": 4,
    "sr": 4,
    "lead": 5,
    "staff": 5,
    "principal": 5,
    "architect": 5,
    "manager": 6,
    "supervisor": 5,
    "head": 6,
    "director": 7,
    "executive": 7,
    "chief": 7,
    "vp": 7,
}

# Explicit title seniority regexes (checked in descending seniority order for high roles,
# with explicit junior/intern overrides checked cleanly).
_TITLE_INTERN_RE = re.compile(r"\b(?:intern|internship|trainee|apprentice)\b|កម្មសិក្សា", re.IGNORECASE)
_TITLE_JUNIOR_RE = re.compile(r"\b(?:junior|jr\.?)\b", re.IGNORECASE)
_TITLE_ENTRY_RE = re.compile(r"\b(?:entry[\s-]?level|fresh\s+grad(?:uate)?|fresher)\b", re.IGNORECASE)
_TITLE_MID_RE = re.compile(r"\b(?:mid[\s-]?level|middle[\s-]?level|intermediate)\b", re.IGNORECASE)
_TITLE_SENIOR_RE = re.compile(r"\b(?:senior|sr\.?)\b", re.IGNORECASE)
_TITLE_LEAD_RE = re.compile(
    r"\b(?:staff\s+(?:software|engineer|developer)|principal|tech\s+lead|team\s+lead|lead\s+(?:engineer|developer|architect|designer|analyst)|solution(?:s)?\s+architect|chief\s+architect)\b",
    re.IGNORECASE,
)
_TITLE_STAFF_SLASH_RE = re.compile(r"\b(?:senior|staff|principal)\s*/\s*(?:senior|staff|principal|lead)\b", re.IGNORECASE)
_TITLE_MANAGER_RE = re.compile(
    r"\b(?:manager|head\s+of|assistant\s+manager|branch\s+manager|unit\s+manager)\b|ប្រធានគ្រប់គ្រង|អនុប្រធានគ្រប់គ្រង",
    re.IGNORECASE,
)
_TITLE_EXEC_RE = re.compile(
    r"\b(?:director|vp|vice\s+president|chief\s+\w+\s+officer|cto|ceo|cfo|coo|cio|ciso|executive\s+director|general\s+manager)\b|នាយកប្រតិបត្តិ",
    re.IGNORECASE,
)

_STOP_WORDS: Set[str] = {
    "a", "an", "the", "and", "or", "for", "of", "in", "at", "to", "with",
    "candidate", "job", "position", "staff", "officer", "specialist", "assistant",
    "level", "senior", "junior", "mid", "entry", "lead", "principal", "chief",
    "head", "director", "executive", "manager", "supervisor", "associate",
    "intern", "internship", "trainee", "sr", "jr", "fresh", "graduate",
}


def is_generic_soft_skill(skill_name: str) -> bool:
    """Return True if *skill_name* is a generic language/office/soft skill."""
    return skill_name.strip().lower() in GENERIC_SOFT_SKILLS


def normalize_experience_level(raw: Optional[str]) -> Optional[int]:
    """Map any free-form level label (e.g. 'Junior Level', 'Mid-Level', 'Senior') to ladder int."""
    s = (raw or "").strip().lower()
    if not s or s in {"unknown", "any", "all", "not specified", "none", "n/a"}:
        return None
    if s in EXPERIENCE_LADDER:
        return EXPERIENCE_LADDER[s]
    # Strip trailing "level" / punctuation
    cleaned = re.sub(r"[\s_-]*level$", "", s).strip()
    if cleaned in EXPERIENCE_LADDER:
        return EXPERIENCE_LADDER[cleaned]
    for token, idx in (
        ("director", 7),
        ("executive", 7),
        ("chief", 7),
        ("manager", 6),
        ("head", 6),
        ("principal", 5),
        ("staff", 5),
        ("lead", 5),
        ("senior", 4),
        ("mid", 3),
        ("intermediate", 3),
        ("junior", 2),
        ("entry", 1),
        ("fresh", 1),
        ("intern", 0),
        ("trainee", 0),
    ):
        if token in s:
            return idx
    return None


def infer_job_level_index(job: JobListing) -> Optional[int]:
    """
    Infer a job's true seniority tier on EXPERIENCE_LADDER (0=intern .. 7=executive).

    Priority:
      1. Explicit seniority keywords in `job.title` (highest authority — catches
         `Senior/Staff/Principal Engineer`, `Lead ...`, `Finance Manager`, `Junior ...`, `Intern`).
      2. Structured `job.experience_level` and `job.job_level`.
      3. Cambodia monthly USD salary tier guard (`>= $1,500/mo` with no junior/entry cue → Senior).
    """
    title = (getattr(job, "title", None) or "").strip()
    title_idx: Optional[int] = None

    if title:
        if _TITLE_INTERN_RE.search(title):
            title_idx = 0
        elif _TITLE_JUNIOR_RE.search(title):
            title_idx = 2
        elif _TITLE_ENTRY_RE.search(title):
            title_idx = 1
        elif _TITLE_EXEC_RE.search(title):
            title_idx = 7
        elif _TITLE_STAFF_SLASH_RE.search(title) or _TITLE_LEAD_RE.search(title):
            title_idx = 5
        elif _TITLE_MANAGER_RE.search(title):
            title_idx = 6
        elif _TITLE_SENIOR_RE.search(title):
            title_idx = 4
        elif _TITLE_MID_RE.search(title):
            title_idx = 3

    exp_idx = normalize_experience_level(getattr(job, "experience_level", None))
    lvl_idx = normalize_experience_level(getattr(job, "job_level", None))

    # If title explicitly specifies intern/junior/entry or senior/lead/manager/exec, trust title
    if title_idx is not None:
        return title_idx

    structured = [v for v in (exp_idx, lvl_idx) if v is not None]
    best_idx: Optional[int] = max(structured) if structured else None

    # Cambodia monthly USD salary sanity signal when level is missing or understated
    sal_min = getattr(job, "salary_min", None)
    sal_curr = (getattr(job, "salary_currency", None) or "USD").strip().upper()
    sal_period = (getattr(job, "salary_period", None) or "monthly").strip().lower()
    if sal_min is not None and sal_curr == "USD" and sal_period == "monthly":
        try:
            s_val = float(sal_min)
            if s_val >= 1500.0 and (best_idx is None or best_idx < 4):
                best_idx = 4
            elif s_val >= 1000.0 and best_idx is None:
                best_idx = 3
        except (TypeError, ValueError):
            pass

    return best_idx


def is_level_eligible(profile: Optional[Profile], job: JobListing) -> bool:
    """
    Strict seniority eligibility gate:
      - Blocks over-leveled roles (`job_level - user_level >= 2`):
        e.g., Intern (0) cannot be recommended Junior (2)+;
              Entry (1) cannot be recommended Mid (3)+;
              Junior (2) cannot be recommended Senior (4), Lead/Staff/Principal (5), Manager (6), Executive (7);
              Mid (3) cannot be recommended Lead/Manager/Executive (5–7).
      - Blocks severely under-leveled roles (`user_level - job_level >= 3`):
        e.g., Senior (4)+ is not recommended Internships (0).
    """
    if profile is None:
        return True
    u_idx = normalize_experience_level(profile.experience_level)
    if u_idx is None:
        return True
    j_idx = infer_job_level_index(job)
    if j_idx is None:
        return True

    gap = j_idx - u_idx
    if gap >= 2:
        return False
    # Senior/Lead/Manager+ candidates should not be recommended Junior/Entry/Intern roles;
    # Junior (2) candidates may still see Entry (1) and Internships (0).
    if u_idx >= 4 and gap <= -2:
        return False
    if gap <= -3:
        return False
    return True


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


def _detect_it_subtracks(text: str) -> Set[str]:
    low = f" {(text or '').strip().lower()} "
    if not low.strip():
        return set()
    tracks: Set[str] = set()
    for track, kws in IT_SUBTRACKS.items():
        for kw in kws:
            if kw in low:
                tracks.add(track)
                break
    return tracks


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
    norm = re.sub(r"\bfront[\s-]?end\b", "frontend", (text or "").lower())
    norm = re.sub(r"\bback[\s-]?end\b", "backend", norm)
    norm = re.sub(r"\bfull[\s-]?stack\b", "fullstack", norm)
    tokens = re.findall(r"[a-zA-Z0-9+#/]+", norm)
    return {t for t in tokens if len(t) >= 2 and t not in _STOP_WORDS}


def compute_role_alignment(
    profile: Optional[Profile],
    candidate_skills: Iterable[str],
    job: JobListing,
) -> float:
    """
    Compute strict per-user role, IT sub-track, and domain alignment in [0.0, 1.0].

    - Exact/direct role overlap (e.g. Frontend Developer ↔ Front-End Developer) → 0.92–1.00
    - Same IT sub-track or skill-backed sub-track (e.g. Flutter skills ↔ Flutter Developer) → 0.86–0.92
    - Adjacent IT sub-track (e.g. Frontend ↔ Full-Stack) → 0.82
    - Different IT sub-track (e.g. Frontend ↔ Backend Java) → 0.68
    - Distant IT sub-track (e.g. Frontend ↔ Data Engineer / SOC / Helpdesk) → 0.44
    - Adjacent non-IT domain (e.g. IT Frontend ↔ Graphic Designer in Marketing) → 0.30
    - Unrelated domain (e.g. Teaching / Accounting / Chef for IT Dev) → 0.06
    - Unknown/no user preference → neutral 0.55
    """
    user_domains, has_explicit_role = detect_candidate_domains(profile, candidate_skills)
    role_text = (profile.preferred_role or "").strip() if profile else ""
    job_title = (job.title or "").strip()

    # 1. Direct normalized token overlap between preferred_role and job title
    if has_explicit_role and job_title:
        role_tokens = _tokenize_role(role_text)
        title_tokens = _tokenize_role(job_title)
        if role_tokens and title_tokens:
            overlap = role_tokens & title_tokens
            # Avoid matching ONLY the generic word "developer"/"engineer" between unrelated tracks
            specific_overlap = overlap - {"developer", "engineer", "designer", "analyst", "manager", "intern"}
            if specific_overlap:
                ratio = len(overlap) / len(role_tokens)
                return round(min(1.0, 0.88 + 0.12 * ratio), 4)

    if not user_domains:
        return 0.55

    job_domains = _detect_job_domains(job)
    if not job_domains:
        return 0.35

    # 2. Same primary career domain — apply IT sub-track precision when both are IT
    if user_domains & job_domains:
        if "it" in (user_domains & job_domains) and has_explicit_role:
            role_tracks = _detect_it_subtracks(role_text)
            skill_tracks = _detect_it_subtracks(" ".join(candidate_skills))
            job_tracks = _detect_it_subtracks(job_title)
            if role_tracks:
                if job_tracks:
                    if role_tracks & job_tracks:
                        return 0.94
                    # Candidate explicitly owns core skills for this IT sub-track (e.g. Flutter + Dart -> Flutter Dev)
                    if skill_tracks & job_tracks:
                        for rt in role_tracks:
                            if ADJACENT_IT_SUBTRACKS.get(rt, set()) & job_tracks:
                                return 0.88
                        return 0.72
                    for rt in role_tracks:
                        if ADJACENT_IT_SUBTRACKS.get(rt, set()) & job_tracks:
                            return 0.84
                    if job_tracks & {"data", "infra"} and not (role_tracks & {"data", "infra"}):
                        return 0.44
                    return 0.64
                # Job was tagged IT category, but title has zero engineering/dev keywords
                # (e.g. "Club Coordinator", "Water Stewardship Programme Officer").
                if not any(kw in job_title.lower() for kw in ("it ", "tech", "software", "web", "app", "system", "code", "dev", "engineer", "computer")):
                    return 0.34
                return 0.56
        return 0.78

    # 3. Adjacent career domain (strictly bounded so Marketing Graphic Designer stays far below IT Dev)
    for ud in user_domains:
        if ADJACENT_DOMAINS.get(ud, set()) & job_domains:
            return 0.30

    # 4. Completely unrelated career domain
    return 0.06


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
    """Compare candidate's experience_level against inferred job seniority."""
    u_idx = normalize_experience_level(profile.experience_level) if profile else None
    j_idx = infer_job_level_index(job)

    if u_idx is None or j_idx is None:
        return 0.75

    gap = j_idx - u_idx
    if gap == 0:
        return 1.0
    if gap == -1:
        return 0.92  # e.g. Junior applying to Entry-level
    if gap == 1:
        return 0.72  # 1-step stretch (e.g. Junior -> Mid)
    if gap == -2:
        return 0.65  # e.g. Junior -> Internship
    if gap >= 2:
        return 0.05  # Over-leveled (e.g. Junior -> Senior/Lead/Manager)
    return 0.15


def compute_profile_alignment(
    profile: Optional[Profile],
    candidate_skills: Iterable[str],
    job: JobListing,
) -> Tuple[float, float, float]:
    """
    Returns `(profile_score, role_score, level_score)` all in [0.0, 1.0].
    Role/domain (55%) + Experience level (28%) + Location (17%).
    """
    role_score = compute_role_alignment(profile, candidate_skills, job)
    loc_score = compute_location_alignment(profile, job)
    lvl_score = compute_level_alignment(profile, job)
    profile_score = (0.55 * role_score) + (0.28 * lvl_score) + (0.17 * loc_score)
    return round(max(0.0, min(1.0, profile_score)), 4), role_score, lvl_score
