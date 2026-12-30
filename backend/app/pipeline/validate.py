"""
backend/app/pipeline/validate.py
================================
Pure Stage 3c (Quality & Completeness Gate) — shared by all sources, ZERO DB access.

Ensures only complete, actionable, real job vacancies enter `job_listings` (and thus
feed MiniLM matching, the mobile app, and the AI career chatbot). Incomplete teasers,
clickbait CTAs, fragment titles, or posts missing descriptions/requirements/apply info
raise `NotAJob("incomplete:<reason>")` so `run.py` records them as `rejected` on
`raw_scraped_jobs` while keeping the raw post immutable and re-runnable (`--rerun`).

Strict module rules:
  - NEVER touches the database.
  - NEVER names a source.
  - Thresholds are dynamically configurable via `settings` env vars.
"""

from __future__ import annotations

import re
from typing import Any, Dict

from app.core.config import settings
from app.pipeline.parsed_post import NotAJob

# Generic teaser / CTA / promo / tender / banner titles that are NOT valid job titles.
_INVALID_TITLE_RE = re.compile(
    r"^(?:"
    r"untitled(?:\s+vacancy|\s+position|\s+job)?|"
    r"apply\s+now[!.:]*|"
    r"click\s+here[!.:]*|"
    r"read\s+more[!.:]*|"
    r"we(?:'re|’re|\s+are)\s+(?:currently\s+|urgently\s+|now\s+)?hiring(?:\s*[!|.:].*|\s*$)|"
    r"now\s+hiring[!.:]*|"
    r"urgent\s+hiring[!.:]*|"
    r"job\s+opportunit(?:y|ies)[!.:]*|"
    r"(?:open|available|current|below|following|various)\s+(?:positions?|vacancies|openings|roles)[!.:]*|"
    r"professionals?\s+for\b.*|"
    r"vacancies[!.:]*|"
    r"your\s+next\s+career\s+opportunit(?:y|ies).*|"
    r"ready\s+(?:for\s+(?:a\s+|your\s+)?(?:new|next)\s+career|to\s+take\s+the\s+next\s+step).*|"
    r"join\s+(?:us\b.*|our\s+.*team.*|[A-Z][A-Za-z0-9&.,'’\-\s]{2,65})|"
    r"follow\s+.+\s+(?:on|to\s+stay|for\s+more).*|"
    r"format\s*[:៖\-–].*|"
    r"(?:strong|retail|driven|passionate|talented|motivated|ambitious|dynamic|dedicated|qualified|experienced|energetic|creative|enthusiastic|proactive|skilled|new)\s+(?:(?:and\s+)?(?:strong|retail|driven|passionate|talented|motivated|ambitious|dynamic|dedicated|qualified|experienced|energetic|creative|enthusiastic|proactive|skilled)\s+)*(?:candidates?|professionals?|individuals?|talents?|team\s+members?|staff|applicants?|people|employees?|leaders)|"
    r".*\bwho\s+are\s+(?:passionate|looking|ready|eager)\b.*|"
    r"and\s+passionate|"
    r"creative\s+and\s+passionate\s+talents?|"
    r"(?:creative|proactive|passionate|dynamic|motivated|dedicated|talented|driven|ambitious|enthusiastic|qualified|experienced|energetic|skilled)(?:(?:\s*,\s*|\s+(?:and|or)\s+)(?:creative|proactive|passionate|dynamic|motivated|dedicated|talented|driven|ambitious|enthusiastic|qualified|experienced|energetic|skilled))+|"
    r"(?:looking|ready|want|interested)\s+.+\?|"
    r"https?://\S+|"
    r"(?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)*(?:\.(?:com|org|net|io|co|kh|works|app|ai|edu|gov))(?:\.kh)?(?:/\S*)?|"
    r"ចុចទីនេះ[!.:]*|"
    r"ដាក់ពាក្យឥឡូវនេះ[!.:]*|"
    r"ឱកាសការងារ[!.:]*|"
    r"រៀបចំប្រវត្តិរូប.*|"
    r"សម្រាប់ព័ត៌មានលម្អិត.*|"
    r"សូមមើលឯកសារភ្ជាប់.*|"
    r"ស្វែងរកការងារថ្មីៗ.*|"
    r"ផ្តល់ជូននូវឱកាសការងារ.*|"
    r"សូមចុច\s*like.*|"
    r"ចុច\s*like.*|"
    r"ជួបគ្នាថ្ងៃស្អែក.*|"
    r"កណ្តាលសប្តាហ៍ហើយ.*|"
    r"តើអ្នកបានដាក់ពាក្យការងារហើយ.*|"
    r"(?:create|build|update)\s+your\s+(?:cv|resume|profile)\b.*|"
    r"(?:call\s+for\s+proposals?|request\s+for\s+(?:proposals?|quotations?)|rfp|rfq|invitation\s+to\s+bid|tender\s+notice)\b.*|"
    r".*\bcareer\s+(?:center|centre|fair|expo)(?:\s*\([^)]*\))?[!.:]*|"
    r".+\bis\s+(?:currently\s+|urgently\s+|now\s+|actively\s+)?(?:hiring|recruiting|seeking|looking\s+for)(?:\s+(?:staff|talents?|candidates?|employees?))?[!.:]*|"
    r".*កំពុងជ្រើសរើសបុគ្គលិក[!.:]*"
    r")$",
    re.IGNORECASE,
)

