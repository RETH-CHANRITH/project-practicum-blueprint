"""
backend/app/pipeline/sources/telegram/parse.py
==============================================
Pure Stage 2 (Parse) for Telegram raw posts.

Strict module rules:
  - Reads ONLY `raw.raw_text` and `raw.raw_payload` (never touches the DB).
  - Returns `ParsedPost` in the post's OWN words (no cleaning/standardizing,
    unknown `posted`, `salary`, `deadline`, and `location` stay `None`).
  - Raises `NotAJob("reason")` to reject non-job posts (including scholarships,
    volunteering-only posts, image-only posts without Vision, and ads).
  - Optional Hybrid Gemini Flash Vision (`TELEGRAM_AI_MODE=hybrid|ai_full`)
    reads Telegram poster images ONLY when Gemini is enabled AND a post has an
    `image_url` while missing a specific role title, salary, or location.
"""

from __future__ import annotations

import re
from typing import List, Optional

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.telegram_vision import (
    extract_telegram_job_with_vision,
    get_telegram_ai_mode,
    is_telegram_vision_available,
)
from app.pipeline.tools.text_rules import (
    extract_contacts_list,
    extract_location_hint,
    extract_raw_deadline_hint,
    extract_raw_salary_hint,
    extract_urls,
)

# Leading decorative emojis/bullets/guillemets/zero-width spaces stripped before matching
_LEADING_DECOR_RE = re.compile(
    r"^[\s\u200b\ufeff\u2600-\u27BF\U0001F300-\U0001FAFF•▪▫●○◆◇▶►➤✓✔✅📌📍📩📧📞☎💼📣🚀🤩🎓⚙️🔥⭐✨«»\-–—:|]+"
)
_TRAILING_DECOR_RE = re.compile(
    r"[\s\u200b\ufeff\u2600-\u27BF\U0001F300-\U0001FAFF•▪▫●○◆◇✓✔✅📌📍📣🚀🤩🎓⚙️🔥⭐✨«»!:\-–—|]+$"
)

