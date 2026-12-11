"""
backend/app/pipeline/sources/telegram/parse.py
==============================================
Pure Stage 2 (Parse) for Telegram raw posts.

Strict module rules:
  - Reads ONLY `raw.raw_text` and `raw.raw_payload` (never touches the DB).
  - Returns `ParsedPost` in the post's OWN words (no cleaning/standardizing,
    unknown `posted` and `location` stay `None`).
  - Raises `NotAJob("reason")` to reject non-job posts.
"""

from __future__ import annotations

import re
from typing import Optional

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.text_rules import (
    extract_contacts_list,
    extract_location_hint,
    extract_raw_deadline_hint,
    extract_raw_salary_hint,
    extract_urls,
)

_POSITION_LINE_RE = re.compile(
    r"^(?:position|job\s*title|role|vacancy|តួនាទី|មុខតំណែង)\s*[:\-–]\s*(.+)$",
    re.IGNORECASE,
)
_COMPANY_LINE_RE = re.compile(
    r"^(?:company|organization|employer|ក្រុមហ៊ុន)\s*[:\-–]\s*(.+)$",
    re.IGNORECASE,
)
_LOCATION_LINE_RE = re.compile(
    r"^(?:location|place|work\s*location|ទីតាំង)\s*[:\-–]\s*(.+)$",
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
_WE_HIRING_ROLE_RE = re.compile(
    r"^we(?:'re|’re|\s+are)\s+(?:currently\s+|urgently\s+|now\s+|actively\s+)?"
    r"(?:seeking|hiring|looking\s+for|recruiting)\s+"
    r"(?:for\s+)?(?:a\s+|an\s+|\d+\s+)?(.+?)"
    r"(?:\s+candidates?\b|\s+to\s+join\b|\s+in\s+[A-Z]|[!.\n]|$)",
    re.IGNORECASE,
)
_GENERIC_TEASER_TITLE_RE = re.compile(
    r"^(?:exciting\s+job\s+opportunit(?:y|ies).*|job\s+opportunit(?:y|ies)|"
    r"we\s+are\s+hiring!?|now\s+hiring!?|urgent\s+hiring!?|apply\s+now[:!]?|how\s+to\s+apply[:!]?|"
    r"telegram\s*[:\-–]?.*|email\s*[:\-–]?.*|tel\s*[:\-–]?.*|phone\s*[:\-–]?.*|"
    r"contact(?:\s+us)?\s*[:\-–]?.*|https?://.*|"
    r"talented\s+candidates?|motivated\s+candidates?|new\s+team\s+members?|"
    r"ឱកាសការងារ(?:បន្ទាន់)?.*)$",
    re.IGNORECASE,
)
_HIRING_SIGNAL_RE = re.compile(
    r"\b(?:hiring|vacancy|vacancies|position|apply|cv|resume|salary|intern|internship|"
    r"developer|engineer|accountant|manager|officer|executive|designer|analyst|specialist|"
    r"assistant|coordinator|recruiting|recruitment|full[- ]?time|part[- ]?time)\b|"
    r"ជ្រើសរើស|ដាក់ពាក្យ|ប្រាក់ខែ|តួនាទី|មុខតំណែង|ក្រុមហ៊ុន",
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


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Find the fields in `raw.raw_text` and `raw.raw_payload`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    text = (raw.raw_text or "").strip()

    if payload.get("has_image") and (not text or text == "[image only]" or len(text) < 20):
        raise NotAJob("image only")
    if len(text) < 20:
        raise NotAJob("text_too_short")

    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    title: Optional[str] = (raw.raw_title or "").strip() or None
    company: Optional[str] = (raw.raw_company or "").strip() or None
    location: Optional[str] = (raw.raw_location or "").strip() or None

    for line in lines[:14]:
        if not title:
            m_pos = _POSITION_LINE_RE.match(line)
            if m_pos:
                title = m_pos.group(1).strip()
        if not company:
            m_comp = _COMPANY_LINE_RE.match(line)
            if m_comp:
                company = m_comp.group(1).strip()
        if not location:
            m_loc = _LOCATION_LINE_RE.match(line)
            if m_loc:
                location = m_loc.group(1).strip()

    # Check "<Company> is [urgently] seeking/hiring/looking for <Title>" and "We're looking for <Title>"
    if not title or not company:
        for line in lines[:10]:
            m_hire = _COMPANY_HIRING_ROLE_RE.match(line)
            if m_hire:
                cand_comp = m_hire.group(1).strip(" -–—:•|")
                cand_role = m_hire.group(2).strip(" -–—:•|!.")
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
            elif not title:
                m_we = _WE_HIRING_ROLE_RE.match(line)
                if m_we:
                    cand_role = m_we.group(1).strip(" -–—:•|!.")
                    cand_role = re.sub(r"\s+candidates?$", "", cand_role, flags=re.IGNORECASE).strip()
                    if len(cand_role) >= 3 and not _GENERIC_TEASER_TITLE_RE.match(cand_role):
                        title = cand_role

    if not title and lines:
        # Skip emoji-only lines ("📣"), teaser banners, contact labels, and long marketing paragraphs (>95 chars)
        for ln in lines[:6]:
            stripped = ln.strip()
            alnum_len = len(re.sub(r"[\W_]+", "", stripped))
            if (
                alnum_len >= 3
                and len(stripped) <= 95
                and not _GENERIC_TEASER_TITLE_RE.match(stripped)
            ):
                title = stripped
                break

    if not company:
        m_at = _AT_COMPANY_RE.search(lines[0] if lines else text[:200])
        if m_at:
            company = m_at.group(1).strip()

    contacts = extract_contacts_list(text)
    header_slice = "\n".join(lines[:3])
    if _VOLUNTEERING_ONLY_RE.search(header_slice) and not re.search(r"\bintern(?:ship)?\b", header_slice, re.IGNORECASE):
        raise NotAJob("volunteering_not_a_job")
    if _NON_JOB_RE.search(text) and not contacts:
        raise NotAJob("non_job_announcement")
    if not contacts and not company and not _HIRING_SIGNAL_RE.search(text):
        raise NotAJob("no_hiring_signal")
    if not title or len(title.strip()) < 3:
        raise NotAJob("missing_job_title")

    if not location:
        location = extract_location_hint(text)

    app_url, comp_url = extract_urls(text, raw.source_url)
    posted = (
        raw.raw_posted_at
        or payload.get("posted")
        or payload.get("posted_at_iso")
        or payload.get("posted_at")
        or ""
    ).strip() or None
    deadline = (raw.raw_deadline or "").strip() or extract_raw_deadline_hint(text)
    salary = (raw.raw_salary or "").strip() or extract_raw_salary_hint(text)

    return ParsedPost(
        title=title,
        company=company,
        salary=salary,
        location=location,
        posted=posted,
        deadline=deadline,
        contacts=contacts,
        description=text,
        job_type=(raw.raw_job_type or "").strip() or None,
        work_arrangement=(raw.raw_work_arrangement or "").strip() or None,
        experience_level=(raw.raw_experience_level or "").strip() or None,
        application_url=raw.raw_application_url or app_url,
        company_url=raw.raw_company_url or comp_url,
        company_logo_url=raw.raw_company_logo_url,
    )