# Leading conjunction/fragment phrases like "And Talented Individuals", "And Be Part of a Growing Team...", "To Join Our Team"
_FRAGMENT_PREFIX_RE = re.compile(
    r"^(?:(?:and|or|but)\s+\w+.*|(?:with|for|of)\s+\w+(?:\s+\w+){0,3}|(?:to\s+(?:join|work|apply)|be\s+part\s+of)\b.*)$",
    re.IGNORECASE,
)

# Bilingual (English + Khmer) substance signal groups indicating real job details.
# Generic words (hiring, position, company, location, cambodia, apply, vacancy,
# candidate) are intentionally excluded so generic teasers cannot pass.
_SUBSTANCE_GROUPS: Dict[str, re.Pattern[str]] = {
    "responsibilities": re.compile(
        r"\b(?:"
        r"responsibilit(?:y|ies)|duties|job\s+description|key\s+tasks?|"
        r"what\s+you(?:'ll|\s+will)\s+do|scope\s+of\s+work|deliverables?|day[- ]to[- ]day|"
        r"build(?:ing)?|maintain(?:ing)?|coordinate|implement(?:ing)?|analyze|"
        r"supervise|oversee|report\s+to|prepare\s+reports?|assist\s+(?:in|with)|"
        r"design(?:ing)?\s+\w+|develop(?:ing)?\s+\w+|manage(?:ment)?\s+\w+|"
        r"hands[- ]on\s+experience"
        r")\b|"
        r"តួនាទី|ភារកិច្ច|ការទទួលខុសត្រូវ|ផ្នែកលក់|សេវាកម្ម|ប្រវត្តិរូបសង្ខេប",
        re.IGNORECASE,
    ),
    "requirements": re.compile(
        r"\b(?:"
        r"requirement(?:s)?|qualification(?:s)?|qualified|experience|years?\s+of|"
        r"bachelor(?:'s)?|degree|diploma|fresh\s+graduate|graduat(?:e|ed|ing)|"
        r"education|fluent|proficiency|proficient|knowledge\s+of|familiar\s+with|"
        r"background\s+in|must\s+have|preferred"
        r")\b|"
        r"លក្ខខណ្ឌ|តម្រូវការ|បទពិសោធន៍|បរិញ្ញាបត្រ|សញ្ញាបត្រ|ឆ្នាំឡើងទៅ",
        re.IGNORECASE,
    ),
    "skills": re.compile(
        r"\b(?:"
        r"skills?|competenc(?:y|ies)|python|javascript|typescript|react|flutter|dart|"
        r"java|kotlin|swift|sql|postgresql|mysql|docker|git|rest\s+api|html|css|"
        r"excel|word|powerpoint|accounting|audit|marketing|seo|photoshop|illustrator|"
        r"figma|english|khmer|chinese|ielts|toefl|teaching|operations|admin(?:istration)?|"
        r"sales|customer\s+service|finance|human\s+resources|script\s+edit(?:or|ing)|"
        r"video\s+edit(?:or|ing)|personal\s+assistant|salon\s+manager"
        r")\b|"
        r"ជំនាញ|ភាសាអង់គ្លេស|ភាសាចិន|កុំព្យូទ័រ",
        re.IGNORECASE,
    ),
    "compensation": re.compile(
        r"\b(?:"
        r"salary|salaries|compensation|negotiable|benefit(?:s)?|allowance|bonus|"
        r"nssf|insurance|annual\s+leave|incentive|commission|per\s+month|/\s*month|"
        r"usd|\$\s*\d{2,4}"
        r")\b|"
        r"ប្រាក់ខែ|ប្រាក់បៀវត្ស|អត្ថប្រយោធន៍|ប្រាក់ឧបត្ថម្ភ|ធានារ៉ាប់រង|រ៉ាប់រង|បសស|បំណាច់ឆ្នាំ|អតីតភាព|ចំណូល",
        re.IGNORECASE,
    ),
    "schedule": re.compile(
        r"\b(?:"
        r"full[- ]?time|part[- ]?time|intern(?:ship)?|contract|remote|hybrid|on[- ]?site|"
        r"working\s+(?:hours?|days?)|work\s+schedule|"
        r"monday\s*(?:to|-|–)\s*(?:friday|saturday)|deadline|closing\s+date"
        r")\b|"
        r"ម៉ោងធ្វើការ|ពេញម៉ោង|ក្រៅម៉ោង|កម្មសិក្សា|ហាត់ការ|ប្រចាំខេត្ត|ប្រចាំថ្ងៃ|ច័ន្ទ\s*[-–]\s*(?:សុក្រ|សៅរ៍)|ផុតកំណត់",
        re.IGNORECASE,
    ),
}

