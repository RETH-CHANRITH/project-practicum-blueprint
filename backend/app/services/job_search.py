"""
backend/app/services/job_search.py
==================================
Precision, intent-aware, bilingual (Khmer + English) search filter & relevance
ranking for `GET /api/v1/jobs?search=...`.

Solves real-world search defects:
  1. Whole-word boundary matching for ASCII terms on both PostgreSQL (`~* \y...\y`)
     and SQLite (punctuation-normalized padded LIKE) — prevents `intern` from
     matching `Internal Auditor`, `International School`, or `internet banking`.
  2. Strict intent recognition for job types & experience levels (`internship`,
     `intern`, `កម្មសិក្សា`, `senior`, `junior`, `part-time`, `remote`, etc.) so
     searching `internship` NEVER returns `Senior ...` or `Internal ...` roles.
  3. Multi-word AND semantics (`flutter intern`, `senior python`, `chinese sales`)
     so every user concept must match rather than OR-diluting across unrelated roles.
  4. Specific technology/role terms (`flutter`, `react`, `vue`, `python`, `barista`,
     etc.) never get diluted into broad umbrella categories like `it` or `web`.
  5. Relevance ranking prioritizes exact/whole-word title & company matches over
     description-only mentions.
"""

from __future__ import annotations

import re
from typing import Any, List, Optional, Tuple

from sqlalchemy import and_, case, func, or_

from app.models.models import JobListing, JobSkill, Skill
from app.services.bilingual_search import expand_bilingual_terms

# Punctuation normalized to spaces for portable SQLite whole-word boundary matching
_SQLITE_PUNCT = ("(", ")", "[", "]", "-", "/", ",", ".", ":", ";", "!", "?", "\n", "\r", "\t", "|", "&")

# Specific skills/tools/roles that should NOT expand into broad umbrella terms (like "it", "web", "software")
_SPECIFIC_NO_BROAD_EXPAND = frozenset({
    "flutter", "dart", "react", "vue", "angular", "nextjs", "python", "django", "fastapi",
    "java", "kotlin", "swift", "php", "laravel", "nodejs", "golang", "rust", "docker",
    "kubernetes", "sql", "postgresql", "mysql", "mongodb", "figma", "photoshop", "illustrator",
    "excel", "ielts", "toefl", "barista", "chef", "receptionist", "nurse", "dentist",
    "pharmacy", "driver", "teller", "guard", "audit", "tax",
})

# Multi-word phrases that represent ONE concept (do not split with AND)
_KNOWN_PHRASES = frozenset({
    "phnom penh", "siem reap", "preah sihanouk", "kampong cham", "kampong speu",
    "kampong thom", "kampong chhnang", "banteay meanchey", "svay rieng", "prey veng",
    "tboung khmum", "oddar meanchey", "preah vihear", "koh kong", "mondulkiri", "ratanakiri",
    "customer service", "call center", "human resources", "quality assurance",
    "business analyst", "project manager", "product manager", "social media",
    "digital marketing", "graphic design", "graphic designer", "data analyst",
    "front end", "front-end", "back end", "back-end", "full stack", "full-stack",
    "ui/ux", "ui ux", "aba bank", "acleda bank", "wing bank", "chip mong", "kb prasac",
    "amk microfinance", "fresh graduate", "part time", "part-time", "full time", "full-time",
    "on site", "on-site", "entry level", "entry-level", "mid level", "mid-level",
})

_STOPWORDS = frozenset({
    "in", "at", "for", "of", "the", "a", "an", "and", "or", "to", "with",
    "job", "jobs", "position", "positions", "vacancy", "vacancies", "role", "roles",
})