_POSITION_LINE_RE = re.compile(
    r"^(?:position|job\s*title|role|vacancy|តួនាទី|មុខតំណែង)\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_KHMER_HIRING_ROLE_LINE_RE = re.compile(
    r"^(?:ពួកគេ)?កំពុងជ្រើសរើស(?:តួនាទី|មុខតំណែង)?\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_KHMER_INTERN_COMPANY_RE = re.compile(
    r"^ឱកាសការងារ(?:ហាត់ការ)?(?:ពី|របស់)?ក្រុមហ៊ុន\s*[:៖\-–]?\s*(.+)$",
    re.IGNORECASE,
)
_KHMER_GENERIC_COMPANY_HIRING_RE = re.compile(
    r"^([A-Za-z0-9\u1780-\u17ff][A-Za-z0-9\u1780-\u17ff&.,'’()/\-\s«»]{1,75}?)\s*"
    r"(?:កំពុងជ្រើសរើសបុគ្គលិក|ត្រូវការ(?:ជ្រើសរើស)?បុគ្គលិក)"
    r"(?:ថ្មី|បន្ទាន់|បន្ថែម|ជាច្រើននាក់)?(?:ផ្នែក|លើមុខតំណែងដូចខាងក្រោម)?\s*[:៖!.\s]*$",
    re.IGNORECASE,
)
_GROW_CAREER_BANNER_RE = re.compile(
    r"^(?:grow\s+your\s+career\s+with|build\s+your\s+career\s+at|join\s+our\s+team\s+at)\s+(.+?)[!.\s]*$",
    re.IGNORECASE,
)
_OFFICIAL_CHANNEL_COMPANIES = {
    "@ababankcareer": "ABA Bank",
    "@lolccareers": "LOLC Cambodia",
    "@cmsmcareers": "Chip Mong Supermarket",
}
_KHMER_NON_TITLE_PREFIX_RE = re.compile(
    r"^(?:អត្ថប្រយោជន៍|បំណាច់ឆ្នាំ|លុយអតីតភាព|រ៉ាប់រង|លក្ខខណ្ឌ|តម្រូវការ|"
    r"ដាក់ពាក្យ|តេលេក្រាម|ទីតាំង|ចំពោះបេក្ខជន|ប្រភព|តាមដាន|ទំនាក់ទំនង|"
    r"កម្រិតវប្បធម៌|ទទួលបានប្រាក់ខែ|មានមធ្យោបាយ)",
)
_COMPANY_LINE_RE = re.compile(
    r"^(?:company|organization|employer|ក្រុមហ៊ុន)\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_LOCATION_LINE_RE = re.compile(
    r"^(?:location|place|work\s*location|ទីតាំង(?:រោងចក្រ|ការងារ)?)\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_AT_COMPANY_RE = re.compile(
    r"\bat\s+([A-Z][A-Za-z0-9&.,'’\-\s]{2,60}?)(?:\s+in\b|\s*[-|•\n]|$)"
)
_COMPANY_HIRING_ROLE_RE = re.compile(
    r"^([A-Za-z0-9][A-Za-z0-9&.,'’()/\-\s]{1,80}?)\s+is\s+"
    r"(?:currently\s+|urgently\s+|now\s+|actively\s+)?"
    r"(?:seeking|hiring|looking\s+for|recruiting)\s+"
    r"(?:for\s+)?(?:a\s+|an\s+|\d+\s+)?(.+?)"
    r"(?:\s+candidates?\b|\s+to\s+join\b|\s+in\s+[A-Z]|[!.\n]|$)",
    re.IGNORECASE,
)
_COMPANY_URGENTLY_SEEKS_RE = re.compile(
    r"^([A-Za-z0-9][A-Za-z0-9&.,'’()/\-\s]{1,80}?)\s+"
    r"(?:urgently\s+|currently\s+|now\s+|actively\s+)?"
    r"(?:seeks|hires|recruits)\s+"
    r"(?:for\s+)?(?:a\s+|an\s+|\d+\s+)?(.+?)"
    r"(?:\s+candidates?\b|\s+to\s+join\b|\s+in\s+[A-Z]|[!.\n]|$)",
    re.IGNORECASE,
)
_WE_HIRING_ROLE_RE = re.compile(
    r"^(?:.*?)(?:we(?:'re|’re|\s+are))\s+(?:currently\s+|urgently\s+|now\s+|actively\s+)?"
    r"(?:seeking|hiring|looking\s+for|recruiting)\s+"
    r"(?:for\s+)?(?:a\s+|an\s+|\d+\s+)?(.+?)"
    r"(?:\s+candidates?\b|\s+to\s+join\b|\s+in\s+[A-Z]|[!.\n]|$)",
    re.IGNORECASE,
)
_GENERIC_TEASER_TITLE_RE = re.compile(
    r"^(?:exciting\s+job\s+opportunit(?:y|ies).*|job\s+opportunit(?:y|ies).*|"
    r"your\s+next\s+career\s+opportunit(?:y|ies).*|"
    r"join\s+.+\s+and\s+become\s+part\s+of\s+.*|"
    r"join\s+our\s+(?:growing\s+|dynamic\s+|amazing\s+)?team.*|"
    r"ready\s+(?:for\s+(?:a\s+|your\s+)?(?:new|next)\s+career|to\s+take\s+the\s+next\s+step).*|"
    r"grow\s+your\s+career\s+with.*|"
    r"follow\s+.+\s+(?:on|to\s+stay|for\s+more).*|"
    r"we(?:'re|’re|\s+are)\s+(?:currently\s+|urgently\s+|now\s+)?hiring(?:\s*[!|].*|\s*$)|"
    r"(?:now|urgently?)\s+hiring(?:\s*[!|].*|\s*$)|"
    r"apply\s+now[:!]?|how\s+to\s+apply[:!]?|"
    r"(?:open|available|current)\s+(?:positions?|vacancies|openings|roles)(?:\s*[:៖\-–].*|\s*$)|"
    r"vacancies(?:\s*[:៖\-–].*|\s*$)|"
    r"(?:send|submit)\s+your\s+(?:cv|resume).*|"
    r"telegram\s*[:៖\-–]?.*|email\s*[:៖\-–]?.*|tel\s*[:៖\-–]?.*|phone\s*[:៖\-–]?.*|"
    r"channel(?:\s*[:៖\-–].*|\s*$)|linkedin(?:\s*[:៖\-–].*|\s*$)|"
    r"facebook(?:\s*[:៖\-–].*|\s*$)|website(?:\s*[:៖\-–].*|\s*$)|"
    r"contact(?:\s+us)?\s*[:៖\-–]?.*|https?://.*|"
    r"(?:(?:and|or)\s+)?(?:(?:driven|passionate|talented|motivated|ambitious|dynamic|dedicated|"
    r"qualified|experienced|energetic|creative|enthusiastic|proactive|skilled|new)\s+(?:and\s+)?)*"
    r"(?:candidates?|professionals?|individuals?|talents?|team\s+members?|staff|applicants?|people|employees?)|"
    r"ឱកាសការងារ(?:បន្ទាន់|ហាត់ការ|ពី.*)?.*|ដំណឹងជ្រើសរើសបុគ្គលិក.*|សូមតាមដាន.*|"
    r"\[?\s*internship\s+opportunity\s*\]?|"
    r"looking\s+to\s+gain\s+hands[- ]on\s+experience.*)$",
    re.IGNORECASE,
)
_HIRING_SIGNAL_RE = re.compile(
    r"\b(?:hiring|vacancy|vacancies|position|apply|cv|resume|salary|intern|internship|"
    r"developer|engineer|accountant|manager|officer|executive|designer|analyst|specialist|"
    r"assistant|coordinator|recruiting|recruitment|full[- ]?time|part[- ]?time|teacher|sales)\b|"
    r"ជ្រើសរើស|ដាក់ពាក្យ|ប្រាក់ខែ|តួនាទី|មុខតំណែង|ក្រុមហ៊ុន|ហាត់ការ|បុគ្គលិក",
    re.IGNORECASE,
)
_NON_JOB_RE = re.compile(
    r"\b(?:unpaid\s+volunteer|happy\s+khmer\s+new\s+year|merry\s+christmas|giveaway|scholarship\s+announcement)\b",
    re.IGNORECASE,
)
_VOLUNTEERING_ONLY_RE = re.compile(
    r"(?:\[\s*volunteering\s+opportunity\s*\]|\bvolunteering\s+opportunity\b|\bvolunteer\s+opportunity\b|\bunpaid\s+volunteer\b)",
    re.IGNORECASE,
)
# Scholarships, study-abroad tuition grants, and academic fellowships (NOT job vacancies)
_SCHOLARSHIP_HEADER_RE = re.compile(
    r"(?:\bscholarships?\b|\bcsc\s+type\s+[ab]\b|\bchinese\s+government\s+scholarship\b|"
    r"#chinascholarship|\bfully\s+funded\b.*\b(?:master|phd|bachelor|degree|tuition|programme|program)\b|"
    r"\bfull\s+tuition\s+and\s+accommodation\b|\bmaster(?:'s|’s)?\s+and\s+phd\s+program(?:me)?s?\b|"
    r"អាហារូបករណ៍)",
    re.IGNORECASE,
)
_SCHOLARSHIP_JOB_ROLE_RE = re.compile(
    r"\b(?:scholarship\s+(?:officer|coordinator|manager|specialist|assistant|advisor|admin))\b",
    re.IGNORECASE,
)
# Non-job youth programs, academic fellowships, contests, and free workshops/seminars
_NON_JOB_OPPORTUNITY_RE = re.compile(
    r"(?:\b(?:youth|student|cultural)\s+exchange\s+program(?:me)?s?\b|"
    r"\byouth\s+summit\b|\bsummer\s+camp\b|\bstudy\s+tour\b|"
    r"\b(?:yseali|fulbright|chevening|academic|leadership)\s+fellowships?\b|"
    r"\b(?:essay|writing|pitch|business\s+plan|photo|video|coding)\s+(?:competition|contest)\b|"
    r"\bhackathon\b|\bfree\s+(?:\d+[- ]day\s+)?(?:workshop|webinar|seminar|training\s+course)\b|"
    r"កម្មវិធីផ្លាស់ប្តូរ(?:ការសិក្សា|យុវជន)|សិក្ខាសាលា(?:ឥតគិតថ្លៃ)?|ការប្រកួតប្រជែង)",
    re.IGNORECASE,
)
_REAL_ROLE_ALLOWLIST_RE = re.compile(
    r"\b(?:workshop\s+(?:mechanic|technician|supervisor|manager|engineer|coordinator)|"
    r"training\s+(?:officer|coordinator|manager|specialist|assistant)|"
    r"event\s+(?:coordinator|manager|officer|planner|executive)|"
    r"fellowship\s+(?:coordinator|officer|manager))\b",
    re.IGNORECASE,
)
# Channel/footer promotional bot handles that are NEVER employer apply contacts
_PROMO_BOT_HANDLES = {
    "@fourpaidappbot",
    "@cambojobchinese",
    "@cbjobopportunity",
    "@internshipscambodia",
    "@opportunityforcambodia",
    "@jobifyworks",
}