_PLACEHOLDER_COMPANIES = {
    "cambodia hiring organization",
    "hiring organization",
}
_GENERIC_JOB_CATEGORIES = {"", "general", "other", "unknown"}
_DEFAULT_JOB_TYPES = {"", "full_time", "full-time"}
_DEFAULT_EXPERIENCE_LEVELS = {"", "entry"}

_TOKEN_RE = re.compile(r"[\w\u1780-\u17ff]+", re.UNICODE)


def _meaningful_word_count(text: str) -> int:
    """Count meaningful words/tokens (handles both space-separated English and Khmer)."""
    tokens = _TOKEN_RE.findall(text or "")
    # Khmer text doesn't always use ASCII spaces between words, so count long Khmer runs proportionally.
    count = 0
    for tok in tokens:
        if any("\u1780" <= ch <= "\u17ff" for ch in tok) and len(tok) > 10:
            count += max(2, len(tok) // 6)
        else:
            count += 1
    return count


def validate_job_values(values: Dict[str, Any]) -> Dict[str, Any]:
    """
    Validate a normalized+linked `job_listings` values dict before deduplication & save.

    Raises `NotAJob("incomplete:<reason>")` when a job fails any required criterion.
    Returns `values` unchanged when valid.
    """
    if not getattr(settings, "JOB_QUALITY_GATE_ENABLED", True):
        return values

    title = str(values.get("title") or "").strip()
    description = str(values.get("description") or "").strip()
    company = str(values.get("company") or "").strip()
    location = str(values.get("normalized_location") or values.get("location") or "").strip()
    skills = values.get("skill_ids") or values.get("skills") or []

    # 1. Valid real job title
    if len(title) < 4:
        raise NotAJob(
            "incomplete:invalid_title",
            detail=f"title too short ({len(title)}/4 chars): '{title}'",
        )
    if _INVALID_TITLE_RE.match(title):
        raise NotAJob(
            "incomplete:invalid_title",
            detail=f"generic/CTA banner is not a specific job title: '{title[:60]}'",
        )
    if _FRAGMENT_PREFIX_RE.match(title):
        raise NotAJob(
            "incomplete:invalid_title",
            detail=f"broken fragment title: '{title[:60]}'",
        )
    if company and company.lower() not in _PLACEHOLDER_COMPANIES and title.lower() == company.lower():
        raise NotAJob(
            "incomplete:invalid_title",
            detail=f"title duplicates company name only: '{title[:60]}'",
        )

    # 2. Clear, non-trivial description (not just repeating the title)
    min_chars = max(20, int(getattr(settings, "JOB_MIN_DESCRIPTION_CHARS", 50)))
    min_words = max(4, int(getattr(settings, "JOB_MIN_DESCRIPTION_WORDS", 8)))
    word_count = _meaningful_word_count(description)
    if len(description) < min_chars or word_count < min_words:
        raise NotAJob(
            "incomplete:description_too_short",
            detail=f"chars={len(description)}/{min_chars}, words={word_count}/{min_words}",
        )

    if description.lower() == title.lower():
        raise NotAJob(
            "incomplete:description_matches_title_only",
            detail="description repeats the title verbatim with no job details",
        )

    # 3. Job substance (must have distinct signal groups, not just generic teaser words)
    min_signals = max(1, int(getattr(settings, "JOB_QUALITY_MIN_SIGNALS", 2)))
    matched_groups = [name for name, pattern in _SUBSTANCE_GROUPS.items() if pattern.search(description)]
    missing_groups = [name for name in _SUBSTANCE_GROUPS.keys() if name not in matched_groups]
    group_count = len(matched_groups)
    has_direct_contact = any(
        bool(str(values.get(k) or "").strip())
        for k in ("apply_email", "apply_phone", "apply_telegram")
    )
    has_named_company = bool(company) and company.lower() not in _PLACEHOLDER_COMPANIES
    app_url_val = str(values.get("application_url") or "").strip()
    src_url_val = str(values.get("source_url") or "").strip()
    apply_url_val = app_url_val or src_url_val
    has_external_apply_url = apply_url_val.startswith(("http://", "https://"))
    has_distinct_apply_portal = (
        app_url_val.startswith(("http://", "https://"))
        and bool(src_url_val)
        and app_url_val.rstrip("/") != src_url_val.rstrip("/")
    )
    has_external_post_id = bool(str(values.get("source_post_id") or "").strip())
    desc_low = description.lower()
    # Structured external job-portal summary card OR official employer post linking directly
    # to its career portal (verified post ID + clickable external apply URL + named employer
    # + concrete location).
    is_verified_portal_card = (
        has_external_post_id
        and has_external_apply_url
        and has_named_company
        and bool(location)
        and (
            ("position:" in desc_low and "company:" in desc_low)
            or has_distinct_apply_portal
        )
    )
    # Short real bilingual captions (e.g. concise social posts with Title + Named Company + Direct Contact
    # + >= 1 real substance signal) pass with honest NULLs for unstated optional fields.
    has_substance = (
        group_count >= min_signals
        or (len(skills) >= 1 and group_count >= 1)
        or (group_count >= 1 and has_direct_contact and has_named_company)
        or is_verified_portal_card
    )
    if not has_substance:
        matched_str = ", ".join(matched_groups) if matched_groups else "none"
        missing_str = ", ".join(missing_groups)
        raise NotAJob(
            "incomplete:missing_job_details",
            detail=(
                f"signals={group_count}/{min_signals} (matched: {matched_str}; "
                f"missing: {missing_str}; skills={len(skills)}, "
                f"named_company={'yes' if has_named_company else 'no'}, "
                f"direct_contact={'yes' if has_direct_contact else 'no'})"
            ),
        )

    # 4. Actionable apply path (at least one URL or contact channel)
    has_apply_channel = any(
        bool(str(values.get(k) or "").strip())
        for k in ("application_url", "source_url", "apply_email", "apply_phone", "apply_telegram")
    )
    if not has_apply_channel:
        raise NotAJob(
            "incomplete:no_apply_channel",
            detail="missing all apply paths (application_url, source_url, email, phone, or chat handle)",
        )

    # 5. Structured metadata completeness (require >= 1 real non-default attribute)
    job_category = str(values.get("job_category") or "").strip().lower()
    job_type = str(values.get("job_type") or "").strip().lower()
    exp_level = str(values.get("experience_level") or "").strip().lower()
    has_metadata = any(
        [
            bool(skills),
            bool(location),
            bool(company) and company.lower() not in _PLACEHOLDER_COMPANIES,
            values.get("salary_min") is not None or values.get("salary_max") is not None,
            job_category not in _GENERIC_JOB_CATEGORIES,
            job_type not in _DEFAULT_JOB_TYPES,
            exp_level not in _DEFAULT_EXPERIENCE_LEVELS,
        ]
    )
    if not has_metadata:
        raise NotAJob(
            "incomplete:insufficient_metadata",
            detail=(
                f"no concrete metadata (skills=0, location=none, "
                f"company='{company or 'none'}', salary=null, "
                f"category='{job_category or 'unknown'}')"
            ),
        )

    return values
