"""
backend/app/pipeline/sources/cambojob/parse.py
==============================================
Stage 2 (Parse) for CamboJob raw posts.
Tries the shared HTML / JSON-LD page reader first; when CamboJob's detail page
omits an `<h1>` tag (real CamboJob pages use `<h3 class="jobs_name">` inside
`<div class="part1">`), reads CamboJob's header, company link, and basic-info
fields in the source's own words.

Unknown fields (such as missing date or missing location) stay `None`.
"""

from __future__ import annotations

import re
from typing import Optional
import urllib.parse

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.html import parse_html
from app.pipeline.tools.job_page import parse_job_page
from app.pipeline.tools.text_rules import (
    extract_contacts_list,
    extract_location_hint,
    extract_raw_deadline_hint,
    extract_raw_salary_hint,
)

BASE_URL = "https://www.cambojob.com"
_POSTED_DATE_RE = re.compile(r"\b(\d{4}[/-]\d{2}[/-]\d{2})\b")
_GENERIC_TITLE_PREFIXES = ("job cambodia", "cambojob", "find jobs")


def _extract_labeled_value(lines: list[str], label_pattern: str) -> Optional[str]:
    """Read the value following a CamboJob 'Basic information' label.

    CamboJob often splits labels across two lines (e.g., 'Job' / 'Type:' / 'Full-time'
    or 'Work' / 'Location:' / 'Phnom Penh'). We check both single-line and
    two-line joined labels without inventing values when absent.
    """
    pat = re.compile(label_pattern, re.IGNORECASE)
    for idx, line in enumerate(lines):
        m = pat.match(line)
        if m:
            rest = (m.group(1) or "").strip() if m.lastindex else ""
            if rest:
                return rest
            if idx + 1 < len(lines):
                return lines[idx + 1].strip() or None
        if idx + 1 < len(lines):
            joined = f"{line} {lines[idx + 1]}"
            m2 = pat.match(joined)
            if m2:
                rest = (m2.group(1) or "").strip() if m2.lastindex else ""
                if rest:
                    return rest
                if idx + 2 < len(lines):
                    return lines[idx + 2].strip() or None
    return None


def _trim_related_jobs(text: str) -> str:
    """Keep the main job post text before CamboJob's 'People viewing this post also viewed'."""
    marker = "People viewing this post also viewed"
    pos = text.find(marker)
    if pos > 40:
        return text[:pos].strip()
    return text.strip()


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from a CamboJob `RawScrapedJob`, or raise `NotAJob`."""
    try:
        return parse_job_page(raw)
    except NotAJob as exc:
        if exc.reason != "missing_job_title":
            raise

    raw_text = (raw.raw_text or "").strip()
    if len(raw_text) < 40:
        raise NotAJob("missing_job_title")

    description = _trim_related_jobs(raw_text)
    lines = [ln.strip() for ln in description.splitlines() if ln.strip()]
    if not lines:
        raise NotAJob("missing_job_title")

    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    block_html = payload.get("html") if isinstance(payload.get("html"), str) else ""
    soup = parse_html(block_html) if block_html else None

    title: Optional[str] = None
    salary: Optional[str] = (raw.raw_salary or "").strip() or None
    posted: Optional[str] = (raw.raw_posted_at or "").strip() or None
    company: Optional[str] = (raw.raw_company or "").strip() or None
    company_url: Optional[str] = raw.raw_company_url

    if soup is not None:
        title_el = soup.select_one(".jobs_name")
        if title_el:
            title = title_el.get_text(" ", strip=True) or None

        part1 = soup.select_one(".part1")
        if part1 is not None:
            if not salary:
                h4 = part1.find("h4")
                if h4:
                    salary = h4.get_text(" ", strip=True) or None
            if not posted:
                btns_left = part1.select_one(".btns-left")
                if btns_left:
                    m_date = _POSTED_DATE_RE.search(btns_left.get_text(" ", strip=True))
                    if m_date:
                        posted = m_date.group(1)

        if not company or not company_url:
            for a in soup.find_all("a", href=True):
                href = a["href"].strip()
                if "/company/company-show-" in href.lower():
                    name_text = a.get_text(" ", strip=True)
                    if name_text:
                        if not company:
                            company = name_text
                        if not company_url:
                            company_url = urllib.parse.urljoin(BASE_URL, href).split("#")[0]
                        break

    if not title:
        title = lines[0]

    low_title = title.lower()
    if (
        len(title) < 3
        or len(title) > 140
        or any(low_title.startswith(p) for p in _GENERIC_TITLE_PREFIXES)
    ):
        raise NotAJob("missing_job_title")

    if not salary:
        salary = extract_raw_salary_hint(description)

    job_type = (raw.raw_job_type or "").strip() or _extract_labeled_value(
        lines, r"^Job\s+Type\s*:\s*(.*)$"
    )
    experience_level = (raw.raw_experience_level or "").strip() or _extract_labeled_value(
        lines, r"^Work\s+experience\s*:\s*(.*)$"
    )
    location = (
        (raw.raw_location or "").strip()
        or _extract_labeled_value(lines, r"^Work\s+Location\s*:\s*(.*)$")
        or extract_location_hint(description)
    )

    return ParsedPost(
        title=title,
        company=company,
        salary=salary,
        location=location,
        posted=posted,
        deadline=(raw.raw_deadline or "").strip() or extract_raw_deadline_hint(description),
        contacts=extract_contacts_list(description),
        description=description,
        job_type=job_type,
        work_arrangement=(raw.raw_work_arrangement or "").strip() or None,
        experience_level=experience_level,
        application_url=raw.raw_application_url or raw.source_url,
        company_url=company_url,
        company_logo_url=raw.raw_company_logo_url,
    )
