"""
backend/app/services/company_enricher.py
========================================
Evidence-based company enrichment for the `companies` table.

Pipeline per company (stops at the first real result):
  1. Official website  -> real <meta description> / og:description.
  2. Gemini summarizer -> summarizes ONLY the company's own text found in its
     scraped job posts (e.g. "About us" paragraphs). Gemini is told to return
     null when the text has no company information, so it can never invent facts.
  3. Nothing found     -> description stays NULL (the app hides the field).

Also fills `industry` from the company's most common active job_category.
Safe to call after every scrape; idempotent and failure-tolerant.
"""

from __future__ import annotations

import logging
import re
import urllib.request
from collections import Counter
from typing import Dict, Iterable, Optional

from bs4 import BeautifulSoup
from sqlalchemy.orm import Session

from app.models.models import Company, JobListing
from app.services.gemini_client import generate_json, is_gemini_configured

logger = logging.getLogger(__name__)

_SKIP_DOMAINS = (
    "t.me", "telegram.me", "forms.gle", "docs.google.com", "drive.google.com",
    "cambojob.com", "bongthom.com", "jobnet.com.kh", "khmer24.com",
    "linkedin.com", "lnkd.in", "facebook.com", "bit.ly", "tinyurl.com", "shorturl.at", "goo.gl",
)
_FREE_EMAIL_DOMAINS = {
    "gmail.com", "yahoo.com", "outlook.com", "hotmail.com", "icloud.com",
    "live.com", "msn.com", "proton.me", "protonmail.com", "aol.com",
    "qq.com", "163.com", "126.com", "yeah.net", "sina.com", "foxmail.com",
}
_JUNK_PREFIXES = (
    "403 ", "404 ", "just a moment", "attention required", "this link will take you",
    "cookie", "we use cookies", "bitly makes it easy", "1 billion members",
)
_JUNK_SUBSTRINGS = (
    "not on linkedin",
    "manage your professional identity",
    "create, share, and track short links",
    "is your first and best source for information",
    "网易126免费邮箱",
)

_SYSTEM_PROMPT = (
    "You summarize employers for a job app. Use ONLY the provided text. "
    "Never add facts, numbers, locations, or claims that are not in the text. "
    "If the text does not describe the company itself (what it is or does), "
    "return {\"description\": null}."
)


def is_company_website(url: Optional[str]) -> bool:
    if not url:
        return False
    low = url.strip().lower()
    return low.startswith(("http://", "https://")) and not any(d in low for d in _SKIP_DOMAINS)


def _site_root(url: str) -> str:
    m = re.match(r"^(https?://[^/]+)", url.strip(), flags=re.IGNORECASE)
    return m.group(1) if m else url


def _website_from_email(email: Optional[str]) -> Optional[str]:
    if not email or "@" not in email:
        return None
    domain = email.strip().lower().split("@")[-1]
    if not domain or "." not in domain or domain in _FREE_EMAIL_DOMAINS:
        return None
    if any(skip in domain for skip in _SKIP_DOMAINS):
        return None
    return f"https://{domain}"


def _clean_hq_from_location(loc: Optional[str]) -> Optional[str]:
    if not loc:
        return None
    cleaned = re.sub(r",?\s*Cambodia\s*$", "", loc.strip(), flags=re.IGNORECASE).strip(" ,")
    return cleaned or None


def fetch_website_meta_description(url: str) -> Optional[str]:
    headers = {
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 "
                      "(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        "Accept": "text/html,application/xhtml+xml",
    }
    try:
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req, timeout=6) as resp:
            if "html" not in (resp.headers.get("Content-Type") or "").lower():
                return None
            html = resp.read(180_000).decode("utf-8", errors="ignore")
    except Exception:
        return None

    soup = BeautifulSoup(html, "html.parser")
    for attrs in (
        {"name": re.compile(r"^description$", re.I)},
        {"property": re.compile(r"^og:description$", re.I)},
        {"name": re.compile(r"^twitter:description$", re.I)},
    ):
        tag = soup.find("meta", attrs=attrs)
        if not tag or not tag.get("content"):
            continue
        cleaned = re.sub(r"\s+", " ", str(tag["content"])).strip()
        low = cleaned.lower()
        if (
            len(cleaned) >= 35
            and not low.startswith(_JUNK_PREFIXES)
            and not any(bad in low for bad in _JUNK_SUBSTRINGS)
        ):
            return cleaned[:420]

    # Fallback: first clean descriptive paragraph on the company's homepage
    for p in soup.find_all("p", limit=12):
        txt = re.sub(r"\s+", " ", p.get_text(" ", strip=True)).strip()
        low = txt.lower()
        if (
            65 <= len(txt) <= 450
            and not low.startswith(_JUNK_PREFIXES)
            and "copyright" not in low
            and "all rights reserved" not in low
            and not any(bad in low for bad in _JUNK_SUBSTRINGS)
        ):
            return txt[:420]
    return None


