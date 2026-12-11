"""
backend/app/pipeline/tools/job_page.py
======================================
Shared Stage 2 (Parse) tool for any job-site page (HTML + optional JSON-LD).
Used by HTML job-site plug-ins; strictly source-agnostic.

Built from shared `tools/html.py`, `tools/jsonld.py`, and `tools/text_rules.py`:
  1. JSON-LD reader first (`raw_payload["json_ld"]` or `<script type="application/ld+json">`).
  2. CSS selectors on the `<article>` (`h1`, `.company-name`, `<dl><dt>/<dd>`, `.description`)
     for whatever JSON-LD left out.
Returns `ParsedPost` in the source's own words, or raises `NotAJob("reason")`.
Never touches the database and never fakes unknown dates or locations.
"""

from __future__ import annotations

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.html import extract_definition_list, page_title_lower, parse_html
from app.pipeline.tools.jsonld import (
    extract_job_posting_jsonld,
    fields_from_job_posting_jsonld,
)
from app.pipeline.tools.text_rules import (
    extract_contacts_list,
    extract_location_hint,
    extract_raw_deadline_hint,
    extract_raw_salary_hint,
)

_MISSING_PAGE_MARKERS = ("404", "page not found", "not found", "job expired", "no longer available")


def parse_job_page(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from an HTML job-page `RawScrapedJob`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    html = payload.get("html") or ""
    soup = parse_html(html) if html else None

    title = (raw.raw_title or "").strip() or None
    company = (raw.raw_company or "").strip() or None
    salary = (raw.raw_salary or "").strip() or None
    location = (raw.raw_location or "").strip() or None
    posted = (raw.raw_posted_at or "").strip() or None
    deadline = (raw.raw_deadline or "").strip() or None
    job_type = (raw.raw_job_type or "").strip() or None
    work_arrangement = (raw.raw_work_arrangement or "").strip() or None
    company_url = raw.raw_company_url
    company_logo_url = raw.raw_company_logo_url
    description = (raw.raw_text or "").strip()

    if soup is not None:
        h1_el = soup.find("h1")
        h1_lower = h1_el.get_text(" ", strip=True).lower() if h1_el else ""
        heading_check = f"{page_title_lower(soup)} {h1_lower}"
        if any(m in heading_check for m in _MISSING_PAGE_MARKERS):
            raise NotAJob("http_404_or_missing_page")

    # 1. JSON-LD reader first (pre-extracted in raw_payload["json_ld"] or embedded in HTML)
    ld = payload.get("json_ld") if isinstance(payload.get("json_ld"), dict) else None
    if ld is None and soup is not None:
        ld = extract_job_posting_jsonld(soup)

    ld_description = ""
    if ld:
        fields = fields_from_job_posting_jsonld(ld)
        title = fields["title"] or title
        company = fields["company"] or company
        salary = fields["salary"] or salary
        location = fields["location"] or location
        posted = fields["posted"] or posted
        deadline = fields["deadline"] or deadline
        job_type = fields["job_type"] or job_type
        work_arrangement = fields["work_arrangement"] or work_arrangement
        company_url = fields["company_url"] or company_url
        company_logo_url = fields["company_logo_url"] or company_logo_url
        ld_description = fields["description"] or ""

    # 2. CSS selectors on the `<article>` for whatever JSON-LD left out
    if soup is not None:
        if not title:
            h1 = soup.find("h1")
            if h1:
                title = h1.get_text(" ", strip=True) or None
        if not company:
            comp_el = soup.select_one(".company-name, [data-company-name], .employer-name")
            if comp_el:
                company = comp_el.get_text(" ", strip=True) or None

        dl = extract_definition_list(soup)
        if dl:
            company = company or dl.get("company") or dl.get("employer") or dl.get("organization")
            salary = salary or dl.get("salary") or dl.get("compensation")
            deadline = deadline or dl.get("closing date") or dl.get("deadline") or dl.get("apply before")
            location = location or dl.get("location") or dl.get("work location")

        if ld_description:
            description = ld_description
        else:
            desc_el = soup.select_one(".description, .job-description, [itemprop='description']")
            if desc_el:
                desc_text = desc_el.get_text(separator="\n", strip=True)
                if desc_text:
                    description = desc_text
    elif ld_description:
        description = ld_description

    if not title or len(title.strip()) < 3:
        raise NotAJob("missing_job_title")
    if len(description) < 20:
        raise NotAJob("text_too_short")

    contacts = extract_contacts_list(description)
    location = location or extract_location_hint(description)
    salary = salary or extract_raw_salary_hint(description)
    deadline = deadline or extract_raw_deadline_hint(description)

    return ParsedPost(
        title=title,
        company=company,
        salary=salary,
        location=location,
        posted=posted,
        deadline=deadline,
        contacts=contacts,
        description=description,
        job_type=job_type,
        work_arrangement=work_arrangement,
        experience_level=(raw.raw_experience_level or "").strip() or None,
        application_url=raw.raw_application_url or raw.source_url,
        company_url=company_url,
        company_logo_url=company_logo_url,
    )