def _strip_decor(line: str) -> str:
    cleaned = _LEADING_DECOR_RE.sub("", (line or "").strip())
    return _TRAILING_DECOR_RE.sub("", cleaned).strip()


def _filter_employer_contacts(contacts: List[str], channel_name: str = "") -> List[str]:
    ch_low = (channel_name or "").strip().lower()
    if ch_low and not ch_low.startswith("@"):
        ch_low = f"@{ch_low}"
    out: List[str] = []
    for item in contacts:
        val = (item or "").strip()
        if not val:
            continue
        low = val.lower()
        if low.startswith("@"):
            if low in _PROMO_BOT_HANDLES or low == ch_low or low.endswith("bot"):
                continue
        if val not in out:
            out.append(val)
    return out


def _is_scholarship_non_job(text: str, title: Optional[str]) -> bool:
    if title and _SCHOLARSHIP_JOB_ROLE_RE.search(title):
        return False
    if _SCHOLARSHIP_JOB_ROLE_RE.search(text[:300]):
        return False
    return bool(_SCHOLARSHIP_HEADER_RE.search(text))


def _is_non_job_opportunity(text: str, title: Optional[str]) -> bool:
    """Detect exchange programs, academic fellowships, contests, and free workshops
    without falsely rejecting real paid roles like Workshop Technician or Training Officer."""
    header = (title or "") + "\n" + (text or "")[:360]
    if _REAL_ROLE_ALLOWLIST_RE.search(header):
        return False
    return bool(_NON_JOB_OPPORTUNITY_RE.search(header))