# Intent token patterns (order matters: multi-word phrases first)
_INTERNSHIP_RE = re.compile(
    r"(?:\binternships?\b|\binterns?\b|\btrainees?\b|កម្មសិក្សា|អ្នកហាត់ការ|ហាត់ការ|បុគ្គលិកកម្មសិក្សា)",
    re.IGNORECASE,
)
_LEVEL_PATTERNS: Tuple[Tuple[str, re.Pattern[str], Tuple[str, ...]], ...] = (
    ("senior", re.compile(r"\b(?:senior|sr\.?)\b", re.IGNORECASE), ("senior",)),
    ("junior", re.compile(r"\b(?:junior|jr\.?)\b", re.IGNORECASE), ("junior",)),
    ("entry", re.compile(r"\b(?:entry[- ]?level|fresh\s+graduates?)\b", re.IGNORECASE), ("entry", "fresh graduate")),
    ("mid", re.compile(r"\bmid[- ]?level\b", re.IGNORECASE), ("mid",)),
)
_JOB_TYPE_PATTERNS: Tuple[Tuple[str, re.Pattern[str], Tuple[str, ...]], ...] = (
    ("part_time", re.compile(r"(?:\bpart[- ]?time\b|ក្រៅម៉ោង)", re.IGNORECASE), ("part-time", "part time", "ក្រៅម៉ោង")),
    ("full_time", re.compile(r"(?:\bfull[- ]?time\b|ពេញម៉ោង)", re.IGNORECASE), ("full-time", "full time", "ពេញម៉ោង")),
    ("freelance", re.compile(r"\bfreelancers?\b|\bfreelance\b", re.IGNORECASE), ("freelance", "freelancer")),
    ("contract", re.compile(r"\bcontract(?:or)?\b", re.IGNORECASE), ("contract", "contractor")),
)
_ARRANGEMENT_PATTERNS: Tuple[Tuple[str, re.Pattern[str], Tuple[str, ...]], ...] = (
    ("remote", re.compile(r"(?:\bremote\b|ពីចម្ងាយ|ធ្វើការពីផ្ទះ)", re.IGNORECASE), ("remote", "ពីចម្ងាយ", "ធ្វើការពីផ្ទះ")),
    ("hybrid", re.compile(r"\bhybrid\b", re.IGNORECASE), ("hybrid",)),
    ("on-site", re.compile(r"\bon[- ]?site\b", re.IGNORECASE), ("on-site", "onsite")),
)


def is_postgres_session(db: Any) -> bool:
    try:
        bind = db.get_bind()
        return bind is not None and bind.dialect.name == "postgresql"
    except Exception:
        return False


def whole_word_match(column: Any, term: str, is_pg: bool, prefix_ok: bool = False):
    """
    Portable case-insensitive word-boundary match for ASCII terms, and substring
    match for Khmer/non-ASCII terms (Khmer has no inter-word spaces).
    - `prefix_ok=False`: strict whole word (with optional plural `s`) so `intern`
      never matches `internal`/`international` and `aba` never matches `database`.
    - `prefix_ok=True`: word-start boundary (for >=4 char live-typing prefixes like
      `flut` -> `Flutter`, `heinek` -> `HEINEKEN`, `accoun` -> `Accountant`).
    """
    clean = (term or "").strip()
    if not clean:
        return None
    if not clean.isascii():
        return column.ilike(f"%{clean}%")

    low = clean.lower()
    use_prefix = prefix_ok and len(low) >= 4
    allow_plural = (not use_prefix) and low.isalpha() and len(low) >= 4 and not low.endswith("s")

    if is_pg:
        escaped = re.escape(low)
        plural = "s?" if allow_plural else ""
        prefix = r"\y" if (low[0].isalnum() or low[0] == "_") else ""
        suffix_b = "" if use_prefix else (r"\y" if (low[-1].isalnum() or low[-1] == "_") else "")
        return func.coalesce(column, "").op("~*")(rf"{prefix}{escaped}{plural}{suffix_b}")

    # SQLite portable fallback: normalize punctuation to spaces and pad both ends with a space
    expr = func.lower(func.coalesce(column, ""))
    for ch in _SQLITE_PUNCT:
        expr = func.replace(expr, ch, " ")
    padded = " " + expr + " "
    if use_prefix:
        return padded.like(f"% {low}%")
    if allow_plural:
        return or_(padded.like(f"% {low} %"), padded.like(f"% {low}s %"))
    return padded.like(f"% {low} %")


