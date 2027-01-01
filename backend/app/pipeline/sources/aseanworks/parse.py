"""
backend/app/pipeline/sources/aseanworks/parse.py
================================================
Stage 2 (Parse) for Asean-Works Cambodia raw posts.
Reads Asean-Works' structured `.info-content`, `.job-overview-item`,
`.job-description-container`, and `.company-contact-container` blocks in the
source's own words. Unknown fields stay `None`.
"""

from __future__ import annotations

import re
from typing import Dict, Optional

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

_EMPTY_META_RE = re.compile(r"^(?:n/?a|n\\a|none|null|-|–|—|any|\s)*$", re.IGNORECASE)
_WHITESPACE_RE = re.compile(r"\s+")


def _clean_text(val: Optional[str]) -> Optional[str]:
    if not val:
        return None
    s = _WHITESPACE_RE.sub(" ", str(val)).strip()
    if not s or _EMPTY_META_RE.match(s):
        return None
    return s


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from an Asean-Works `RawScrapedJob`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    block_html = payload.get("html") if isinstance(payload.get("html"), str) else ""
    soup = parse_html(block_html) if block_html else None

    title: Optional[str] = (raw.raw_title or "").strip() or None
    company: Optional[str] = (raw.raw_company or "").strip() or None
    salary: Optional[str] = (raw.raw_salary or "").strip() or None
    location: Optional[str] = (raw.raw_location or "").strip() or None
    posted: Optional[str] = (raw.raw_posted_at or "").strip() or None
    deadline: Optional[str] = (raw.raw_deadline or "").strip() or None
    job_type: Optional[str] = (raw.raw_job_type or "").strip() or None
    experience_level: Optional[str] = (raw.raw_experience_level or "").strip() or None
    company_url: Optional[str] = raw.raw_company_url
    company_logo_url: Optional[str] = raw.raw_company_logo_url
    description_parts: list[str] = []

    if soup is not None:
        info = soup.select_one(".info-content")
        if info is not None:
            if not company:
                h3 = info.find("h3")
                company = _clean_text(h3.get_text(" ", strip=True) if h3 else None)
            if not title:
                strong = info.find("strong")
                title = _clean_text(strong.get_text(" ", strip=True) if strong else None)

        logo_img = soup.select_one(".company-profile-container img[src]")
        if logo_img and not company_logo_url:
            src = (logo_img.get("src") or "").strip()
            if src.startswith(("http://", "https://")):
                company_logo_url = src

        overview: Dict[str, str] = {}
        for item in soup.select(".job-overview-item"):
            h4 = item.find("h4")
            sm = item.find("small")
            key = _clean_text(h4.get_text(" ", strip=True) if h4 else None)
            val = _clean_text(sm.get_text(" ", strip=True) if sm else None)
            if key and val:
                overview[key.lower()] = val

        if not posted:
            posted = overview.get("post date")
        if not deadline:
            deadline = overview.get("closing date")
        if not salary:
            salary = overview.get("salary range")
        if not location:
            location = overview.get("jobs location") or overview.get("location")
        if not job_type:
            job_type = overview.get("jobs term") or overview.get("job type")
        if not experience_level:
            experience_level = overview.get("jobs level") or overview.get("jobs experience")

        for sel in (".job-description-container", ".job-requirement-container", ".company-contact-container"):
            sec = soup.select_one(sel)
            if sec is not None:
                txt = sec.get_text("\n", strip=True)
                if txt:
                    description_parts.append(txt)

        if not company_url:
            for item in soup.select(".company-contact-item"):
                item_txt = item.get_text(" ", strip=True)
                if "website" in item_txt.lower():
                    a = item.find("a", href=True)
                    if a and a["href"].startswith(("http://", "https://")):
                        company_url = a["href"].strip()
                        break

    if not title:
        # Fallback to shared JSON-LD / generic page parser if custom DOM selectors didn't match
        return parse_job_page(raw)

    description = "\n\n".join(description_parts).strip() or (raw.raw_text or "").strip()
    if len(description) < 30:
        description = (raw.raw_text or "").strip()
    if not salary:
        salary = extract_raw_salary_hint(description)
    if not location:
        location = extract_location_hint(description)
    if not deadline:
        deadline = extract_raw_deadline_hint(description)

    return ParsedPost(
        title=title,
        company=company,
        salary=salary,
        location=location,
        posted=posted,
        deadline=deadline,
        contacts=extract_contacts_list(description),
        description=description,
        job_type=job_type,
        work_arrangement=(raw.raw_work_arrangement or "").strip() or None,
        experience_level=experience_level,
        application_url=raw.raw_application_url or raw.source_url,
        company_url=company_url,
        company_logo_url=company_logo_url,
    )