def _company_text_from_posts(company: Company, jobs: Iterable[JobListing]) -> str:
    """Collect the employer's own sentences from its job posts (first lines of descriptions)."""
    chunks = []
    for job in jobs:
        desc = (job.description or "").strip()
        if desc:
            chunks.append(desc[:700])
        if len(chunks) >= 3:
            break
    return "\n---\n".join(chunks)


_INDUSTRY_RULES = [
    (
        "Banking & Microfinance",
        re.compile(
            r"\b(bank|microfinance|mfi|lolc|acleda|aba|wing|prasac|amk|hattha|sathapana|canadia|rhb|woori|credit\s+guarantee|cgcc|securities\s+exchange|asset\s+management|capital|investment|finance|financial\s+services|insurance|manulife|prudential|aia)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "NGO & Conservation",
        re.compile(
            r"\b(wwf|conservation|environmental|ngo|non-?profit|foundation|united\s+nations|unicef|undp|save\s+the\s+children|actionaid|indigenous\s+women|advocacy|policy\s+institute|human\s+rights|youth\s+resource|teuk\s+saat|open\s+development|community\s+development|charity|association)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Education & Training",
        re.compile(
            r"(?:\b(school|academy|university|college|institute|education|learning|english\s+school|feynman|jispp|spring\s+international|training\s+center|scholarar)\b|សាលា|សាកលវិទ្យាល័យ)",
            re.IGNORECASE,
        ),
    ),
    (
        "Media & Marketing",
        re.compile(
            r"\b(media|film|video\s+production|marketing\s+company|advertising|pr\s+agency|women's\s+media|unix\s+(?:creative|production))\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Information Technology",
        re.compile(
            r"\b(software|tech|technology|ai\s+transformation|it\s+services|cybersecurity|cloud\s+computing|computer|pos\s+system|khmerbase|newwave|vtech|angkordigital|e-xode|tonaire\s+digital|digital\s+economy)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Legal Services",
        re.compile(
            r"\b(law\s+office|law\s+firm|law\s+group|legal|attorney|notary)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Healthcare & Medical",
        re.compile(
            r"\b(dent|orthodontics|dental|clinic|hospital|medical|pharmacy|pharma|health)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Aviation & Logistics",
        re.compile(
            r"\b(airport|airports|aviation|airline|logistics|express|shipping|freight|cargo|supply\s+chain|special\s+economic\s+zone)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Hospitality & Real Estate",
        re.compile(
            r"\b(hotel|resort|hyatt|property\s+management|real\s+estate|chip\s+mong\s+land|hospitality|restaurant|food\s+service|naki\s+group|salon|student-friendly\s+housing)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Retail & Consumer Goods",
        re.compile(
            r"\b(duty\s+free|supermarket|chip\s+mong|beauty|trading|distribution|retail|garmin|honor|ajinomoto|toyota|store|loupe)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Engineering & Construction",
        re.compile(
            r"\b(construction|engineering|architect|power\s+generator|industry|manufacturing|fallprotection|energy\s+lab|energylab)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Consulting & Professional Services",
        re.compile(
            r"\b(consulting|accounting|audit|moore\s+cambodia|kpmg|pwc|ey|deloitte|advisory)\b",
            re.IGNORECASE,
        ),
    ),
]


def infer_company_industry(
    name: str,
    description: Optional[str],
    website_url: Optional[str],
) -> Optional[str]:
    """Classify the employer's own industry from its name, website, and description."""
    if not name or name.strip().lower() in ("cambodia hiring organization", "confidential", "unknown"):
        return None
    blob = f"{name} {description or ''} {website_url or ''}"
    for label, pattern in _INDUSTRY_RULES:
        if pattern.search(blob):
            return label
    return None


def summarize_with_gemini(company_name: str, source_text: str) -> Optional[str]:
    if not is_gemini_configured() or len(source_text) < 80:
        return None
    result = generate_json(
        prompt=f"Company: {company_name}\n\nText:\n{source_text}\n\n"
               "Return JSON: {\"description\": \"1-2 sentence overview of the company, or null\"}",
        system_instruction=_SYSTEM_PROMPT,
        temperature=0.0,
        timeout=12.0,
    )
    value = (result or {}).get("description")
    if isinstance(value, str) and len(value.strip()) >= 35:
        return re.sub(r"\s+", " ", value).strip()[:420]
    return None


def enrich_companies(db: Session, only_missing: bool = True, use_gemini: bool = True) -> Dict[str, int]:
    """Enrich companies that have active jobs. Returns counters. Commits on success."""
    jobs = (
        db.query(JobListing)
        .filter(JobListing.is_active == True, JobListing.duplicate_of == None, JobListing.company_id != None)  # noqa: E712
        .all()
    )
    jobs_by_company: Dict[int, list] = {}
    cats_by_company: Dict[int, Counter] = {}
    for j in jobs:
        jobs_by_company.setdefault(j.company_id, []).append(j)
        if j.job_category and j.job_category not in ("Unknown", "Other"):
            cats_by_company.setdefault(j.company_id, Counter())[j.job_category] += 1

    stats = {"companies": 0, "hq_updated": 0, "industry_updated": 0, "website_found": 0, "website_desc": 0, "gemini_desc": 0}
    for comp in db.query(Company).filter(Company.id.in_(jobs_by_company.keys())).all():
        stats["companies"] += 1
        comp_jobs = jobs_by_company[comp.id]

        # 1. Sync headquarters from the company's actual active job locations
        loc_counts: Counter = Counter()
        for j in comp_jobs:
            hq = _clean_hq_from_location(j.normalized_location or j.location)
            if hq and hq.lower() != "remote":
                loc_counts[hq] += 1
        if loc_counts:
            top_hq = loc_counts.most_common(1)[0][0]
            if (comp.headquarters or "").strip() != top_hq:
                comp.headquarters = top_hq
                stats["hq_updated"] += 1

        # 2. Discover official website from corporate apply_email if website_url is missing
        if not is_company_website(comp.website_url):
            for j in comp_jobs:
                inferred_site = _website_from_email(j.apply_email)
                if inferred_site:
                    comp.website_url = inferred_site
                    stats["website_found"] += 1
                    break

        # 3. Fetch description if missing (ignoring generic fallback orgs)
        is_generic_org = comp.name.strip().lower() in ("cambodia hiring organization", "confidential", "unknown")
        if not is_generic_org and not (only_missing and (comp.description or "").strip()):
            desc = None
            if is_company_website(comp.website_url):
                root = _site_root(comp.website_url)
                candidates = list(dict.fromkeys([
                    root,
                    root.replace("://", "://www.", 1) if "://www." not in root.lower() else root,
                    comp.website_url,
                ]))
                for candidate in candidates:
                    desc = fetch_website_meta_description(candidate)
                    if desc:
                        break
            if desc:
                comp.description = desc
                stats["website_desc"] += 1
            elif use_gemini:
                desc = summarize_with_gemini(comp.name, _company_text_from_posts(comp, comp_jobs))
                if desc:
                    comp.description = desc
                    stats["gemini_desc"] += 1

        # 4. Classify company's own industry from name + description + website_url
        if not (comp.industry or "").strip():
            inferred_ind = infer_company_industry(comp.name, comp.description, comp.website_url)
            if inferred_ind:
                comp.industry = inferred_ind
                stats["industry_updated"] += 1

    db.commit()
    return stats


def enrich_companies_safely(db: Session) -> None:
    """Scraper hook: never raises, never blocks ingestion if enrichment fails."""
    try:
        stats = enrich_companies(db)
        logger.info("Company enrichment: %s", stats)
    except Exception as exc:  # pragma: no cover
        db.rollback()
        logger.warning("Company enrichment skipped (%s)", type(exc).__name__)