def _build_internship_clause(is_pg: bool):
    """Strict internship matcher: matches true internships and excludes senior/lead/manager roles."""
    title_is_intern = or_(
        whole_word_match(JobListing.title, "internship", is_pg),
        whole_word_match(JobListing.title, "intern", is_pg),
        whole_word_match(JobListing.title, "trainee", is_pg),
        JobListing.title.ilike("%កម្មសិក្សា%"),
        JobListing.title.ilike("%ហាត់ការ%"),
    )
    matches_intern = or_(
        func.lower(func.coalesce(JobListing.job_type, "")) == "internship",
        func.lower(func.coalesce(JobListing.experience_level, "")) == "internship",
        title_is_intern,
    )
    not_senior_role = or_(
        JobListing.experience_level.is_(None),
        func.lower(JobListing.experience_level).notin_(("senior", "lead", "manager", "executive")),
        title_is_intern,
    )
    return and_(matches_intern, not_senior_role)


def _expand_token_precisely(token: str) -> List[str]:
    """Expand a single concept/token bilingually without diluting specific tech/role terms."""
    clean = token.strip()
    if not clean:
        return []
    low = clean.lower()
    if low in _SPECIFIC_NO_BROAD_EXPAND:
        return [clean]
    # Expand bilingually, but filter out any term that is overly short/noisy for description searches later
    return expand_bilingual_terms(clean)


def _build_concept_clause(concept: str, is_pg: bool):
    """Build a precision OR clause for one search concept across structured fields & descriptions."""
    terms = _expand_token_precisely(concept)
    if not terms:
        return None

    clauses = []
    concept_low = concept.strip().lower()
    for raw_term in terms:
        t = raw_term.strip()
        if not t:
            continue
        is_short_ascii = t.isascii() and len(t) <= 3
        # Allow live-typing prefix match (e.g. "flut" -> "Flutter", "heinek" -> "HEINEKEN")
        # ONLY for the user's own typed >=4-char ASCII term; expanded aliases stay strict whole-word.
        allow_prefix = (t.lower() == concept_low) and t.isascii() and len(t) >= 4
        clauses.append(whole_word_match(JobListing.title, t, is_pg, prefix_ok=allow_prefix))
        clauses.append(whole_word_match(JobListing.company, t, is_pg, prefix_ok=allow_prefix))
        clauses.append(whole_word_match(JobListing.job_category, t, is_pg, prefix_ok=allow_prefix))
        clauses.append(whole_word_match(JobListing.job_subcategory, t, is_pg, prefix_ok=allow_prefix))
        clauses.append(whole_word_match(JobListing.location, t, is_pg, prefix_ok=allow_prefix))
        clauses.append(whole_word_match(JobListing.normalized_location, t, is_pg, prefix_ok=allow_prefix))
        clauses.append(
            JobListing.skills.any(JobSkill.skill.has(whole_word_match(Skill.name, t, is_pg, prefix_ok=allow_prefix)))
        )
        # Only search description for meaningful terms (>=4 ASCII chars or Khmer) using whole-word boundary
        if not is_short_ascii:
            clauses.append(whole_word_match(JobListing.description, t, is_pg, prefix_ok=False))

    return or_(*clauses) if clauses else None


def _split_remaining_concepts(remaining: str) -> List[str]:
    """Split remaining query text into distinct concepts while preserving known multi-word phrases."""
    norm = re.sub(r"\s+", " ", remaining).strip()
    if not norm:
        return []
    low = norm.lower()
    if low in _KNOWN_PHRASES or not norm.isascii():
        return [norm]

    # Single word
    raw_words = [w.strip(",.;:!?()[]") for w in norm.split(" ") if w.strip(",.;:!?()[]")]
    if len(raw_words) <= 1:
        return raw_words

    # Check if any known 2-word phrase appears inside the query; keep it intact
    concepts: List[str] = []
    i = 0
    while i < len(raw_words):
        if i + 1 < len(raw_words):
            pair = f"{raw_words[i]} {raw_words[i + 1]}".lower()
            if pair in _KNOWN_PHRASES:
                concepts.append(f"{raw_words[i]} {raw_words[i + 1]}")
                i += 2
                continue
        w = raw_words[i]
        if w.lower() not in _STOPWORDS:
            concepts.append(w)
        i += 1
    return concepts or [norm]


