"""
backend/app/pipeline/tools/jsonld.py
====================================
Shared Schema.org `JobPosting` JSON-LD extractor (source-agnostic).
"""

from __future__ import annotations

import json
from typing import Any, Dict, Optional
from bs4 import BeautifulSoup

from app.pipeline.tools.html import html_to_text


def extract_job_posting_jsonld(soup: BeautifulSoup) -> Optional[Dict[str, Any]]:
    """Return the first Schema.org `JobPosting` dict in a parsed HTML document, or None."""
    for tag in soup.find_all("script", type="application/ld+json"):
        raw = tag.string or tag.get_text() or ""
        if not raw.strip():
            continue
        try:
            data = json.loads(raw)
        except ValueError:
            continue

        candidates = []
        if isinstance(data, list):
            candidates = data
        elif isinstance(data, dict):
            candidates = data["@graph"] if isinstance(data.get("@graph"), list) else [data]

        for item in candidates:
            if not isinstance(item, dict):
                continue
            t = item.get("@type")
            if t == "JobPosting" or (isinstance(t, list) and "JobPosting" in t):
                return item
    return None


def fields_from_job_posting_jsonld(ld: Dict[str, Any]) -> Dict[str, Optional[str]]:
    """Extract raw string fields (in the source's own words) from a JSON-LD JobPosting."""
    title = str(ld.get("title") or "").strip() or None
    desc_raw = ld.get("description")
    description = html_to_text(desc_raw) if isinstance(desc_raw, str) and desc_raw.strip() else ""

    company = None
    company_url = None
    company_logo_url = None
    org = ld.get("hiringOrganization")
    if isinstance(org, dict):
        company = str(org.get("name") or "").strip() or None
        company_url = org.get("sameAs") or org.get("url")
        company_logo_url = org.get("logo")
    elif isinstance(org, str) and org.strip():
        company = org.strip()

    location = None
    loc_obj = ld.get("jobLocation")
    if isinstance(loc_obj, list) and loc_obj:
        loc_obj = loc_obj[0]
    if isinstance(loc_obj, dict):
        addr = loc_obj.get("address")
        if isinstance(addr, dict):
            loc_cand = addr.get("addressLocality") or addr.get("addressRegion")
            if loc_cand:
                location = str(loc_cand).strip()
        elif isinstance(addr, str) and addr.strip():
            location = addr.strip()

    work_arrangement = (
        "remote" if str(ld.get("jobLocationType") or "").upper() == "TELECOMMUTE" else None
    )

    job_type = None
    emp = ld.get("employmentType")
    if isinstance(emp, list) and emp:
        job_type = str(emp[0]).strip() or None
    elif isinstance(emp, str) and emp.strip():
        job_type = emp.strip()

    salary = None
    base_sal = ld.get("baseSalary")
    if isinstance(base_sal, dict):
        curr = base_sal.get("currency") or "USD"
        val = base_sal.get("value")
        if isinstance(val, dict):
            smin, smax = val.get("minValue"), val.get("maxValue")
            unit = val.get("unitText") or "MONTH"
            if smin is not None and smax is not None:
                salary = f"{curr} {smin} - {smax} / {unit}"
            elif smin is not None:
                salary = f"{curr} {smin} / {unit}"

    posted = str(ld.get("datePosted") or "").strip() or None
    deadline = str(ld.get("validThrough") or "").strip() or None

    return {
        "title": title,
        "company": company,
        "company_url": str(company_url).strip() if company_url else None,
        "company_logo_url": str(company_logo_url).strip() if company_logo_url else None,
        "location": location,
        "salary": salary,
        "posted": posted,
        "deadline": deadline,
        "job_type": job_type,
        "work_arrangement": work_arrangement,
        "description": description,
    }