def _merge_vision_extraction(
    *,
    vision: dict,
    title: Optional[str],
    company: Optional[str],
    location: Optional[str],
    salary: Optional[str],
    deadline: Optional[str],
    job_type: Optional[str],
    work_arrangement: Optional[str],
    experience_level: Optional[str],
    contacts: List[str],
    description: str,
    channel_name: str,
) -> tuple[
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    List[str],
    str,
]:
    if vision.get("is_job") is False:
        reason = str(vision.get("rejection_reason") or "non_job_announcement").strip()
        raise NotAJob(reason[:120])

    v_title = (str(vision.get("title") or "").strip()) or None
    v_company = (str(vision.get("company") or "").strip()) or None
    v_location = (str(vision.get("location") or "").strip()) or None
    v_salary = (str(vision.get("salary") or "").strip()) or None
    v_deadline = (str(vision.get("deadline") or "").strip()) or None
    v_job_type = (str(vision.get("job_type") or "").strip()) or None
    v_work_arr = (str(vision.get("work_arrangement") or "").strip()) or None
    v_exp = (str(vision.get("experience_level") or "").strip()) or None
    v_openings = vision.get("openings")
    v_skills = vision.get("skills") if isinstance(vision.get("skills"), list) else []
    v_contacts = vision.get("contacts") if isinstance(vision.get("contacts"), list) else []
    v_details = (str(vision.get("extra_details") or "").strip()) or None

    if not title and v_title:
        title = v_title
    if not company and v_company:
        company = v_company
    if not location and v_location:
        location = v_location
    if not salary and v_salary:
        salary = v_salary
    if not deadline and v_deadline:
        deadline = v_deadline
    if not job_type and v_job_type:
        job_type = v_job_type
    if not work_arrangement and v_work_arr:
        work_arrangement = v_work_arr
    if not experience_level and v_exp:
        experience_level = v_exp

    merged_contacts = list(contacts)
    for c in _filter_employer_contacts([str(x) for x in v_contacts], channel_name):
        if c not in merged_contacts:
            merged_contacts.append(c)

    extra_lines: List[str] = []
    if v_title and v_title.lower() not in description.lower():
        extra_lines.append(f"Position: {v_title}")
    if isinstance(v_openings, int) and v_openings > 1:
        extra_lines.append(f"Openings: {v_openings} positions")
    if v_salary and v_salary.lower() not in description.lower():
        extra_lines.append(f"Salary: {v_salary}")
    if v_location and v_location.lower() not in description.lower():
        extra_lines.append(f"Location: {v_location}")
    if v_skills:
        skill_str = ", ".join(str(s).strip() for s in v_skills if str(s).strip())
        if skill_str:
            extra_lines.append(f"Skills: {skill_str}")
    if v_details and v_details.lower() not in description.lower():
        extra_lines.append(v_details)

    if extra_lines:
        base_desc = "" if description.strip() == "[image only]" else description.strip()
        suffix = "\n".join(extra_lines)
        description = f"{base_desc}\n\n{suffix}".strip() if base_desc else suffix

    return (
        title,
        company,
        location,
        salary,
        deadline,
        job_type,
        work_arrangement,
        experience_level,
        merged_contacts,
        description,
    )


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Find the fields in `raw.raw_text` and `raw.raw_payload`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    text = (raw.raw_text or "").strip()
    image_url = (payload.get("image_url") or "").strip() or None
    has_image = bool(payload.get("has_image") or image_url)
    channel_name = (raw.source_name or payload.get("channel") or "").strip()

    is_image_only = has_image and (not text or text == "[image only]" or len(text) < 20)
    if is_image_only and not (image_url and is_telegram_vision_available()):
        raise NotAJob("image only")
    if not is_image_only and len(text) < 20:
        raise NotAJob("text_too_short")

    # Early strict rejection of scholarships & non-job opportunities (exchange/fellowship/contest/workshop)
    if not is_image_only and _is_scholarship_non_job(text, (raw.raw_title or "").strip() or None):
        raise NotAJob(
            "scholarship_not_a_job",
            detail="matched scholarship/tuition grant announcement (not a paid job vacancy)",
        )
    if not is_image_only and _is_non_job_opportunity(text, (raw.raw_title or "").strip() or None):
        raise NotAJob(
            "non_job_opportunity",
            detail="matched youth exchange, fellowship, competition, or free workshop (not a paid job vacancy)",
        )

    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    clean_lines = [_strip_decor(ln) for ln in lines]
    title: Optional[str] = (raw.raw_title or "").strip() or None
    company: Optional[str] = (raw.raw_company or "").strip() or None
    location: Optional[str] = (raw.raw_location or "").strip() or None
    job_type: Optional[str] = (raw.raw_job_type or "").strip() or None
    work_arrangement: Optional[str] = (raw.raw_work_arrangement or "").strip() or None
    experience_level: Optional[str] = (raw.raw_experience_level or "").strip() or None
    generic_khmer_headline_seen = False

    # Pass 1: Explicit English & Khmer labeled lines (plus emoji-prefixed role/location lines)
    for idx, cln in enumerate(clean_lines[:16]):
        raw_ln = lines[idx] if idx < len(lines) else ""
        # Standalone 💼 / 📍 emoji lines (e.g. ABA Bank official channel puts emoji on its own line)
        if not cln and raw_ln:
            nxt = next((c for c in clean_lines[idx + 1 : idx + 3] if c), "")
            if "💼" in raw_ln and not title and nxt and not _GENERIC_TEASER_TITLE_RE.match(nxt) and not _KHMER_NON_TITLE_PREFIX_RE.match(nxt):
                title = nxt
            elif (
                "📍" in raw_ln
                and not location
                and nxt
                and len(nxt) <= 90
                and nxt.lower() not in ("location", "place", "work location", "ទីតាំង", "ទីតាំងការងារ")
            ):
                location = nxt
            continue
        if not cln:
            continue
        m_grow = _GROW_CAREER_BANNER_RE.match(cln)
        if m_grow:
            if not company:
                company = _strip_decor(m_grow.group(1))
            continue
        if not title:
            m_pos = _POSITION_LINE_RE.match(cln)
            if m_pos:
                title = _strip_decor(m_pos.group(1))
        if not title:
            m_kh_role = _KHMER_HIRING_ROLE_LINE_RE.match(cln)
            if m_kh_role:
                role_part = m_kh_role.group(1).strip()
                if "|" in role_part:
                    left, right = [p.strip() for p in role_part.split("|", 1)]
                    title = _strip_decor(left)
                    if not location and right:
                        location = _strip_decor(right)
                else:
                    title = _strip_decor(role_part)
        if not company:
            m_comp = _COMPANY_LINE_RE.match(cln)
            if m_comp:
                company = _strip_decor(m_comp.group(1))
        if not company:
            m_kh_intern = _KHMER_INTERN_COMPANY_RE.match(cln)
            if m_kh_intern:
                company = _strip_decor(m_kh_intern.group(1))
                if not job_type and "ហាត់ការ" in cln:
                    job_type = "internship"
        m_kh_gen = _KHMER_GENERIC_COMPANY_HIRING_RE.match(cln)
        if m_kh_gen:
            if not company:
                company = _strip_decor(m_kh_gen.group(1))
            generic_khmer_headline_seen = True
            # If the banner explicitly ends with colon (`៖` / `:`), the very next clean line
            # often names the specific role (e.g. "» Sport Instructor (Part Time)«" or "១. ប្រធានផ្នែកលក់").
            if not title and (raw_ln.rstrip().endswith("៖") or raw_ln.rstrip().endswith(":")):
                nxt = next((c for c in clean_lines[idx + 1 : idx + 3] if c), "")
                nxt_norm = re.sub(r"^(?:[១-៩0-9]+[.)]\s*)", "", nxt).strip()
                if (
                    nxt_norm
                    and 3 <= len(nxt_norm) <= 95
                    and not _GENERIC_TEASER_TITLE_RE.match(nxt_norm)
                    and not _KHMER_NON_TITLE_PREFIX_RE.match(nxt_norm)
                ):
                    title = nxt_norm
                    generic_khmer_headline_seen = False
        if not location:
            m_loc = _LOCATION_LINE_RE.match(cln)
            if m_loc:
                location = _strip_decor(m_loc.group(1))

    # Pass 2: Natural English hiring sentences ("<Company> is seeking <Title>", "We're looking for <Title>")
    if not title or not company:
        for cln in clean_lines[:10]:
            if not cln:
                continue
            m_hire = _COMPANY_HIRING_ROLE_RE.match(cln) or _COMPANY_URGENTLY_SEEKS_RE.match(cln)
            if m_hire:
                cand_comp = _strip_decor(m_hire.group(1))
                cand_role = _strip_decor(m_hire.group(2))
                cand_role = re.sub(r"^(?:to\s+hire|to\s+recruit|hiring)\s+", "", cand_role, flags=re.IGNORECASE).strip()
                cand_role = re.sub(
                    r"^(?:(?:an?\s+)?(?:enthusiastic|passionate|motivated|dynamic|dedicated|qualified|experienced|talented|driven|ambitious)\s+(?:and\s+)?)+",
                    "",
                    cand_role,
                    flags=re.IGNORECASE,
                ).strip()
                cand_role = re.sub(r"^(?:and|or)\s+", "", cand_role, flags=re.IGNORECASE).strip()
                cand_role = re.sub(r"\s+candidates?$", "", cand_role, flags=re.IGNORECASE).strip()
                if not company and len(cand_comp) >= 2:
                    company = cand_comp
                if (
                    not title
                    and len(cand_role) >= 3
                    and not _GENERIC_TEASER_TITLE_RE.match(cand_role)
                ):
                    title = cand_role
                if title and company:
                    break
            elif not title and not _GENERIC_TEASER_TITLE_RE.match(cln):
                m_we = _WE_HIRING_ROLE_RE.match(cln)
                if m_we:
                    cand_role = _strip_decor(m_we.group(1))
                    cand_role = re.sub(r"\s+candidates?$", "", cand_role, flags=re.IGNORECASE).strip()
                    if len(cand_role) >= 3 and not _GENERIC_TEASER_TITLE_RE.match(cand_role):
                        title = cand_role

    if not company:
        ch_key = channel_name.lower() if channel_name.startswith("@") else f"@{channel_name.lower()}"
        if ch_key in _OFFICIAL_CHANNEL_COMPANIES:
            company = _OFFICIAL_CHANNEL_COMPANIES[ch_key]

    # Pass 3: Fallback short headline (strictly skips generic Khmer/English hiring banners,
    # company-only lines, and benefit/contact lines so random bullets never become fake job titles)
    if not title and clean_lines and not is_image_only and not generic_khmer_headline_seen:
        comp_low = (company or "").strip().lower()
        for cln in clean_lines[:6]:
            if not cln:
                continue
            if comp_low and cln.strip().lower() == comp_low:
                continue
            if _KHMER_GENERIC_COMPANY_HIRING_RE.match(cln) or _KHMER_INTERN_COMPANY_RE.match(cln):
                generic_khmer_headline_seen = True
                continue
            alnum_len = len(re.sub(r"[\W_]+", "", cln))
            word_count = len(cln.split())
            if (
                alnum_len >= 3
                and len(cln) <= 95
                and word_count <= 12
                and not re.match(r"^(?:and|or|but|where|if|when|to\s+join|be\s+part\s+of)\b", cln, re.IGNORECASE)
                and not _GENERIC_TEASER_TITLE_RE.match(cln)
                and not re.match(
                    r"^(?:អត្ថប្រយោជន៍|បំណាច់ឆ្នាំ|លុយអតីតភាព|រ៉ាប់រង|លក្ខខណ្ឌ|តម្រូវការ|"
                    r"ដាក់ពាក្យ|តេលេក្រាម|ទីតាំង|ចំពោះបេក្ខជន|ប្រភព|តាមដាន)",
                    cln,
                )
            ):
                title = cln
                break

    if not company and not is_image_only:
        m_at = _AT_COMPANY_RE.search(lines[0] if lines else text[:200])
        if m_at:
            company = m_at.group(1).strip()

    contacts = _filter_employer_contacts(extract_contacts_list(text), channel_name)
    salary = (raw.raw_salary or "").strip() or extract_raw_salary_hint(text)
    deadline = (raw.raw_deadline or "").strip() or extract_raw_deadline_hint(text)
    if not location and not is_image_only:
        location = extract_location_hint(text)

    # Reject clear non-jobs before invoking optional Vision AI
    header_slice = "\n".join(lines[:3])
    if _VOLUNTEERING_ONLY_RE.search(header_slice) and not re.search(
        r"\bintern(?:ship)?\b", header_slice, re.IGNORECASE
    ):
        raise NotAJob(
            "volunteering_not_a_job",
            detail="unpaid volunteering post with no internship or paid job role",
        )
    if _NON_JOB_RE.search(text) and not contacts:
        raise NotAJob(
            "non_job_announcement",
            detail="holiday greeting, promo, or channel notice without employer apply contact",
        )

    # Stage 2 Hybrid AI Vision Rescue (ONLY when Gemini is enabled + configured):
    #   - "hybrid": calls Vision ONLY when a poster image is present AND the caption
    #     is missing a real role title (e.g. generic Khmer headline or image-only),
    #     cutting Gemini API usage by ~80% and avoiding rate limits.
    #   - "ai_full": calls Vision on any Telegram post to enrich optional fields too.
    ai_mode = get_telegram_ai_mode()
    needs_vision = (
        ai_mode == "ai_full"
        or (
            ai_mode == "hybrid"
            and bool(image_url)
            and (not title or is_image_only or generic_khmer_headline_seen)
        )
    )
    description = text
    if needs_vision and is_telegram_vision_available():
        vision_data = extract_telegram_job_with_vision(text, image_url=image_url)
        if vision_data:
            (
                title,
                company,
                location,
                salary,
                deadline,
                job_type,
                work_arrangement,
                experience_level,
                contacts,
                description,
            ) = _merge_vision_extraction(
                vision=vision_data,
                title=title,
                company=company,
                location=location,
                salary=salary,
                deadline=deadline,
                job_type=job_type,
                work_arrangement=work_arrangement,
                experience_level=experience_level,
                contacts=contacts,
                description=description,
                channel_name=channel_name,
            )

    if is_image_only and (not title or description.strip() == "[image only]"):
        raise NotAJob("image only")
    if _is_scholarship_non_job(description, title):
        raise NotAJob("scholarship_not_a_job")
    if _is_non_job_opportunity(description, title):
        raise NotAJob("non_job_opportunity")
    if not contacts and not company and not _HIRING_SIGNAL_RE.search(description):
        raise NotAJob("no_hiring_signal")
    if not title or len(title.strip()) < 3:
        raise NotAJob("missing_job_title")

    app_url, comp_url = extract_urls(description, raw.source_url)
    posted = (
        raw.raw_posted_at
        or payload.get("posted")
        or payload.get("posted_at_iso")
        or payload.get("posted_at")
    )

    return ParsedPost(
        title=title,
        company=company,
        salary=salary,
        location=location,
        posted=str(posted).strip() if posted else None,
        deadline=deadline,
        contacts=contacts,
        description=description,
        job_type=job_type,
        work_arrangement=work_arrangement,
        experience_level=experience_level,
        application_url=raw.raw_application_url or app_url,
        company_url=raw.raw_company_url or comp_url,
        company_logo_url=raw.raw_company_logo_url,
    )