def apply_precision_search(query: Any, search: str, db: Any) -> Tuple[Any, Optional[Any]]:
    """
    Apply precision intent-aware bilingual search filters to a `JobListing` SQLAlchemy query
    and return `(filtered_query, relevance_order_expr)`.
    """
    cleaned = (search or "").strip()
    if not cleaned:
        return query, None

    is_pg = is_postgres_session(db)
    and_clauses = []
    remaining = cleaned
    has_internship_intent = False
    detected_levels: List[str] = []
    detected_types: List[str] = []

    # 1. Internship intent (strict: excludes senior/internal/international false positives)
    if _INTERNSHIP_RE.search(remaining):
        has_internship_intent = True
        and_clauses.append(_build_internship_clause(is_pg))
        remaining = _INTERNSHIP_RE.sub(" ", remaining)

    # 2. Experience level intents (senior, junior, entry-level, mid-level)
    for level_key, pat, title_words in _LEVEL_PATTERNS:
        if pat.search(remaining):
            detected_levels.append(level_key)
            lvl_or = [func.lower(func.coalesce(JobListing.experience_level, "")) == level_key]
            for tw in title_words:
                lvl_or.append(whole_word_match(JobListing.title, tw, is_pg))
            and_clauses.append(or_(*lvl_or))
            remaining = pat.sub(" ", remaining)

    # 3. Job type intents (part-time, full-time, freelance, contract)
    for jt_key, pat, title_words in _JOB_TYPE_PATTERNS:
        if pat.search(remaining):
            detected_types.append(jt_key)
            jt_or = [func.lower(func.coalesce(JobListing.job_type, "")) == jt_key]
            for tw in title_words:
                jt_or.append(whole_word_match(JobListing.title, tw, is_pg))
            and_clauses.append(or_(*jt_or))
            remaining = pat.sub(" ", remaining)

    # 4. Work arrangement intents (remote, hybrid, on-site)
    for arr_key, pat, title_words in _ARRANGEMENT_PATTERNS:
        if pat.search(remaining):
            arr_or = [func.lower(func.coalesce(JobListing.work_arrangement, "")) == arr_key]
            for tw in title_words:
                arr_or.append(whole_word_match(JobListing.title, tw, is_pg))
                arr_or.append(whole_word_match(JobListing.location, tw, is_pg))
            and_clauses.append(or_(*arr_or))
            remaining = pat.sub(" ", remaining)

    # 5. Remaining role / skill / company / location concepts (AND across distinct concepts)
    concepts = _split_remaining_concepts(remaining)
    for concept in concepts:
        c_clause = _build_concept_clause(concept, is_pg)
        if c_clause is not None:
            and_clauses.append(c_clause)

    if and_clauses:
        query = query.filter(and_(*and_clauses))

    # 6. Relevance ranking (exact/prefix title & company first, structured match second, description last)
    primary_term = concepts[0] if concepts else cleaned
    tier0_checks = [
        JobListing.title.ilike(f"{cleaned}%"),
        JobListing.company.ilike(f"{cleaned}%"),
    ]
    if primary_term != cleaned:
        tier0_checks.append(JobListing.title.ilike(f"{primary_term}%"))
    if has_internship_intent:
        tier0_checks.append(
            or_(
                whole_word_match(JobListing.title, "intern", is_pg),
                whole_word_match(JobListing.title, "internship", is_pg),
                JobListing.title.ilike("%កម្មសិក្សា%"),
                JobListing.title.ilike("%ហាត់ការ%"),
            )
        )

    tier1_checks = [
        whole_word_match(JobListing.title, primary_term, is_pg),
        whole_word_match(JobListing.company, primary_term, is_pg),
    ]
    if has_internship_intent:
        tier1_checks.append(func.lower(func.coalesce(JobListing.job_type, "")) == "internship")
    for lvl in detected_levels:
        tier1_checks.append(func.lower(func.coalesce(JobListing.experience_level, "")) == lvl)
    for jt in detected_types:
        tier1_checks.append(func.lower(func.coalesce(JobListing.job_type, "")) == jt)

    tier2_checks = [
        JobListing.skills.any(JobSkill.skill.has(whole_word_match(Skill.name, primary_term, is_pg))),
        whole_word_match(JobListing.job_category, primary_term, is_pg),
        whole_word_match(JobListing.location, primary_term, is_pg),
    ]

    relevance = case(
        (or_(*tier0_checks), 0),
        (or_(*tier1_checks), 1),
        (or_(*tier2_checks), 2),
        else_=3,
    )
    return query, relevance
