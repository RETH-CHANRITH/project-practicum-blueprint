"""
LEGACY / DEPRECATED MODULE — DO NOT USE FOR NEW FEATURES
========================================================
Superseded by the modular 4-stage pipeline in `app/pipeline/` and the standalone
worker in `app/worker.py` (`python -m app.worker`), following the advisor's
JobMatch Architecture Review:
  - Sources:  app/pipeline/sources/{telegram,bongthom,jobnet}/{fetch,parse}.py
  - Tools:    app/pipeline/tools/{http,proxy,html,jsonld,text_rules}.py
  - Stages:   app/pipeline/{parsed_post,normalize,link,dedup,save,run}.py

Retained temporarily (not deleted) for side-by-side advisor comparison and
legacy unit tests (`test_linkedin_scraper.py`, `test_decodo_client.py`,
`test_raw_pipeline.py`). The active worker and 4-stage pipeline do NOT import
from this file.
"""

import urllib.request
import urllib.parse
import urllib.error
import json
import re
import hashlib
import ipaddress
import logging
import socket
import time
from datetime import datetime, timezone, date
from typing import Optional, Tuple, List, Dict, Any
from bs4 import BeautifulSoup
from sqlalchemy.orm import Session
from app.models.models import JobListing, Skill, JobSkill, RawScrapedJob, Source
from app.services.dedup_manager import save_job_with_dedup, compute_dedup_hash
from app.services.raw_staging import (
    stage_raw_job,
    mark_raw_job_processed,
    mark_raw_job_rejected,
    normalize_source_platform,
)
from app.services.logo_resolver import resolve_company_logo_url
from app.services.company_enricher import enrich_companies_safely
from app.services.job_cleaner import (
    GENERIC_TITLES,
    canonical_job_level,
    clean_job_title,
    clean_location,
    infer_category_fallback,
    infer_job_subcategory,
    is_non_job_post,
    recover_title_from_description,
)
from app.services.job_classifier import (
    classify_job,
    canonicalize_experience_level,
    normalize_job_type,
    normalize_work_arrangement,
)

logger = logging.getLogger(__name__)


def _record_raw_stage_lineage(
    db: Session,
    *,
    platform: str,
    source_name: str,
    payload: Dict[str, Any],
    raw_text: str,
    target_job: Optional[JobListing],
    is_new: bool,
    dup_of: Optional[int],
    raw_language: Optional[str] = None,
    rejection_reason: Optional[str] = None,
) -> None:
    """Stage untouched raw scraped data (all fields) in unified `raw_scraped_jobs` and link Stage 2 lineage."""
    text_body = (raw_text or payload.get("description") or payload.get("title") or "").strip()
    if not text_body:
        return
    try:
        raw_sal = payload.get("raw_salary")
        if not raw_sal:
            s_min = payload.get("salary_min")
            s_max = payload.get("salary_max")
            s_curr = "KHR " if payload.get("salary_currency") == "KHR" else "$"
            s_per = f" / {payload['salary_period']}" if payload.get("salary_period") else ""
            if s_min is not None and s_max is not None:
                raw_sal = f"{s_curr}{int(float(s_min))} - {s_curr}{int(float(s_max))}{s_per}"
            elif s_min is not None:
                raw_sal = f"{s_curr}{int(float(s_min))}{s_per}"
            elif s_max is not None:
                raw_sal = f"Up to {s_curr}{int(float(s_max))}{s_per}"
            elif payload.get("is_negotiable"):
                raw_sal = "Negotiable"
        with db.begin_nested():
            raw_row, _ = stage_raw_job(
                db,
                source_platform=platform,
                source_name=source_name,
                source_id=payload.get("source_id"),
                external_id=payload.get("source_post_id"),
                source_url=payload.get("source_url"),
                raw_title=payload.get("raw_title") or payload.get("title"),
                raw_company=payload.get("company"),
                raw_company_url=payload.get("company_url"),
                raw_company_logo_url=payload.get("company_logo_url"),
                raw_location=payload.get("location"),
                raw_salary=raw_sal,
                raw_job_type=payload.get("job_type"),
                raw_work_arrangement=payload.get("work_arrangement"),
                raw_experience_level=payload.get("experience_level"),
                raw_openings=str(payload["openings"]) if payload.get("openings") is not None else None,
                raw_language=raw_language,
                raw_posted_at=str(payload["posted_at"]) if payload.get("posted_at") else None,
                raw_deadline=str(payload["deadline"]) if payload.get("deadline") else None,
                raw_application_url=payload.get("application_url"),
                raw_email=payload.get("apply_email"),
                raw_phone=payload.get("apply_phone"),
                raw_telegram=payload.get("apply_telegram"),
                raw_text=text_body,
                raw_payload={
                    "source": payload.get("source"),
                    "application_url": payload.get("application_url"),
                    "apply_email": payload.get("apply_email"),
                    "apply_phone": payload.get("apply_phone"),
                    "apply_telegram": payload.get("apply_telegram"),
                    "company_url": payload.get("company_url"),
                    "company_logo_url": payload.get("company_logo_url"),
                },
            )
            if rejection_reason:
                mark_raw_job_rejected(db, raw_row, reason=rejection_reason)
            elif target_job is not None and target_job.id:
                mark_raw_job_processed(
                    db,
                    raw_row,
                    job_id=target_job.id,
                    is_duplicate=(not is_new) or (dup_of is not None),
                )
    except Exception as exc:
        logger.warning("Raw staging lineage skipped: %s", exc)

KNOWN_JOB_PORTALS = {
    "bongthom", "bongthom.com", "jobnet", "jobnet.com.kh",
    "cambojob", "cambojob.com", "khmer24", "khmer24.com",
    "workingna", "workingna.com", "aseanworks", "asean-works",
    "linkedin", "linkedin.com", "kh.linkedin.com",
    "careers", "jobs", "recruitment", "telegram"
}

LINKEDIN_HEADERS = {
    'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
}


def extract_channel_username(input_val: str) -> str:
    """Extract clean username whether user passes a channel name, @handle, or full t.me URL."""
    cleaned = input_val.strip()
    if "t.me/" in cleaned:
        cleaned = re.sub(r'https?://t\.me/(s/)?', '', cleaned)
    cleaned = cleaned.lstrip('@')
    return cleaned.split('/')[0].split('?')[0]


def make_dedup_hash(title: str, company: str, location: str) -> str:
    """Delegate directly to dedup_manager.compute_dedup_hash so hashes never diverge across sources."""
    return compute_dedup_hash(title, company, location)


CAMBODIA_PROVINCE_REGISTRY = {
    "Phnom Penh": ["phnom penh", "phnompenh", "ភ្នំពេញ", "រាជធានីភ្នំពេញ", "pp"],
    "Siem Reap": ["siem reap", "siemreap", "សៀមរាប", "ក្រុងសៀមរាប", "sr"],
    "Preah Sihanouk": ["sihanouk", "sihanoukville", "preah sihanouk", "ព្រះសីហនុ", "កំពង់សោម", "kompong som", "sihanoukvile"],
    "Battambang": ["battambang", "បាត់ដំបង", "ក្រុងបាត់ដំបង"],
    "Kandal": ["kandal", "កណ្តាល", "កណ្ដាល", "ខេត្តកណ្តាល", "ខេត្តកណ្ដាល", "ta khmau", "តាខ្មៅ"],
    "Banteay Meanchey": ["banteay meanchey", "បន្ទាយមានជ័យ", "បន្ទាយមានជយ", "poipet", "ប៉ោយប៉ែត", "sisophon", "សិរីសោភ័ណ"],
    "Kampong Cham": ["kampong cham", "kompong cham", "កំពង់ចាម"],
    "Kampong Chhnang": ["kampong chhnang", "kompong chhnang", "កំពង់ឆ្នាំង"],
    "Kampong Speu": ["kampong speu", "kompong speu", "កំពង់ស្ពឺ"],
    "Kampong Thom": ["kampong thom", "kompong thom", "កំពង់ធំ"],
    "Kampot": ["kampot", "កំពត", "ក្រុងកំពត"],
    "Kep": ["kep", "កែប", "ខេត្តកែប"],
    "Koh Kong": ["koh kong", "កោះកុង"],
    "Kratie": ["kratie", "ក្រចេះ"],
    "Mondulkiri": ["mondulkiri", "មណ្ឌលគិរី", "មណ្ឌលគីរី", "sen monorom", "សែនមនោរម្យ"],
    "Oddar Meanchey": ["oddar meanchey", "ឧត្តរមានជ័យ", "ឧត្ដរមានជ័យ", "samraong", "សំរោង"],
    "Pailin": ["pailin", "ប៉ៃលិន"],
    "Preah Vihear": ["preah vihear", "ព្រះវិហារ"],
    "Prey Veng": ["prey veng", "ព្រៃវែង"],
    "Pursat": ["pursat", "ពោធិ៍សាត់", "ពោធិសាត់"],
    "Ratanakiri": ["ratanakiri", "រតនគិរី", "រតនគីរី", "banlung", "បានលុង"],
    "Stung Treng": ["stung treng", "ស្ទឹងត្រែង"],
    "Svay Rieng": ["svay rieng", "ស្វាយរៀង", "bavet", "បាវិត"],
    "Takeo": ["takeo", "តាកែវ", "doun keo", "ដូនកែវ"],
    "Tboung Khmum": ["tboung khmum", "ត្បូងឃ្មុំ", "suong", "សួង"],
}

def _extract_location_hint(text: str) -> str:
    """Extract explicit location/address lines from structured posts before scanning full text."""
    hint_lines: List[str] = []
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        low = line.lower()
        if (
            "📍" in line
            or any(k in low for k in ("location:", "address:", "ទីតាំង", "អាសយដ្ឋាន", "province", "job opportunities in"))
        ):
            hint_lines.append(line)
    return "\n".join(hint_lines)


def _match_province_variation(clean_lower: str, canonical: str, var: str) -> bool:
    """Check one province variation with script-safe boundaries and seniority guards."""
    if any('\u1780' <= c <= '\u17ff' for c in var):
        return var in clean_lower
    if len(var) <= 3:
        # Guard 'sr' against seniority abbreviations like 'Sr. Engineer' or 'Sr Manager'
        if var == "sr":
            return bool(
                re.search(
                    r'\bsr\b(?!\s*\.)(?!\s+(?:software|developer|engineer|manager|accountant|officer|specialist|analyst|consultant|staff|associate|exec|executive|architect|designer))',
                    clean_lower,
                )
            )
        return bool(re.search(r'\b' + re.escape(var) + r'\b(?!\s*\.)', clean_lower))
    return var in clean_lower


def _normalize_location(text_lower: str) -> str:
    """
    Detect and standardize all 25 Cambodian provinces and capital from post text.
    Supports English variations, Khmer script names, and standard abbreviations.
    """
    clean_lower = (text_lower or "").lower()
    # Pass 1: Prefer explicit multi-character/Khmer province names over short codes (PP, SR)
    for canonical, variations in CAMBODIA_PROVINCE_REGISTRY.items():
        for var in variations:
            if any('\u1780' <= c <= '\u17ff' for c in var) or len(var) > 3:
                if _match_province_variation(clean_lower, canonical, var):
                    return f"{canonical}, Cambodia"

    # Pass 2: Short provincial codes ('pp', 'sr') only when no full name matched
    for canonical, variations in CAMBODIA_PROVINCE_REGISTRY.items():
        for var in variations:
            if len(var) <= 3 and not any('\u1780' <= c <= '\u17ff' for c in var):
                if _match_province_variation(clean_lower, canonical, var):
                    return f"{canonical}, Cambodia"

    # Default to Phnom Penh for general Cambodia-focused listings
    return "Phnom Penh, Cambodia"


_NON_COMPENSATION_LINE_RE = re.compile(
    r'\b(?:learning(?:\s+and\s+development)?\s+budget|training\s+budget|tuition|registration\s+fee|entry\s+fee|application\s+fee|prize)\b',
    re.IGNORECASE,
)


def _detect_salary_period(snippet: str) -> str:
    """Detect compensation period from the salary clause only (never from unrelated schedule/leave text)."""
    low = (snippet or "").lower()
    if re.search(r'(?:/\s*(?:mo|mos?|months?|ខែ)\b|\b(?:per\s+month|monthly)\b|ក្នុង(?:មួយ|១)ខែ|/\s*ខែ)', low):
        return "monthly"
    if re.search(r'(?:/\s*(?:hrs?|hours?)\b|\b(?:per\s+hour|hourly(?:\s+rate)?)\b|ក្នុង(?:មួយ|១)ម៉ោង|/\s*ម៉ោង)', low):
        return "hourly"
    if re.search(r'(?:/\s*days?\b|\bper\s+day\b|\bdaily\s+(?:rate|wage|salary|pay|allowance)\b|ក្នុង(?:មួយ|១)ថ្ងៃ|/\s*ថ្ងៃ)', low):
        return "daily"
    if re.search(r'(?:/\s*(?:yrs?|years?)\b|\b(?:per\s+(?:annum|year)|annually|annual\s+salary)\b|ក្នុង(?:មួយ|១)ឆ្នាំ|/\s*ឆ្នាំ)', low):
        return "yearly"
    return "monthly"


def _detect_salary_currency(snippet: str, fallback_text: str = "") -> str:
    low = (snippet or "").lower()
    if any(k in low for k in ("៛", "រៀល", "khr", "riel")):
        return "KHR"
    if any(k in low for k in ("$", "usd", "ដុល្លារ")):
        return "USD"
    fb_low = (fallback_text or "").lower()
    if any(k in fb_low for k in ("៛", "រៀល", "khr", "riel")):
        return "KHR"
    return "USD"


def _parse_salary_from_text(text: str) -> Tuple[Optional[float], Optional[float], str, str, bool]:
    """
    Extract structured salary range, currency, and period from post text.
    Returns: (salary_min, salary_max, salary_currency, salary_period, is_negotiable).
    Supports:
      - Currencies: USD ($, usd, ដុល្លារ) and KHR (៛, រៀល, khr)
      - Numerals: Khmer (០-៩) and Arabic (0-9)
      - Periods: hourly (/hr, ក្នុងមួយម៉ោង), daily (/day, ក្នុងមួយថ្ងៃ), monthly (/month, ខែ), yearly
      - Ranges: '300-500$', '$1.50 - $2.50 / hour', '$300 - $500', '៣០០ ដល់ ៥០០$'
      - Negotiable: 'negotiable', 'competitive', 'ចរចា'
    """
    raw_text = text or ""
    # Strip URLs so paths/slashes (e.g. ' / https://t.me/...') and query coords never pollute salary/period parsing
    text_no_urls = re.sub(r'https?://\S+', ' ', raw_text)
    text_lower = text_no_urls.lower()
    is_negotiable = any(w in text_lower for w in ["negotiable", "competitive", "ចរចា"])

    khmer_digits = str.maketrans("០១២៣៤៥៦៧៨៩", "0123456789")
    cleaned = text_no_urls.translate(khmer_digits)
    cleaned = re.sub(r"(\d),(\d)", r"\1\2", cleaned)
    cleaned = re.sub(r"(\d),(\d)", r"\1\2", cleaned)

    currency_tok = r"(?:\$|usd|khr|៛|ដុល្លារ|រៀល)"
    num_tok = r"(\d{1,9}(?:\.\d{1,2})?)"
    range_pat = re.compile(
        rf"(?:{currency_tok}\s*)?{num_tok}\s*{currency_tok}?\s*(?:[-–—~]|to|ដល់)\s*(?:{currency_tok}\s*)?{num_tok}\s*{currency_tok}?(?:\s*(?:/|per)\s*(?:mo|month|hr|hrs|hour|hours|day|days|yr|year|ខែ|ម៉ោង|ថ្ងៃ|ឆ្នាំ)|\s+(?:រៀល\s*/\s*ក្នុងមួយខែ|ក្នុង(?:មួយ|១)(?:ខែ|ម៉ោង|ថ្ងៃ|ឆ្នាំ)))?",
        re.IGNORECASE,
    )
    single_pat = re.compile(
        rf"(?:(?:{currency_tok}\s*){num_tok}|{num_tok}\s*{currency_tok})(?:\s*(?:\+|/|per)\s*(?:mo|month|hr|hrs|hour|hours|day|days|yr|year|ខែ|ម៉ោង|ថ្ងៃ|ឆ្នាំ)|k\b|ក្នុង(?:មួយ|១)(?:ខែ|ម៉ោង|ថ្ងៃ|ឆ្នាំ))?",
        re.IGNORECASE,
    )

    # Scan line by line so schedule lines ('8 hours/Day', 'Annual Leave') never mix with salary lines
    lines = [ln.strip() for ln in cleaned.splitlines() if ln.strip()] or [cleaned]
    for line in lines:
        line_low = line.lower()
        if _NON_COMPENSATION_LINE_RE.search(line_low) and not any(
            k in line_low for k in ("salary", "ប្រាក់ខែ", "ប្រាក់បៀវត្ស", "ប្រាក់សរុប")
        ):
            continue

        range_match = range_pat.search(line)
        if range_match:
            full_match = range_match.group(0)
            full_low = full_match.lower()
            has_curr = any(c in full_low for c in ("$", "usd", "khr", "៛", "ដុល្លារ", "រៀល"))
            has_sal_cue = any(k in line_low for k in ("salary", "ប្រាក់ខែ", "ប្រាក់បៀវត្ស", "ប្រាក់សរុប"))
            if has_curr or has_sal_cue:
                min_val = float(range_match.group(1))
                max_val = float(range_match.group(2))
                sal_curr = _detect_salary_currency(full_match, cleaned)
                local_win = line[max(0, range_match.start() - 20):min(len(line), range_match.end() + 25)]
                sal_period = _detect_salary_period(local_win)
                if sal_period == "monthly" and local_win != line:
                    sal_period = _detect_salary_period(line)
                min_threshold = (
                    1.0 if (sal_curr == "USD" and sal_period == "hourly" and has_curr)
                    else (5.0 if (sal_curr == "USD" and sal_period == "daily") else (10.0 if sal_curr == "USD" else 1000.0))
                )
                if min_val >= min_threshold and min_val <= max_val:
                    return min_val, max_val, sal_curr, sal_period, is_negotiable

        single_match = single_pat.search(line)
        if single_match:
            val_str = single_match.group(1) or single_match.group(2)
            if val_str:
                val = float(val_str)
                sal_curr = _detect_salary_currency(single_match.group(0), line)
                local_win = line[max(0, single_match.start() - 20):min(len(line), single_match.end() + 25)]
                sal_period = _detect_salary_period(local_win)
                if sal_period == "monthly" and local_win != line:
                    sal_period = _detect_salary_period(line)
                if sal_curr == "USD":
                    threshold = 1.0 if sal_period == "hourly" else (5.0 if sal_period == "daily" else 20.0)
                else:
                    threshold = 2000.0 if sal_period == "hourly" else (10000.0 if sal_period == "daily" else 50000.0)
                if val >= threshold:
                    return val, val, sal_curr, sal_period, is_negotiable

    default_curr = _detect_salary_currency(cleaned)
    return None, None, default_curr, "monthly", is_negotiable


def _parse_openings_from_text(text: str) -> int:
    """
    Detect number of openings from post text.
    Examples: '2 vacancies', 'hiring 3 people', '(5 positions)'
    """
    patterns = [
        r'(\d+)\s+(?:vacancy|vacancies|opening[s]?|position[s]?|slot[s]?)',
        r'hiring\s+(\d+)',
        r'\((\d+)\s+(?:vacancy|vacancies|position[s]?)\)',
        r'need[s]?\s+(\d+)',
    ]
    for pat in patterns:
        m = re.search(pat, text, re.IGNORECASE)
        if m:
            try:
                return max(1, int(m.group(1)))
            except ValueError:
                pass
    return 1


def _parse_deadline_from_text(text: str) -> Optional[date]:
    """
    Parse deadline/closing date from post text.
    Examples: 'Deadline: 30 Nov 2024', 'Apply by: 2024-11-30', 'Closing: Nov 30'
    """
    deadline_markers = [
        r'(?:deadline|closing|apply by|due by|close[sd]? on|expires?)[:\s]+([A-Za-z0-9 ,\-/]+)',
    ]
    date_formats = [
        "%d %b %Y", "%d %B %Y", "%B %d, %Y", "%b %d, %Y",
        "%Y-%m-%d", "%d/%m/%Y", "%d-%m-%Y",
    ]
    for pat in deadline_markers:
        m = re.search(pat, text, re.IGNORECASE)
        if m:
            raw = m.group(1).strip()[:30]
            for fmt in date_formats:
                try:
                    return datetime.strptime(raw, fmt).date()
                except ValueError:
                    pass
    return None


def _extract_company_url(text: str, post_url: str) -> Optional[str]:
    """
    Extract company website URL from post text (skip Telegram, aggregator footers, forms, and map pins).
    """
    SKIP_URL_MARKERS = (
        "t.me", "internship-hub-cambodia", "maps.app.goo.gl", "goo.gl/maps",
        "maps.google.com", "forms.gle", "docs.google.com/forms",
    )
    urls = re.findall(r'https?://[^\s<>"]+', text)
    for url in urls:
        u_low = url.lower().rstrip("/")
        if url == post_url or any(m in u_low for m in SKIP_URL_MARKERS):
            continue
        if u_low in {"https://www.cambojob.com", "http://www.cambojob.com", "https://cambojob.com"}:
            continue
        if "cambojob.com/jobs/" in u_low:
            continue
        return url
    return None


PROMO_TG_HANDLES = {
    "cambojobchinese", "cambojob", "cbjobopportunity", "internshipscambodia",
    "bongthomcom", "workingnajob", "joinchat", "share", "proxy",
    "job", "jobs", "cambodiajobs", "khmerjobs", "jobmatch",
}


def _select_telegram_application_url(text: str, post_url: str) -> str:
    """Pick the most specific direct apply URL from a Telegram post, ignoring channel footer/map links."""
    SKIP_MARKERS = (
        "internship-hub-cambodia", "maps.app.goo.gl", "goo.gl/maps",
        "maps.google.com",
    )
    urls_in_text = re.findall(r'https?://[^\s<>"]+', text)
    fallback_tme = None
    for u in urls_in_text:
        u_low = u.lower().rstrip("/")
        if any(m in u_low for m in SKIP_MARKERS):
            continue
        if u_low in {"https://www.cambojob.com", "http://www.cambojob.com", "https://cambojob.com"}:
            continue
        if "t.me/" in u_low:
            if not any(p in u_low for p in PROMO_TG_HANDLES) and not fallback_tme:
                fallback_tme = u
            continue
        return u
    return fallback_tme or post_url


def _parse_telegram_contacts(text: str) -> Tuple[Optional[str], Optional[str], Optional[str]]:
    """Extract (apply_telegram, apply_email, apply_phone) from Telegram message text."""
    # Email
    email_match = re.search(r'[\w\.-]+@[\w\.-]+\.\w+', text)
    apply_email = email_match.group(0) if email_match else None

    # Phone (Cambodia patterns: 012 345 678, +855 12 345 678, 088-123-4567, etc.)
    phone_match = re.search(r'(?:\+?855|0)\s*[1-9]\d{1,2}[-\s]?\d{3}[-\s]?\d{3,4}', text)
    apply_phone = phone_match.group(0).strip() if phone_match else None

    # Telegram handle: collect both @username and https://t.me/<username>, excluding email domains & channel footers
    text_without_emails = re.sub(r'[\w\.-]+@[\w\.-]+\.\w+', ' ', text)
    direct_handles = re.findall(r'(?:^|[\s(:>])(@[A-Za-z0-9_]{4,})', text_without_emails)
    tme_links = [
        f"@{m}"
        for m in re.findall(r'https?://t\.me/(?:s/)?([A-Za-z0-9_]{4,})', text_without_emails)
    ]
    EMAIL_DOMAINS = {"@gmail", "@yahoo", "@hotmail", "@outlook", "@icloud", "@proton", "@protonmail"}
    apply_telegram = None
    for handle in direct_handles + tme_links:
        h_low = handle.lower()
        h_clean = h_low.lstrip("@")
        if h_low in EMAIL_DOMAINS or h_clean in PROMO_TG_HANDLES:
            continue
        if "channel" in h_clean or "internship" in h_clean or h_clean.startswith("addstickers"):
            continue
        apply_telegram = handle
        break

    return apply_telegram, apply_email, apply_phone


GENERIC_ANNOUNCEMENT_HEADERS = {
    "internship opportunity", "volunteering opportunity", "job opportunity",
    "career opportunity", "we are hiring", "vacancy announcement",
    "urgent hiring", "hot job", "immediate vacancy", "job vacancy",
    "announcement", "opportunity", "hiring announcement", "ដំណឹងជ្រើសរើសបុគ្គលិក",
    "ជ្រើសរើសបុគ្គលិកបន្ទាន់", "ជ្រើសរើសបុគ្គលិក", "opportunity for freshers",
    "exciting job opportunities", "available positions", "open positions",
    "position available", "positions", "position", "job details",
    "how to apply", "apply now", "apply via", "apply cv via", "apply here",
    "program highlights", "program benefits", "event details",
    "employee benefits", "benefits", "eligibility", "key information",
    "working schedule", "work schedule", "schedule", "job description",
    "stay updated", "requirements", "re-announcement", "part-time job",
    "fresh graduates are welcome to join our team", "សេចក្ដីជូនដំណឹង",
}

TELEGRAM_ROLE_KEYWORDS = [
    'intern', 'developer', 'engineer', 'officer', 'manager', 'assistant',
    'specialist', 'executive', 'accountant', 'designer', 'supervisor',
    'staff', 'talent', 'consultant', 'coordinator', 'lead', 'director',
    'administrator', 'technician', 'sales', 'marketing', 'driver', 'translator',
    'clerk', 'cashier', 'receptionist', 'mechanic', 'architect', 'volunteer',
    'attendant', 'dentist', 'operator', 'editor', 'creator', 'teacher',
    'fellow', 'promoter', 'picker', 'cook', 'chef', 'trainer', 'analyst',
]

TEASER_PREFIXES = [
    'are you', 'looking to', 'looking for', 'ready to', 'here\'s an', 'here’s an', 'here is an',
    'exciting opportunity', 'do you want', 'grow your career', 'join our', 'welcome to',
    'available positions', 'open positions', 'position available', 'who can apply', 'why apply',
    'how to apply', 'stay updated', 'requirements', 'for more information', 'work location',
    'working conditions', 'inclusive workplace', 'apply with', 'apply now', 'apply via',
    'send your cv', 'interested candidates', 'location:', 'address:', 'telegram:',
    'email:', 'phone:', 'industry:', 'salary:', 'basic salary', 'available to work',
    'rotating shifts', 'special staff', 'join as a', 'working hours', 'working days',
    'no prior work experience', 'fresh candidates', 'monday to', 'monday -', 'saturday',
    'nssf', 'annual leave', 'public holidays', 'flexible working', 'for multiple positions',
    'including', 'company trips', 'six-week', 'citizens of', 'events', 'explore jobs',
    'volunteer allowance', 'volunteer certificate', 'volunteer registration',
    'join the', 'the following',
]

DISALLOWED_COMPANY_PHRASES = [
    'our team', 'our company', 'we are', 'we’re', 'we\'re', 'who are',
    'looking to', 'opportunity', 'opportunities', 'non-experience', 'hands-on',
    'candidates', 'shortlisted', 'telegram', 'join', 'benefit', 'apply',
    'contact', 'grow with us', 'passionate and motivated', 'talented and motivated',
    'setthi soem', 'internship hub', 'admin', 'channel', 'join for more', 'for more',
    'cambodia jobs', 'scholarship', 'our growing team', 'growing team',
    'technology & creative team', 'creative team', 'available positions',
    'open positions', 'exciting', 'fresh graduates', 'fellowship',
]


def _clean_header_line(line: str) -> str:
    # Strip unicode symbols, pictographs, regional indicator flags, variation selectors, and bracket formatting
    cleaned = re.sub(
        r'[\[\]\(\)‼️\ufe0f🔴🟢🟡⚡💼📢📣🔔⭐🌟✨🎯💡🚀📌🌱🔹🔸▪️▫️🔎✔️✅📍🏢🕒📅📩📞📲🤝💬🕑🕐⏰🔄👉📥⏳🎉🤔🥰📚✈️🔬🛠️✉️🌏🇺🇸🇰🇭🇫🇷🇯🇵🇨🇳🚨🗓💰📄📝\U0001F300-\U0001FAFF\u2600-\u27BF]',
        ' ',
        line,
    )
    cleaned = re.sub(r'^[\-\*\•\+\–—:\s]+', '', cleaned)
    cleaned = re.sub(
        r'^\s*(?:urgent|hiring|announcement|immediate|vacancy|hot\s*job|re-announcement)\s*[:\-–\s]*',
        '',
        cleaned,
        flags=re.IGNORECASE,
    )
    return re.sub(r'\s+', ' ', cleaned).strip()


def _is_disallowed_company(c: Optional[str]) -> bool:
    if not c or len(c.strip()) < 2 or len(c.strip()) > 80:
        return True
    c_low = c.lower().strip()
    if c_low.startswith(('our ', 'its ', 'the team', 'for ', 'a ', 'an ')) or c_low in {
        'team', 'individuals', 'candidates', 'ដំណឹង', 'សូម', 'យើងខ្ញុំ', 'សេចក្ដីជូនដំណឹង'
    }:
        return True
    if any('\u1780' <= ch <= '\u17ff' for ch in c) and any(k in c for k in ('ដំណឹង', 'ប្រកាស', 'ឱកាស', 'បុគ្គលិក')):
        return True
    return any(p in c_low for p in DISALLOWED_COMPANY_PHRASES)


def _is_teaser_or_header(line: str) -> bool:
    if not line:
        return True
    cleaned = _clean_header_line(line).strip()
    if not cleaned or len(cleaned) < 3:
        return True
    l_low = cleaned.lower().rstrip(':').strip()
    if any(u in l_low for u in ('http://', 'https://', 'www.')):
        return True
    if l_low in GENERIC_ANNOUNCEMENT_HEADERS:
        return True
    if l_low in {
        'motivated', 'passionate', 'talented', 'enthusiastic', 'qualified',
        'experienced', 'dedicated', 'young people', 'candidates', 'individuals',
        'creative', 'dynamic', 'professional', 'student', 'students',
        'for', 'the', 'and', 'with', 'our', 'its', 'via', 'from', 'into',
        'to join our team', 'join our team', 'to join us', 'join us',
        'intern', 'volunteer', 'the following internship positions', 'internship positions',
    }:
        return True
    if any(l_low.startswith(g) for g in GENERIC_ANNOUNCEMENT_HEADERS):
        return True
    if any(l_low.startswith(tp) for tp in TEASER_PREFIXES):
        return True
    if cleaned.lower().rstrip().endswith(('as:', 'as :', 'including:', 'including', 'for:', 'for :', 'internship positions:', 'following positions:')):
        return True
    if re.search(r'\b\d{1,2}(?:[:\.]\d{2})?\s*(?:am|pm)\b|ព្រឹក|ល្ងាច', l_low) and not any(
        re.search(r'\b' + rk + r'\b', l_low) for rk in TELEGRAM_ROLE_KEYWORDS
    ):
        return True
    if re.match(r'^[\d\s:\-\–—/]+$', l_low):
        return True
    if re.search(r'\b(?:usd|khr|\$)\s*\d', l_low) and not any(
        re.search(r'\b' + rk + r'\b', l_low) for rk in TELEGRAM_ROLE_KEYWORDS
    ):
        return True
    return False


def _clean_role_title(t: str) -> str:
    if not t:
        return ""
    t = re.sub(r'^(?:we[\'’]re\s+hiring|we\s+are\s+hiring|hiring|our\s+company\s+(?:urgently\s+)?seeks?)[\s!:\-–]+', '', t, flags=re.IGNORECASE)
    t = re.sub(r'^(?:is|are)?\s*(?:urgently\s+|currently\s+|now\s+)?(?:seeking|seeks?|looking\s+for|hiring|recruiting|inviting|welcoming\s+applications\s+for|now\s+accepting\s+applications\s+for|offering)\s*(?:for\s+)?(?:to\s+hire\s+)?(?:an?\s+|its\s+|multiple\s+|one\s*\(\d+\)\s*)?', '', t, flags=re.IGNORECASE)
    t = re.sub(r'^(?:to\s+hire\s+)?(?:an?\s+|its\s+|one\s*\(\d+\)\s*)?(?:six-week\s+)?', '', t, flags=re.IGNORECASE)
    t = re.sub(r'^(?:an?\s+)?(?:enthusiastic|passionate|motivated|qualified|talented|dynamic|experienced|dedicated)(?:\s*(?:,|and|&)\s*(?:enthusiastic|passionate|motivated|qualified|talented|dynamic|experienced|dedicated))*\s+', '', t, flags=re.IGNORECASE)
    t = re.sub(r'^ផ្នែក\s*(?=[A-Za-z])', '', t)
    t = re.sub(r'\s+to\s+join\s+(?:us|our|its|their|the)\b.*$', '', t, flags=re.IGNORECASE)
    t = re.sub(r'\s+(?:based\s+in|in)\s+(?:Phnom\s*Penh|Siem\s*Reap|Cambodia|Battambang|Sihanoukville).*$', '', t, flags=re.IGNORECASE)
    t = re.sub(r'\s+for\s+(?:students|young\s+talents|candidates|fresh).*$', '', t, flags=re.IGNORECASE)
    t = re.sub(r'\s+(?:USD|\$|KHR)\s*\d+.*$', '', t, flags=re.IGNORECASE)
    t = re.sub(r'\b\d+\s*(?:positions?|posts?|pax|people)\b', '', t, flags=re.IGNORECASE)
    t = re.sub(r'\s*(?:ចំនួន\s*)?[០-៩\d]+\s*(?:នាក់|រូប)\s*$', '', t)
    t = re.sub(r'\s*\(\s*0?\d+\s*\)\s*$', '', t)
    t = re.sub(r'\s+0?\d+$', '', t)
    t = re.sub(r'[\[\]\(\)!\ufe0f\U0001F300-\U0001FAFF\u2600-\u27BF]', ' ', t)
    t = re.sub(r'^[\-\*\•\–—:\s]+', '', t)
    t = re.sub(r'[\-\*\•\–—:\.\s។]+$', '', t)
    return clean_job_title(re.sub(r'\s+', ' ', t).strip()[:100])


def _extract_telegram_title_and_company(lines: List[str], text: str) -> Tuple[str, str, str]:
    """
    Intelligently extracts the job title, raw title, and hiring company from unstructured Telegram post text.
    Strictly eliminates noise phrases, promotional teasers, schedules, and channel admin metadata.
    """
    if not lines:
        return "General Staff", "General Staff", "Cambodia Hiring Organization"

    raw_title = lines[0][:255]
    extracted_company = None
    extracted_title = None

    collapsed_text = re.sub(
        r'(?<![.!?:។៖])\s*\n+\s*(?=[A-Za-z0-9(\u1780-\u17ff])',
        ' ',
        text,
    )
    collapsed_lines = [l.strip() for l in collapsed_text.splitlines() if l.strip()]

    # 1. Khmer patterns
    # 1a. ក្រុមហ៊ុន <Company> ... សម្រាប់តំណែង <Title>
    kh_m = re.search(
        r'ក្រុមហ៊ុន\s+([A-Za-z0-9\s\.\,\&]+?)\s+កំពុង(?:ប្រកាស)?ជ្រើសរើស.*?(?:សម្រាប់តំណែង|ផ្នែក)\s+([^\n\r!📌✅🗓⏰📥📍👉🔗]+)',
        text,
    )
    if kh_m:
        if not _is_disallowed_company(kh_m.group(1).strip()):
            extracted_company = kh_m.group(1).strip()
        extracted_title = kh_m.group(2).strip()

    # 1b. <Company/School> កំពុងជ្រើសរើស(បុគ្គលិក) / ត្រូវការជ្រើសរើស <Title>
    if not extracted_title:
        kh_org_role = re.search(
            r'(?m)^[^\n\r\w\u1780-\u17ff]*([A-Za-z0-9\u1780-\u17ff][^\n\r:!?📌✅🗓⏰📥📍👉]{1,55}?)\s+(?:កំពុង(?:ប្រកាស)?ជ្រើសរើស(?:បុគ្គលិក)?|ត្រូវការជ្រើសរើស)\s*([^\n\r!។📌✅🗓⏰📥📍👉🔗💰]+)',
            text,
        )
        if kh_org_role:
            c_cand = _clean_header_line(kh_org_role.group(1))
            r_cand = _clean_header_line(kh_org_role.group(2))
            if not extracted_company and not _is_disallowed_company(c_cand):
                extracted_company = c_cand
            if r_cand and not _is_teaser_or_header(r_cand):
                extracted_title = r_cand

    # 1c. ដំណឹងជ្រើសរើសបុគ្គលិក <Title> / ជ្រើសរើសបន្ទាន់ផ្នែក <Title>
    if not extracted_title:
        kh_role = re.search(
            r'(?:ដំណឹងជ្រើសរើសបុគ្គលិក|ជ្រើសរើស(?:បន្ទាន់)?ផ្នែក)\s*([^\n\r!។📌✅🗓⏰📥📍👉🔗💰]+)',
            text,
        )
        if kh_role:
            cand = kh_role.group(1).strip()
            if cand.startswith('(') or not cand:
                cand = ""
            elif 'ផ្នែក' in kh_role.group(0) and not cand.startswith('ផ្នែក') and not re.match(r'^[A-Za-z]', cand):
                cand = 'ផ្នែក' + cand
            if cand and not _is_teaser_or_header(cand):
                extracted_title = cand

    # 1d. ឱកាសការងារផ្នែក <Title>
    if not extracted_title:
        kh_opp = re.search(r'ឱកាសការងារផ្នែក\s+([^\n\r!]+?)(?:\s+សម្រាប់|$)', text)
        if kh_opp and not _is_teaser_or_header(kh_opp.group(1)):
            extracted_title = kh_opp.group(1).strip()

    # 2. Campaign volunteer pattern
    if not extracted_title:
        camp_m = re.search(r'join\s+its\s+(.*?)\s+as\s+volunteers?', collapsed_text, re.IGNORECASE)
        if camp_m:
            extracted_title = camp_m.group(1).strip() + ' Volunteer'

    # 3. Headline with 'We’re Hiring! <Title> (x Pax) Join Our Team!'
    if not extracted_title:
        head_m = re.search(r'(?mi)^\s*(?:📣\s*)?(?:we[\'’]re\s+hiring|we\s+are\s+hiring)[\s!:\-–]+(.*?)(?:\s+join\s+our\s+team|\s*\(|\s*!|$)', text)
        if head_m:
            cand = head_m.group(1).strip()
            if len(cand) > 3 and not _is_teaser_or_header(cand):
                extracted_title = cand

    # 4. Explicit 'Organization:' or 'Company:' or 'Employer:' or 'From:'
    if not extracted_company:
        org_m = re.search(r'(?mi)^\s*(?:organization|company|employer|ស្ថាប័ន)\s*[:\-–]\s*([^\n\r]+)', text)
        if org_m and org_m.group(1).strip():
            c_cand = org_m.group(1).strip()
            if not _is_disallowed_company(c_cand):
                extracted_company = c_cand
        else:
            for i, l in enumerate(lines):
                if re.match(r'^(?:organization|company|employer|ស្ថាប័ន)\s*[:\-–]?$', _clean_header_line(l), re.IGNORECASE):
                    for j in range(i+1, min(i+4, len(lines))):
                        nxt = _clean_header_line(lines[j])
                        if nxt and not _is_disallowed_company(nxt):
                            extracted_company = nxt
                            break
                    if extracted_company:
                        break

    if not extracted_company:
        from_m = re.search(r'(?mi)^\s*From:[ \t]*(?:\n[ \t]*)?([A-Za-z0-9 \t\.\&\-\,\(\)]{2,60})', text)
        if from_m:
            c = re.sub(r'\s+', ' ', from_m.group(1)).strip().rstrip('., ')
            if not _is_disallowed_company(c):
                extracted_company = c

    # 5. Explicit 'Position:' / 'Open Positions:' / 'Position Available:'
    if not extracted_title:
        pos_inline = re.search(r'(?mi)^\s*(?:position|តួនាទី)\s*[:\-–]\s*([^\n\r]+)', text)
        if pos_inline:
            cand = pos_inline.group(1).strip()
            if len(cand) > 2 and not _is_teaser_or_header(cand):
                extracted_title = cand

    if not extracted_title:
        for i, l in enumerate(lines):
            cl = _clean_header_line(l)
            if (
                re.search(r'^(?:open\s+positions?|available\s+positions?|positions?\s+available|positions?|តួនាទី|following\s+positions?|recruiting\s+for)\s*[:\-–]?$', cl, re.IGNORECASE)
                or cl.lower().endswith(('following positions:', 'including:', 'open positions:', 'recruiting for:', 'internship positions:', 'team as:'))
            ):
                for j in range(i+1, min(i+8, len(lines))):
                    nl = _clean_header_line(lines[j])
                    if not nl or len(nl) <= 2 or _is_teaser_or_header(nl):
                        continue
                    if any(kw in nl.lower() for kw in ['deadline', 'location', 'http', 'how to apply', 'gain practical', 'requirements', 'apply now']):
                        continue
                    extracted_title = nl
                    break
                if extracted_title:
                    break

    # 6. Company + action verb ('is seeking' / 'seeks' / 'is looking for' / 'is hiring' / 'is now accepting applications for')
    scan_lines = list(dict.fromkeys(collapsed_lines[:10] + lines[:10]))
    for i, line in enumerate(scan_lines):
        cl = _clean_header_line(line)
        if re.match(r'^(?:is|are)\s+(?:currently\s+|urgently\s+|now\s+)?(?:seeking|looking\s+for|hiring|recruiting|welcoming|offering|opening|inviting)', cl, re.IGNORECASE):
            if i > 0 and not extracted_company:
                prev = _clean_header_line(scan_lines[i-1])
                if not _is_disallowed_company(prev):
                    extracted_company = prev

    verb_pat = (
        r'^(.*?)\s+'
        r'(?:is\s+(?:currently\s+|urgently\s+|now\s+)?(?:seeking|looking\s+for|hiring|recruiting|welcoming\s+applications\s+for|opening\s+applications\s+for|offering|inviting|now\s+accepting\s+applications\s+for)'
        r'|(?:currently\s+|urgently\s+|now\s+)?seeks?)'
        r'\s*(?:for\s+)?(?:to\s+hire\s+)?(?:an?\s+|its\s+)?([^\n\r]+)$'
    )
    for line in scan_lines:
        cl = _clean_header_line(line)
        m = re.search(verb_pat, cl, re.IGNORECASE)
        if m:
            c_cand = m.group(1).strip()
            c_cand = re.sub(r'^(?:we\s+are\s+hiring|the)\s+', '', c_cand, flags=re.IGNORECASE).strip()
            c_cand = re.sub(r',\s+(?:an?\s+|which\s+|the\s+|located\s+|based\s+).*$', '', c_cand, flags=re.IGNORECASE).strip()
            c_cand = re.sub(r',\s*$', '', c_cand).strip()
            rest = re.split(r'[.!?\n]', m.group(2).strip())[0].strip()

            if not extracted_company and not _is_disallowed_company(c_cand):
                extracted_company = c_cand

            rest_clean = _clean_role_title(rest)
            if (
                not extracted_title
                and len(rest_clean) > 2
                and not _is_teaser_or_header(rest_clean)
                and not any(w in rest_clean.lower() for w in [
                    'passionate', 'talented', 'candidates', 'individuals',
                    'interns for', 'applications for', 'team through', 'team as',
                    'young people', 'for multiple', 'multiple internship',
                    'following', 'internship positions',
                ])
            ):
                extracted_title = rest_clean
            if extracted_company and extracted_title:
                break

    # 7. 'join <Company> as a <Title>' / 'We are looking for a <Title>' / 'Our company seeks a <Title>'
    if not extracted_title:
        as_m = re.search(r'\bjoin\s+([A-Za-z0-9\s\.\&\-\(\)]{2,50}?)\s+as\s+an?\s+([A-Za-z0-9\s\&\-/]{3,60}?)(?:!|\.|$)', collapsed_text, re.IGNORECASE)
        if as_m:
            c_cand = as_m.group(1).strip()
            t_cand = as_m.group(2).strip()
            if not extracted_company and not _is_disallowed_company(c_cand):
                extracted_company = c_cand
            if not _is_teaser_or_header(t_cand):
                extracted_title = t_cand

    if not extracted_title:
        we_m = re.search(r'(?:we\s*are|we’re|we\'re|our\s+company)\s+(?:urgently\s+)?(?:looking\s+for|seeks?|seeking)\s+(?:to\s+hire\s+)?(?:an?\s+)?(.*?)(?:\s+to\s+join|\s*!|\s*\.|$)', collapsed_text, re.IGNORECASE)
        if we_m:
            cand = _clean_role_title(we_m.group(1).strip())
            if cand and len(cand) > 2 and not _is_teaser_or_header(cand):
                extracted_title = cand

    # 8. Corporate suffix detection for company
    if not extracted_company:
        for line in lines[:8]:
            cl = _clean_header_line(line)
            if re.search(r'\b(?:co\.?,?\s*ltd|inc\.|corp\.?|group|bank|microfinance|school|hotel|clinic|hospital)\b', cl, re.IGNORECASE):
                c_line = re.sub(r'\s*(?:is\s+seeking|is\s+looking\s+for|looking\s+for|needs|is\s+hiring|is\s+currently|is\s+now|seeks?).*$', '', cl, flags=re.IGNORECASE).strip()
                if not _is_disallowed_company(c_line):
                    extracted_company = c_line
                    break

    # 9. 'Join <Company>' (word-bounded so 'Great' never matches 'at')
    if not extracted_company:
        join_m = re.search(r'\b(?:join|at)\s+([A-Za-z0-9\s\.\&]{2,40})(?:!|\.|\s*–|\s*-|$)', text, re.IGNORECASE)
        if join_m:
            c = join_m.group(1).strip()
            if not _is_disallowed_company(c):
                extracted_company = c

    # 10. Scan for whole-word role keywords across short clean lines if title is still missing or a teaser
    if not extracted_title or _is_teaser_or_header(extracted_title):
        for line in lines:
            cl = _clean_header_line(line)
            if _is_teaser_or_header(cl) or len(cl.split()) > 8:
                continue
            if any(re.search(r'\b' + re.escape(rk) + r'\b', cl.lower()) for rk in TELEGRAM_ROLE_KEYWORDS):
                cand = _clean_role_title(cl)
                if len(cand) > 2 and not _is_teaser_or_header(cand):
                    extracted_title = cand
                    break

    # Final cleaning of title and fallbacks
    final_title = _clean_role_title(extracted_title or '')
    if not final_title or len(final_title) < 2 or _is_teaser_or_header(final_title):
        final_title = "General Staff"

    if not extracted_company or _is_disallowed_company(extracted_company):
        extracted_company = "Cambodia Hiring Organization"
    else:
        extracted_company = re.sub(r'\s+', ' ', extracted_company).strip()

    return final_title[:100], raw_title[:255], extracted_company[:100]


def _compute_telegram_parse_confidence(
    title: str,
    company: str,
    has_contact: bool,
    description: str,
) -> float:
    """Compute heuristic confidence [0.40, 1.00] for parsed Telegram job structure."""
    score = 0.40
    if title and title not in {"General Staff", "Untitled Job", "Job Vacancy"}:
        score += 0.25
    if company and company not in {"Cambodia Hiring Organization", "Hiring Organization"}:
        score += 0.20
    if has_contact:
        score += 0.10
    if description and len(description.strip()) >= 120:
        score += 0.05
    return round(min(1.0, score), 2)


_NON_JOB_TELEGRAM_RE = re.compile(
    r'\[\s*cjcc\s+job\s+fair[^\]]*\]|\byseali\s+professional\s+exchange\b|\byoung\s+leaders\s+fellowship\b|ពិព័រណ៍ការងារ',
    re.IGNORECASE,
)


def _is_non_job_telegram_post(text: str) -> bool:
    """Strictly identify event banners or overseas exchange fellowships rather than job vacancies."""
    clean = (text or "").strip()
    if len(clean) < 40:
        return True
    return bool(_NON_JOB_TELEGRAM_RE.search(clean))


_GENERIC_SCRAPED_TITLES = {"general staff", "untitled job", "job vacancy", "job opportunities", "hiring", "to join our team", ""}
_GENERIC_SCRAPED_COMPANIES = {"cambodia hiring organization", "hiring organization", "unknown", "unknown company", ""}


def _maybe_enrich_telegram_with_gemini(
    raw_text: str,
    title: str,
    company: str,
    normalized_location: str,
    parse_conf: float,
) -> Tuple[str, str, str]:
    """
    Use Gemini ONLY when heuristic parsing is low-confidence or yielded a generic placeholder.
    Never modifies contact fields and returns inputs untouched when offline/unconfigured.
    """
    from app.services.gemini_client import generate_json, is_gemini_configured

    weak_title = (title or "").strip().lower() in _GENERIC_SCRAPED_TITLES
    weak_company = (company or "").strip().lower() in _GENERIC_SCRAPED_COMPANIES
    if not (weak_title or weak_company or parse_conf < 0.70):
        return title, company, normalized_location
    if not is_gemini_configured():
        return title, company, normalized_location

    prompt = (
        "Extract clean structured Cambodian job fields from this Telegram post as JSON ONLY (no markdown). "
        "Keys: title (concise role name or null if none named), company (employer name or null), "
        "location (Cambodian city/province in English or null).\n\n"
        f"Post:\n{(raw_text or '')[:1200]}"
    )
    parsed = generate_json(prompt, timeout=6.0)
    if not parsed:
        return title, company, normalized_location

    new_title = title
    cand_title = str(parsed.get("title") or "").strip()
    if weak_title and cand_title and cand_title.lower() not in _GENERIC_SCRAPED_TITLES and len(cand_title) <= 100:
        new_title = cand_title

    new_company = company
    cand_comp = str(parsed.get("company") or "").strip()
    if weak_company and cand_comp and cand_comp.lower() not in _GENERIC_SCRAPED_COMPANIES and not _is_disallowed_company(cand_comp):
        new_company = cand_comp[:100]

    new_loc = normalized_location
    cand_loc = str(parsed.get("location") or "").strip()
    if cand_loc and normalized_location == "Phnom Penh, Cambodia" and "phnom penh" not in cand_loc.lower():
        mapped_loc = _normalize_location(cand_loc.lower())
        if mapped_loc != "Phnom Penh, Cambodia":
            new_loc = mapped_loc

    return new_title, new_company, new_loc


def scrape_and_ingest_telegram(db: Session, channel_or_url: str = "internshipscambodia", pages: int = 1, process_immediately: bool = True) -> dict:
    """
    Scrapes live vacancies from public Telegram channel or URL preview
    and ingests them into the PostgreSQL database.

    Supports multi-page pagination via ?before=<oldest_post_id> when pages > 1.
    Fills all 25 job_listings schema fields where extractable from post text.
    """
    channel_username = extract_channel_username(channel_or_url)
    headers = {
        'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36'
    }

    messages = []
    seen_data_posts: set[str] = set()
    before_id: Optional[int] = None

    for page_idx in range(max(1, pages)):
        url = (
            f"https://t.me/s/{channel_username}"
            if before_id is None
            else f"https://t.me/s/{channel_username}?before={before_id}"
        )
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req, timeout=15) as response:
            html = response.read().decode('utf-8')

        soup = BeautifulSoup(html, 'html.parser')
        page_msgs = soup.find_all('div', class_='tgme_widget_message_wrap')
        if not page_msgs:
            break

        page_ids: List[int] = []
        for msg in page_msgs:
            msg_div = msg.find('div', class_='tgme_widget_message')
            data_post = msg_div.get('data-post', '') if msg_div else ''
            if data_post and data_post in seen_data_posts:
                continue
            if data_post:
                seen_data_posts.add(data_post)
                try:
                    page_ids.append(int(data_post.split('/')[-1]))
                except ValueError:
                    pass
            messages.append(msg)

        if not page_ids:
            break
        next_before = min(page_ids)
        if before_id is not None and next_before >= before_id:
            break
        before_id = next_before
        if page_idx + 1 < pages:
            time.sleep(0.5)

    # Load master skills catalog and resolve channel Source record once
    all_skills = db.query(Skill).all()
    tg_source_obj = db.query(Source).filter(Source.url.ilike(f"%t.me/{channel_username}%")).first()
    tg_source_id = tg_source_obj.id if tg_source_obj else None

    new_jobs_count = 0
    duplicates_skipped = 0
    staged_pending = 0

    for msg in messages:
        text_elem = msg.find('div', class_='tgme_widget_message_text')
        if not text_elem:
            continue
        text = text_elem.get_text(separator="\n").strip()

        link_elem = msg.find('a', class_='tgme_widget_message_date')
        post_url = link_elem['href'] if link_elem and 'href' in link_elem.attrs else ""
        if not post_url:
            continue

        lines = [line.strip() for line in text.split("\n") if line.strip()]
        if len(lines) < 2 or _is_non_job_telegram_post(text):
            continue

        text_lower = text.lower()
        edited_elem = msg.find('span', class_='tgme_widget_message_edited')
        edited_at = datetime.now(timezone.utc) if edited_elem else None

        # --- source_post_id: extract numeric post ID from URL ---
        post_id_match = re.search(r'/(\d+)$', post_url)
        source_post_id = post_id_match.group(1) if post_id_match else None

        # --- title, raw_title, company: intelligent structured extraction ---
        title, raw_title, company = _extract_telegram_title_and_company(lines, text)

        # --- posted_at: parse from <time> element ---
        date_elem = msg.find('time')
        posted_date = None
        if date_elem and 'datetime' in date_elem.attrs:
            try:
                posted_date = datetime.fromisoformat(
                    date_elem['datetime'].replace("Z", "+00:00")
                ).date()
            except Exception:
                posted_date = datetime.utcnow().date()

        # --- work_arrangement, job_type, experience_level ---
        work_arrangement = normalize_work_arrangement(title=title, text=text, default="on-site")
        job_type = normalize_job_type(title=title, text=text)

        # --- location & normalized_location ---
        loc_hint = _extract_location_hint(text)
        normalized_location = _normalize_location(loc_hint or text_lower)
        if loc_hint and normalized_location == "Phnom Penh, Cambodia" and "phnom penh" not in loc_hint.lower() and "ភ្នំពេញ" not in loc_hint.lower():
            normalized_location = _normalize_location(text_lower)
        location = normalized_location.replace(", Cambodia", "").strip() or "Phnom Penh"

        # --- salary ---
        salary_min, salary_max, salary_currency, salary_period, is_negotiable = _parse_salary_from_text(text)

        # --- openings ---
        openings = _parse_openings_from_text(text)

        # --- deadline ---
        deadline = _parse_deadline_from_text(text)

        # --- application_url: direct apply URL (ignoring portal footers & map links) ---
        company_url = _extract_company_url(text, post_url)
        application_url = _select_telegram_application_url(text, post_url)

        # Extract Telegram contact methods
        apply_tg, apply_em, apply_ph = _parse_telegram_contacts(text)
        parse_conf = _compute_telegram_parse_confidence(
            title=title,
            company=company,
            has_contact=bool(apply_tg or apply_em or apply_ph or application_url != post_url),
            description=text,
        )

        # Look up existing RawScrapedJob early so unchanged old posts don't re-burn Gemini quota
        lang = "km" if any('\u1780' <= c <= '\u17ff' for c in text) else "en"
        channel_handle = f"@{channel_username}"
        now_utc = datetime.now(timezone.utc)
        post_id_str = str(source_post_id or post_url)
        existing_raw = db.query(RawScrapedJob).filter(
            RawScrapedJob.source_platform == "telegram",
            RawScrapedJob.source_name == channel_handle,
            RawScrapedJob.external_id == post_id_str,
        ).first()
        is_unchanged_existing = bool(existing_raw and (existing_raw.raw_text or "").strip() == text.strip())

        # Smart Scraper Rescue: invoke Gemini ONLY on new/edited posts when parser confidence is low
        if not is_unchanged_existing:
            title, company, normalized_location = _maybe_enrich_telegram_with_gemini(
                raw_text=text,
                title=title,
                company=company,
                normalized_location=normalized_location,
                parse_conf=parse_conf,
            )
        elif existing_raw.raw_title and existing_raw.raw_company:
            title = existing_raw.raw_title
            company = existing_raw.raw_company
            normalized_location = _normalize_location(existing_raw.raw_location) if existing_raw.raw_location else normalized_location

        location = normalized_location.replace(", Cambodia", "").strip() or "Phnom Penh"
        parse_conf = _compute_telegram_parse_confidence(
            title=title,
            company=company,
            has_contact=bool(apply_tg or apply_em or apply_ph or application_url != post_url),
            description=text,
        )

        # --- dedup_hash: cross-source normalized SHA-256 ---
        dedup_hash = make_dedup_hash(title, company, normalized_location or location)

        # Automatic Classification for Ingested Telegram Post (skip extra Gemini call on unchanged existing rows)
        if is_unchanged_existing:
            from app.services.job_classifier import rule_based_classify
            classification = rule_based_classify(title, text, company)
            if existing_work := (existing_raw.raw_work_arrangement or ""):
                classification["work_arrangement"] = existing_work
            existing_jl = db.query(JobListing).filter(JobListing.source_url == post_url).first()
            if existing_jl and existing_jl.job_category and existing_jl.job_category != "Unknown":
                classification["job_category"] = existing_jl.job_category
                classification["job_subcategory"] = existing_jl.job_subcategory or "Unknown"
                classification["job_level"] = existing_jl.job_level or classification["job_level"]
                classification["classification_confidence"] = existing_jl.classification_confidence or classification["classification_confidence"]
                classification["classification_source"] = existing_jl.classification_source or "rule"
        else:
            classification = classify_job(
                title=title,
                description=text,
                company=company,
                existing_work_arrangement=work_arrangement
            )
        final_work_arrangement = normalize_work_arrangement(
            raw_val=classification.get("work_arrangement"),
            default=work_arrangement,
        )
        experience_level = canonicalize_experience_level(
            classification.get("job_level"),
            title=title,
            fallback="internship" if job_type == "internship" else "entry",
        )

        # 2. Professional Quality Gate & Normalization before syncing to JobListing
        cleaned_title = clean_job_title(title)
        if cleaned_title.lower() in GENERIC_TITLES:
            recovered = recover_title_from_description(text)
            if recovered:
                cleaned_title = recovered

        reject_noise, reject_reason = is_non_job_post(
            cleaned_title, company, text, raw_title=raw_title
        )
        if reject_noise:
            _record_raw_stage_lineage(
                db,
                platform="telegram",
                source_name=channel_handle,
                payload={
                    "source_id": tg_source_obj.id if tg_source_obj else None,
                    "source_post_id": post_id_str,
                    "source_url": post_url,
                    "raw_title": raw_title or title,
                    "title": title,
                    "company": company,
                    "location": location,
                    "posted_at": posted_date,
                    "deadline": deadline,
                    "application_url": application_url,
                    "apply_email": apply_em,
                    "apply_phone": apply_ph,
                    "apply_telegram": apply_tg,
                },
                raw_text=text,
                target_job=None,
                is_new=False,
                dup_of=None,
                raw_language=lang,
                rejection_reason=reject_reason or "non_job_post",
            )
            logger.debug("Skipping non-job Telegram post %s (%s): %r", post_id_str, reject_reason, cleaned_title)
            continue

        final_category = infer_category_fallback(
            classification.get("job_category"), cleaned_title, text
        )
        final_subcategory = infer_job_subcategory(
            final_category, cleaned_title, text, classification.get("job_subcategory")
        )
        final_job_level = canonical_job_level(
            classification.get("job_level"), experience_level, cleaned_title
        )

        # Sync to JobListing table using dedup_manager
        job_payload = {
            "source_id": tg_source_id,
            "title": cleaned_title,
            "raw_title": raw_title,
            "company": company,
            "company_url": company_url,
            "company_logo_url": resolve_company_logo_url(None, None, company_url, None),
            "location": location,
            "normalized_location": normalized_location,
            "experience_level": experience_level,
            "job_type": job_type,
            "salary_min": salary_min,
            "salary_max": salary_max,
            "salary_currency": salary_currency,
            "salary_period": salary_period,
            "is_negotiable": is_negotiable,
            "openings": openings,
            "description": text,
            "source": "Telegram",
            "source_url": post_url,
            "source_post_id": source_post_id,
            "application_url": application_url,
            "apply_email": apply_em,
            "apply_phone": apply_ph,
            "apply_telegram": apply_tg,
            "work_arrangement": final_work_arrangement,
            "job_category": final_category,
            "job_subcategory": final_subcategory,
            "job_level": final_job_level,
            "classification_confidence": classification.get("classification_confidence", 0.7),
            "classification_source": classification.get("classification_source", "rule"),
            "posted_at": posted_date,
            "deadline": deadline,
        }
        if not process_immediately:
            # Stage 1 ONLY: land untouched raw post as pending; Stage 2 (raw_processor / EP-30) will clean & classify it
            _record_raw_stage_lineage(
                db,
                platform="telegram",
                source_name=f"@{channel_username}",
                payload=job_payload,
                raw_text=text,
                target_job=None,
                is_new=False,
                dup_of=None,
                raw_language=lang,
            )
            staged_pending += 1
            continue

        target_job, is_new, dup_of = save_job_with_dedup(db, job_payload)
        _record_raw_stage_lineage(
            db,
            platform="telegram",
            source_name=f"@{channel_username}",
            payload=job_payload,
            raw_text=job_payload.get("description") or raw_text_body if "raw_text_body" in locals() else (job_payload.get("description") or ""),
            target_job=target_job,
            is_new=is_new,
            dup_of=dup_of,
            raw_language=lang,
        )
        if is_new and dup_of is None:
            new_jobs_count += 1
        elif dup_of is not None:
            duplicates_skipped += 1

    if tg_source_obj:
        tg_source_obj.last_scraped_at = datetime.now(timezone.utc)
    db.commit()
    enrich_companies_safely(db)
    total_jobs = db.query(JobListing).count()

    return {
        "status": "success",
        "channel": f"@{channel_username}",
        "new_jobs_added": new_jobs_count,
        "staged_pending": staged_pending,
        "duplicates_skipped": duplicates_skipped,
        "total_jobs": total_jobs
    }


def _detect_source_name(url: str) -> str:
    """Derive clean source name from domain."""
    domain = urllib.parse.urlparse(url).netloc.lower()
    if "linkedin" in domain:
        return "LinkedIn"
    if "bongthom" in domain:
        return "BongThom"
    if "jobnet" in domain:
        return "JobNet"
    if "cambojob" in domain:
        return "CamboJob"
    if "khmer24" in domain:
        return "Khmer24"
    if "workingna" in domain:
        return "Workingna"
    # Format general domain as Clean Title (e.g. example.com -> Example)
    clean_domain = domain.replace("www.", "").split(".")[0]
    return clean_domain.capitalize() if clean_domain else "Web Aggregator"


def _get_or_create_source(
    db: Session,
    name: str,
    code: str,
    platform_type: str,
    url: str,
    logo_url: Optional[str] = None,
) -> Source:
    """Fetch existing master Source record or register it cleanly."""
    source_obj = db.query(Source).filter(Source.code == code).first()
    if not source_obj:
        source_obj = Source(
            name=name,
            code=code,
            platform_type=platform_type,
            url=url,
            logo_url=logo_url,
            is_active=True,
            scrape_interval_minutes=120,
        )
        db.add(source_obj)
        db.flush()
    return source_obj


def _upsert_web_job_record(db: Session, payload: Dict[str, Any], dedup_hash: str) -> None:
    """Legacy no-op shim: unified raw staging is now persisted exclusively in `raw_scraped_jobs`."""
    return None


def _is_linkedin_blocked(html: str, final_url: str = "") -> Optional[str]:
    """Detect whether LinkedIn returned an authwall, login prompt, or anti-bot gate."""
    url_low = (final_url or "").lower()
    if any(p in url_low for p in ("/authwall", "/login", "/checkpoint", "/uas/login")):
        return "authwall"
    lower = (html or "").lower()
    auth_markers = ("sign in | linkedin", "sign up | linkedin", "join linkedin", "security verification")
    if any(m in lower for m in auth_markers) and "base-card" not in lower and "show-more-less-html__markup" not in lower:
        return "authwall"
    if len(lower.strip()) < 200:
        return "empty_or_throttled"
    return None


def _fetch_linkedin_html(url: str, timeout: int = 12) -> Tuple[Optional[str], Optional[str]]:
    """
    Fetch a public unauthenticated LinkedIn guest page without cookies or anti-bot bypass.
    Returns (html, error_reason). error_reason is None on success, or 'rate_limited', 'authwall', etc.
    """
    req = urllib.request.Request(url, headers=LINKEDIN_HEADERS)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as response:
            final_url = response.geturl() or url
            html = response.read().decode('utf-8', errors='replace')
            blocked = _is_linkedin_blocked(html, final_url)
            if blocked:
                return None, blocked
            return html, None
    except urllib.error.HTTPError as exc:
        if exc.code in (429, 999, 403):
            return None, "rate_limited"
        return None, f"http_{exc.code}"
    except Exception as exc:
        return None, f"network_error: {exc}"


def _extract_linkedin_job_id(url: str, card=None) -> Optional[str]:
    """Extract numeric LinkedIn job posting ID from entity URN or URL slug."""
    if card is not None:
        urn = card.get("data-entity-urn") or ""
        m_urn = re.search(r'jobPosting:(\d+)', urn)
        if m_urn:
            return m_urn.group(1)
    clean_url = (url or "").split("?")[0]
    m_url = re.search(r'(?:/view/|-)\s*(\d{7,})(?:/|$)', clean_url)
    return m_url.group(1) if m_url else None


def _map_linkedin_job_type_and_level(
    emp_type: str,
    seniority: str,
    title: str,
    desc: str
) -> Tuple[str, str]:
    """Map LinkedIn employment criteria and title keywords into standard JobMatch domains."""
    job_type = normalize_job_type(
        job_type_raw=f"{emp_type or ''} {seniority or ''}",
        title=title,
        text=desc,
    )
    fallback = "internship" if job_type == "internship" else ("mid" if "associate" in f"{title} {desc}".lower() else "entry")
    exp_level = canonicalize_experience_level(
        level_raw=seniority,
        seniority_raw=emp_type,
        title=title,
        fallback=fallback,
    )
    return job_type, exp_level


def _validate_public_http_url(raw_url: str) -> Tuple[Optional[str], Optional[str]]:
    """
    Strictly allow public http/https URLs and block local/private SSRF targets and non-HTTP schemes.
    Returns (normalized_url, error_message).
    """
    cleaned = (raw_url or "").strip()
    if "://" in cleaned and not cleaned.lower().startswith(("http://", "https://")):
        return None, "Only public http:// or https:// URLs are permitted."
    if not cleaned.lower().startswith(("http://", "https://")):
        cleaned = "https://" + cleaned

    parsed = urllib.parse.urlparse(cleaned)
    host = (parsed.hostname or "").lower()
    if not host or host in {"localhost", "127.0.0.1", "0.0.0.0", "::1"} or host.endswith(".local"):
        return None, "Local/internal hostnames are strictly blocked."
    try:
        ip_obj = ipaddress.ip_address(host)
        if ip_obj.is_private or ip_obj.is_loopback or ip_obj.is_link_local or ip_obj.is_reserved or ip_obj.is_multicast:
            return None, "Private or loopback IP addresses are strictly blocked."
    except ValueError:
        if "." not in host:
            return None, "Invalid public hostname."
        # Guard DNS rebinding / localhost aliases (only block when DNS actually resolves to a non-public IP)
        try:
            for _, _, _, _, sockaddr in socket.getaddrinfo(host, None):
                resolved_ip = ipaddress.ip_address(sockaddr[0])
                if (
                    resolved_ip.is_private
                    or resolved_ip.is_loopback
                    or resolved_ip.is_link_local
                    or resolved_ip.is_reserved
                    or resolved_ip.is_multicast
                ):
                    return None, "Hostname resolves to a private or loopback IP address."
        except OSError:
            pass
    return cleaned, None


def _is_linkedin_host(url: str) -> bool:
    host = (urllib.parse.urlparse(url).hostname or "").lower()
    return host == "linkedin.com" or host.endswith(".linkedin.com")


def _is_cambodia_linkedin_location(raw_loc: str, location_filter: str = "Cambodia") -> bool:
    """Strictly verify a LinkedIn card belongs to Cambodia when scraping Cambodian vacancies."""
    if "cambodia" not in (location_filter or "cambodia").lower():
        return True
    low = (raw_loc or "").lower().strip()
    if not low or "cambodia" in low or "ភ្នំពេញ" in low:
        return True
    for variations in CAMBODIA_PROVINCE_REGISTRY.values():
        for var in variations:
            if len(var) > 3 and var in low:
                return True
    return False


def _parse_linkedin_card(card) -> Optional[Dict[str, Any]]:
    """Extract strictly validated vacancy card attributes from a LinkedIn public search .base-card."""
    title_el = card.find('h3', class_='base-search-card__title')
    comp_el = card.find('h4', class_='base-search-card__subtitle')
    link_el = card.find('a', class_='base-card__full-link')
    loc_el = card.find('span', class_='job-search-card__location')
    time_el = card.find('time')
    img_el = card.find('img', class_='artdeco-entity-image') or card.find('img')

    title = title_el.get_text(" ", strip=True) if title_el else ""
    company = comp_el.get_text(" ", strip=True) if comp_el else ""
    raw_url = link_el.get('href', '').strip() if link_el else ""
    clean_url = raw_url.split("?")[0] if raw_url else ""

    if not title or len(title) < 3 or not clean_url:
        return None
    # Strictly reject masked/obfuscated LinkedIn placeholder cards (e.g. '*****') or sign-in teasers
    if set(title.replace(" ", "")) <= {"*"} or set((company or "*").replace(" ", "")) <= {"*"}:
        return None
    t_low = title.lower()
    if any(m in t_low for m in ("sign in", "sign up", "join linkedin", "security verification")) or _is_teaser_or_header(title):
        return None
    if not _is_linkedin_host(clean_url):
        return None

    company = _clean_linkedin_company(company)

    comp_link = comp_el.find('a') if comp_el else None
    company_url = comp_link.get('href', '').split("?")[0] if comp_link and comp_link.get('href') else None

    logo_url = None
    if img_el:
        cand_logo = (img_el.get('data-delayed-url') or img_el.get('src') or "").strip()
        ghost_url = (img_el.get('data-ghost-url') or "").strip()
        if cand_logo and cand_logo != ghost_url and "ghost" not in cand_logo.lower():
            logo_url = cand_logo

    posted_date = datetime.now(timezone.utc).date()
    if time_el and time_el.get('datetime'):
        try:
            posted_date = datetime.fromisoformat(time_el['datetime'].replace("Z", "+00:00")).date()
        except Exception:
            pass

    job_id = _extract_linkedin_job_id(clean_url, card=card)
    raw_location = loc_el.get_text(" ", strip=True) if loc_el else "Phnom Penh, Cambodia"

    return {
        "job_id": job_id,
        "title": title[:100],
        "raw_title": title[:255],
        "company": company[:150],
        "company_url": company_url,
        "company_logo_url": logo_url,
        "location": raw_location,
        "posted_at": posted_date,
        "source_url": clean_url,
    }


def _parse_linkedin_guest_detail_html(html: str) -> Dict[str, Any]:
    """Parse description, title/company/location fallbacks, and criteria from guest jobPosting HTML."""
    soup = BeautifulSoup(html, 'html.parser')
    desc_el = soup.find('div', class_='show-more-less-html__markup')
    description = desc_el.get_text(separator="\n", strip=True) if desc_el else ""

    title_el = soup.find('h2', class_='top-card-layout__title') or soup.find('h1')
    comp_el = soup.find('a', class_='topcard__org-name-link') or soup.find('span', class_='topcard__flavor')
    loc_el = soup.find('span', class_='topcard__flavor--bullet')
    img_el = soup.find('img', class_='artdeco-entity-image')

    criteria: Dict[str, str] = {}
    for li in soup.find_all('li', class_='description__job-criteria-item'):
        h3 = li.find('h3')
        sp = li.find('span')
        if h3 and sp:
            criteria[h3.get_text(" ", strip=True).lower()] = sp.get_text(" ", strip=True)

    logo_url = None
    if img_el:
        cand_logo = (img_el.get('data-delayed-url') or img_el.get('src') or "").strip()
        if cand_logo and "ghost" not in cand_logo.lower():
            logo_url = cand_logo

    return {
        "title": title_el.get_text(" ", strip=True) if title_el else "",
        "company": comp_el.get_text(" ", strip=True) if comp_el else "",
        "company_url": comp_el.get('href', '').split("?")[0] if comp_el and comp_el.get('href') else None,
        "company_logo_url": logo_url,
        "location": loc_el.get_text(" ", strip=True) if loc_el else "",
        "description": description,
        "seniority": criteria.get("seniority level", ""),
        "employment_type": criteria.get("employment type", ""),
        "industries": criteria.get("industries", ""),
    }


def _fetch_linkedin_job_detail(job_id: str) -> Tuple[Dict[str, Any], Optional[str]]:
    """Fetch public guest job detail HTML cleanly without cookies or bypass."""
    detail_url = f"https://www.linkedin.com/jobs-guest/jobs/api/jobPosting/{job_id}"
    html, err = _fetch_linkedin_html(detail_url, timeout=10)
    if err or not html:
        return {}, err
    parsed = _parse_linkedin_guest_detail_html(html)
    if not parsed.get("description") and not parsed.get("title"):
        return {}, "empty_or_throttled"
    return parsed, None


def _clean_linkedin_company(company: Optional[str]) -> str:
    """Normalize structured LinkedIn employer name without rejecting real companies containing common words."""
    cleaned = (company or "").strip()
    if not cleaned or cleaned.lower() in KNOWN_JOB_PORTALS or cleaned.lower() in {"confidential", "hiring organization"}:
        return "Cambodia Hiring Organization"
    return cleaned[:150]


def _detect_work_arrangement(title_and_desc: str, default: str = "on-site") -> str:
    """Detect work arrangement using word boundaries to avoid false substring matches."""
    return normalize_work_arrangement(text=title_and_desc, default=default)


def _build_linkedin_job_payload(
    source_id: Optional[int],
    job_id: Optional[str],
    title: str,
    raw_title: str,
    company: str,
    raw_loc: str,
    description: str,
    source_url: str,
    posted_at: date,
    emp_type: str = "",
    seniority: str = "",
    company_url: Optional[str] = None,
    company_logo_url: Optional[str] = None,
) -> Dict[str, Any]:
    """Build normalized JobListing/WebJob payload shared by search cards and single LinkedIn URLs."""
    norm_loc = _normalize_location(raw_loc.lower())
    if norm_loc == "Phnom Penh, Cambodia" and "phnom penh" not in raw_loc.lower() and description:
        loc_hint = _extract_location_hint(description)
        norm_loc = _normalize_location((loc_hint or description).lower())

    work_arrangement = _detect_work_arrangement(f"{title} {description}")
    job_type, exp_level = _map_linkedin_job_type_and_level(
        emp_type=emp_type,
        seniority=seniority,
        title=title,
        desc=description,
    )
    sal_min, sal_max, sal_curr, sal_period, sal_neg = _parse_salary_from_text(description)
    openings = _parse_openings_from_text(description)
    deadline = _parse_deadline_from_text(description)

    classification = classify_job(
        title=title,
        description=description,
        company=company,
        existing_work_arrangement=work_arrangement,
    )
    final_work_arr = normalize_work_arrangement(
        raw_val=classification.get("work_arrangement"),
        default=work_arrangement,
    )
    final_exp_level = canonicalize_experience_level(
        level_raw=classification.get("job_level"),
        seniority_raw=exp_level,
        title=title,
        fallback=exp_level,
    )

    return {
        "source_id": source_id,
        "title": title[:100],
        "raw_title": raw_title[:255],
        "company": company[:150],
        "company_url": company_url,
        "company_logo_url": company_logo_url,
        "location": raw_loc,
        "normalized_location": norm_loc,
        "experience_level": final_exp_level,
        "job_type": job_type,
        "salary_min": sal_min,
        "salary_max": sal_max,
        "salary_currency": sal_curr,
        "salary_period": sal_period,
        "is_negotiable": sal_neg,
        "openings": openings,
        "description": description,
        "source": "LinkedIn",
        "source_url": source_url,
        "source_post_id": str(job_id) if job_id else None,
        "application_url": source_url,
        "work_arrangement": final_work_arr,
        "job_category": classification.get("job_category", "Unknown"),
        "job_subcategory": classification.get("job_subcategory", "Unknown"),
        "job_level": classification.get("job_level", "Unknown"),
        "classification_confidence": classification.get("classification_confidence", 0.7),
        "classification_source": classification.get("classification_source", "rule"),
        "posted_at": posted_at,
        "deadline": deadline,
    }


def _apply_linkedin_detail_enrichment(
    db: Session,
    existing: JobListing,
    detail_data: Dict[str, Any],
) -> None:
    """Enrich an existing stub LinkedIn JobListing & WebJob record when detail HTML becomes available."""
    from app.services.dedup_manager import merge_into_main_job

    desc = detail_data.get("description") or ""
    if not desc:
        return

    job_type, exp_level = _map_linkedin_job_type_and_level(
        emp_type=detail_data.get("employment_type", ""),
        seniority=detail_data.get("seniority", ""),
        title=existing.title,
        desc=desc,
    )
    desc_lower = f"{existing.title} {desc}".lower()
    work_arr = _detect_work_arrangement(desc_lower, default=existing.work_arrangement or "on-site")
    sal_min, sal_max, sal_curr, sal_period, sal_neg = _parse_salary_from_text(desc)
    deadline = _parse_deadline_from_text(desc)
    classification = classify_job(
        title=existing.title,
        description=desc,
        company=existing.company,
        existing_work_arrangement=work_arr,
    )
    final_work_arr = normalize_work_arrangement(
        raw_val=classification.get("work_arrangement"),
        default=work_arr,
    )

    existing.job_type = job_type
    existing.experience_level = canonicalize_experience_level(
        level_raw=classification.get("job_level"),
        seniority_raw=exp_level,
        title=existing.title,
        fallback=exp_level,
    )
    existing.work_arrangement = final_work_arr
    if classification.get("job_category") and classification["job_category"] != "Unknown":
        existing.job_category = classification["job_category"]
        existing.job_subcategory = classification.get("job_subcategory", existing.job_subcategory)
    if classification.get("job_level") and classification["job_level"] != "Unknown":
        existing.job_level = classification["job_level"]
    merge_into_main_job(
        db=db,
        main_job=existing,
        incoming={
            "description": desc,
            "salary_min": sal_min,
            "salary_max": sal_max,
            "salary_currency": sal_curr,
            "salary_period": sal_period,
            "is_negotiable": sal_neg,
            "deadline": deadline,
            "work_arrangement": existing.work_arrangement,
            "job_category": existing.job_category,
            "job_subcategory": existing.job_subcategory,
            "job_level": existing.job_level,
            "classification_confidence": classification.get("classification_confidence", 0.7),
            "classification_source": classification.get("classification_source", "rule"),
        },
    )
    # Link newly discovered skills from full description
    existing_skill_ids = {js.skill_id for js in existing.skills}
    for sk in db.query(Skill).all():
        pattern = r'\b' + re.escape(sk.name.lower()) + r'\b'
        if re.search(pattern, desc_lower) and sk.id not in existing_skill_ids:
            db.add(JobSkill(job_id=existing.id, skill_id=sk.id))
            existing_skill_ids.add(sk.id)

    raw_row = db.query(RawScrapedJob).filter(RawScrapedJob.source_url == existing.source_url).first()
    if raw_row:
        raw_row.last_seen_at = datetime.now(timezone.utc)


def scrape_and_ingest_linkedin(
    db: Session,
    keywords: Optional[str] = None,
    location: str = "Cambodia",
    search_url: Optional[str] = None,
    max_jobs: int = 25,
    fetch_details: bool = True,
    max_detail_fetches: int = 5,
    dry_run: bool = False,
    detail_delay: float = 1.2,
    require_full_description: bool = False,
    process_immediately: bool = True,
) -> Dict[str, Any]:
    """
    Safely aggregate public unauthenticated LinkedIn guest job listings.
    Uses public guest HTML only (zero account credentials, zero authwall bypass).
    Stops cleanly and persists collected records if LinkedIn rate-limits (429/999).
    """
    if dry_run:
        source_obj = db.query(Source).filter(Source.code == "linkedin").first()
    else:
        source_obj = _get_or_create_source(
            db=db,
            name="LinkedIn Cambodia",
            code="linkedin",
            platform_type="web_portal",
            url="https://www.linkedin.com/jobs/search?location=Cambodia",
            logo_url="assets/icons/linkedin.png",
        )
    source_id = source_obj.id if source_obj else None

    if search_url and search_url.strip():
        target_search_url = search_url.strip()
        if not _is_linkedin_host(target_search_url) or "/jobs/" not in urllib.parse.urlparse(target_search_url).path.lower():
            return {
                "status": "rejected",
                "source": "LinkedIn",
                "new_jobs_added": 0,
                "duplicates_skipped": 0,
                "total_jobs": db.query(JobListing).count(),
                "rate_limited": False,
                "message": "Strictly rejected: only public LinkedIn job search URLs are allowed.",
            }
    else:
        params: Dict[str, str] = {"location": location}
        if keywords and keywords.strip():
            params["keywords"] = keywords.strip()
        target_search_url = f"https://www.linkedin.com/jobs/search?{urllib.parse.urlencode(params)}"

    html, fetch_err = _fetch_linkedin_html(target_search_url, timeout=15)
    if fetch_err or not html:
        total_jobs = db.query(JobListing).count()
        status_code = "rate_limited" if fetch_err == "rate_limited" else ("authwall_blocked" if fetch_err == "authwall" else "error")
        return {
            "status": status_code,
            "source": "LinkedIn",
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "total_jobs": total_jobs,
            "rate_limited": fetch_err == "rate_limited",
            "message": f"LinkedIn public search unavailable ({fetch_err}); stopped safely without bypassing.",
        }

    soup = BeautifulSoup(html, 'html.parser')
    cards = soup.find_all('div', class_='base-card')

    # Optionally paginate via guest pagination endpoint if more cards are requested
    parsed_cards: List[Dict[str, Any]] = []
    seen_ids = set()
    skipped_foreign = 0
    for card in cards:
        item = _parse_linkedin_card(card)
        if not item:
            continue
        if not _is_cambodia_linkedin_location(item["location"], location):
            skipped_foreign += 1
            continue
        uniq_key = item["job_id"] or item["source_url"]
        if uniq_key not in seen_ids:
            seen_ids.add(uniq_key)
            parsed_cards.append(item)

    rate_limited = False
    if len(parsed_cards) < max_jobs and not search_url:
        for offset in (len(parsed_cards), len(parsed_cards) + 25):
            if len(parsed_cards) >= max_jobs:
                break
            time.sleep(1.0)
            p_params: Dict[str, Any] = {"location": location, "start": offset}
            if keywords and keywords.strip():
                p_params["keywords"] = keywords.strip()
            guest_page_url = f"https://www.linkedin.com/jobs-guest/jobs/api/seeMoreJobPostings/search?{urllib.parse.urlencode(p_params)}"
            p_html, p_err = _fetch_linkedin_html(guest_page_url, timeout=12)
            if p_err or not p_html:
                if p_err == "rate_limited":
                    rate_limited = True
                break
            p_soup = BeautifulSoup(p_html, 'html.parser')
            p_cards = p_soup.find_all('div', class_='base-card')
            if not p_cards:
                break
            for card in p_cards:
                item = _parse_linkedin_card(card)
                if not item:
                    continue
                if not _is_cambodia_linkedin_location(item["location"], location):
                    skipped_foreign += 1
                    continue
                if (item["job_id"] or item["source_url"]) not in seen_ids:
                    seen_ids.add(item["job_id"] or item["source_url"])
                    parsed_cards.append(item)

    new_jobs_count = 0
    duplicates_skipped = 0
    staged_pending = 0
    detail_fetches = 0
    detail_stopped = False
    last_saved_summary: Optional[Dict[str, Any]] = None

    for item in parsed_cards[:max_jobs]:
        job_id = item["job_id"]
        source_url = item["source_url"]

        # Skip already-known listings cleanly before attempting detail fetches
        existing = None
        if job_id:
            existing = db.query(JobListing).filter(
                JobListing.source == "LinkedIn",
                JobListing.source_post_id == str(job_id)
            ).first()
        if not existing:
            existing = db.query(JobListing).filter(JobListing.source_url == source_url).first()

        if existing:
            duplicates_skipped += 1
            if not dry_run:
                existing.last_seen_at = datetime.now(timezone.utc)
                existing.is_active = True
                if not existing.source_id and source_id:
                    existing.source_id = source_id

                fallback_stub = f"{existing.title} at {existing.company} in {existing.location}."
                if (
                    (existing.description or "").strip() == fallback_stub
                    and fetch_details
                    and job_id
                    and not detail_stopped
                    and detail_fetches < max_detail_fetches
                ):
                    if detail_fetches > 0:
                        time.sleep(1.2)
                    if detail_fetches > 0 and detail_delay > 0:
                        time.sleep(detail_delay)
                    detail_data, d_err = _fetch_linkedin_job_detail(job_id)
                    detail_fetches += 1
                    if d_err in ("rate_limited", "authwall", "empty_or_throttled"):
                        detail_stopped = True
                        if d_err == "rate_limited":
                            rate_limited = True
                    elif detail_data.get("description"):
                        _apply_linkedin_detail_enrichment(db, existing, detail_data)
            continue

        # Attempt throttled detail fetch for richer description/skills if allowed
        detail_data: Dict[str, Any] = {}
        if fetch_details and job_id and not detail_stopped and detail_fetches < max_detail_fetches:
            if detail_fetches > 0:
                time.sleep(1.2)
            if detail_fetches > 0 and detail_delay > 0:
                time.sleep(detail_delay)
            detail_data, d_err = _fetch_linkedin_job_detail(job_id)
            detail_fetches += 1
            if d_err in ("rate_limited", "authwall", "empty_or_throttled"):
                detail_stopped = True
                if d_err == "rate_limited":
                    rate_limited = True

        title = item["title"]
        if require_full_description and not detail_data.get("description"):
            continue

        title = clean_job_title(item["title"]) or item["title"]
        company = _clean_linkedin_company(item["company"])
        raw_loc = item["location"]
        description = detail_data.get("description") or f"{title} at {company} in {raw_loc}."

        payload = _build_linkedin_job_payload(
            source_id=source_id,
            job_id=job_id,
            title=title,
            raw_title=item["raw_title"],
            company=company,
            raw_loc=raw_loc,
            description=description,
            source_url=source_url,
            posted_at=item["posted_at"],
            emp_type=detail_data.get("employment_type", ""),
            seniority=detail_data.get("seniority", ""),
            company_url=item["company_url"],
            company_logo_url=item["company_logo_url"],
        )

        if dry_run:
            new_jobs_count += 1
            last_saved_summary = {
                "title": payload["title"],
                "company": payload["company"],
                "location": payload["normalized_location"],
                "job_type": payload["job_type"],
                "source_url": source_url,
            }
            continue

        if not process_immediately:
            _record_raw_stage_lineage(
                db,
                platform="linkedin",
                source_name="LinkedIn",
                payload=payload,
                raw_text=payload.get("description") or "",
                target_job=None,
                is_new=False,
                dup_of=None,
            )
            staged_pending += 1
            continue

        target_job, is_new, dup_of = save_job_with_dedup(db, payload)
        _record_raw_stage_lineage(
            db,
            platform="linkedin",
            source_name="LinkedIn",
            payload=payload,
            raw_text=payload.get("description") or "",
            target_job=target_job,
            is_new=is_new,
            dup_of=dup_of,
        )
        dedup_hash = target_job.dedup_hash or make_dedup_hash(title, company, payload["normalized_location"])
        _upsert_web_job_record(db, payload, dedup_hash)

        if is_new and dup_of is None:
            new_jobs_count += 1
        else:
            duplicates_skipped += 1

        last_saved_summary = {
            "id": target_job.id,
            "title": target_job.title,
            "company": target_job.company,
            "location": target_job.normalized_location or target_job.location,
            "job_type": target_job.job_type,
            "source_url": target_job.source_url,
        }

    if not dry_run:
        source_obj.last_scraped_at = datetime.now(timezone.utc)
        db.commit()
        enrich_companies_safely(db)

    total_jobs = db.query(JobListing).count()
    status_val = "dry_run" if dry_run else ("partial_rate_limited" if rate_limited else "success")
    return {
        "status": status_val,
        "source": "LinkedIn",
        "cards_found": len(parsed_cards),
        "new_jobs_added": new_jobs_count,
        "duplicates_skipped": duplicates_skipped,
        "details_fetched": detail_fetches,
        "staged_pending": staged_pending,
        "rate_limited": rate_limited,
        "total_jobs": total_jobs,
        "job": last_saved_summary,
        "message": (
            f"LinkedIn public scrape complete: {len(parsed_cards)} cards scanned, "
            f"{new_jobs_count} added, {duplicates_skipped} duplicates/existing, "
            f"{detail_fetches} detail descriptions enriched"
            + (" (detail fetch paused early due to LinkedIn rate limit)." if rate_limited else ".")
        ),
    }


def _ingest_single_linkedin_url(
    db: Session,
    clean_url: str,
    process_immediately: bool = True,
) -> Dict[str, Any]:
    """Safely ingest a single public LinkedIn job view URL via guest endpoint."""
    clean_no_qs = clean_url.split("?")[0]
    job_id = _extract_linkedin_job_id(clean_no_qs)
    if not job_id:
        total_jobs = db.query(JobListing).count()
        return {
            "status": "error",
            "source": "LinkedIn",
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "total_jobs": total_jobs,
            "message": "Invalid LinkedIn job URL (missing numeric job ID).",
        }

    detail_data, err = _fetch_linkedin_job_detail(job_id)
    if err or not detail_data.get("title"):
        total_jobs = db.query(JobListing).count()
        status_code = "rate_limited" if err == "rate_limited" else ("authwall_blocked" if err == "authwall" else "error")
        return {
            "status": status_code,
            "source": "LinkedIn",
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "total_jobs": total_jobs,
            "message": f"LinkedIn single-job fetch stopped safely ({err or 'no_data'}).",
        }

    source_obj = _get_or_create_source(
        db=db,
        name="LinkedIn Cambodia",
        code="linkedin",
        platform_type="web_portal",
        url="https://www.linkedin.com/jobs/search?location=Cambodia",
        logo_url="assets/icons/linkedin.png",
    )

    title = detail_data["title"][:100]
    company = _clean_linkedin_company(detail_data.get("company"))
    raw_loc = detail_data.get("location") or "Phnom Penh, Cambodia"
    description = detail_data.get("description") or f"{title} at {company} in {raw_loc}."

    payload = _build_linkedin_job_payload(
        source_id=source_obj.id,
        job_id=job_id,
        title=title,
        raw_title=detail_data["title"],
        company=company,
        raw_loc=raw_loc,
        description=description,
        source_url=clean_no_qs,
        posted_at=date.today(),
        emp_type=detail_data.get("employment_type", ""),
        seniority=detail_data.get("seniority", ""),
        company_url=detail_data.get("company_url"),
        company_logo_url=detail_data.get("company_logo_url"),
    )

    if not process_immediately:
        _record_raw_stage_lineage(
            db,
            platform="linkedin",
            source_name="LinkedIn",
            payload=payload,
            raw_text=payload.get("description") or "",
            target_job=None,
            is_new=False,
            dup_of=None,
        )
        source_obj.last_scraped_at = datetime.now(timezone.utc)
        db.commit()
        return {
            "status": "staged_pending",
            "action": "staged",
            "source": "LinkedIn",
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "staged_pending": 1,
            "total_jobs": db.query(JobListing).count(),
            "message": "Stage 1 complete: raw row landed in raw_scraped_jobs (pending). Run EP-30 to normalize & classify into job_listings.",
        }

    target_job, is_new, dup_of = save_job_with_dedup(db, payload)
    _record_raw_stage_lineage(
        db,
        platform="linkedin",
        source_name="LinkedIn",
        payload=payload,
        raw_text=payload.get("description") or "",
        target_job=target_job,
        is_new=is_new,
        dup_of=dup_of,
    )
    dedup_hash = target_job.dedup_hash or make_dedup_hash(title, company, payload["normalized_location"])
    _upsert_web_job_record(db, payload, dedup_hash)
    source_obj.last_scraped_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(target_job)

    matched_skill_names = [js.skill.name for js in target_job.skills if js.skill]
    total_jobs = db.query(JobListing).count()
    return {
        "status": "success",
        "action": "inserted" if is_new else "updated",
        "source": "LinkedIn",
        "new_jobs_added": 1 if (is_new and dup_of is None) else 0,
        "duplicates_skipped": 0 if (is_new and dup_of is None) else 1,
        "total_jobs": total_jobs,
        "job": {
            "id": target_job.id,
            "title": target_job.title,
            "company": target_job.company,
            "location": target_job.normalized_location or target_job.location,
            "job_type": target_job.job_type,
            "experience_level": target_job.experience_level,
            "salary": f"${int(target_job.salary_min)}-${int(target_job.salary_max)}" if target_job.salary_min and target_job.salary_max else ("Negotiable" if target_job.is_negotiable else "Not disclosed"),
            "skills_tagged": matched_skill_names,
            "source_url": target_job.source_url,
        },
        "message": f"Ingested LinkedIn job '{target_job.title}' at '{target_job.company}'.",
    }


def ingest_authorized_linkedin_jobs(
    db: Session,
    keywords: Optional[str] = None,
    location: str = "Cambodia",
    max_jobs: int = 25,
    process_immediately: bool = True,
) -> Dict[str, Any]:
    """
    Collect Cambodia-focused LinkedIn job listings via an approved LinkedIn
    Partner API or explicitly authorized job feed and persist them through
    the existing Bronze (raw_scraped_jobs) -> Gold (job_listings) ETL pipeline.
    """
    from app.services.linkedin_client import fetch_authorized_linkedin_jobs

    fetch_res = fetch_authorized_linkedin_jobs(
        keywords=keywords,
        location=location,
        limit=max_jobs,
    )
    if not fetch_res.ok:
        return {
            "status": fetch_res.status,
            "source": "LinkedIn",
            "source_mode": fetch_res.source_mode,
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "staged_pending": 0,
            "filtered_non_cambodia": fetch_res.filtered_non_cambodia,
            "rate_limited": fetch_res.status == "rate_limited",
            "total_jobs": db.query(JobListing).count(),
            "message": fetch_res.error or "Authorized LinkedIn fetch stopped safely.",
        }

    source_obj = _get_or_create_source(
        db=db,
        name="LinkedIn Cambodia",
        code="linkedin",
        platform_type="web_portal",
        url="https://www.linkedin.com/jobs/search?location=Cambodia",
        logo_url="assets/icons/linkedin.png",
    )

    new_jobs_count = 0
    duplicates_skipped = 0
    staged_pending = 0

    for item in fetch_res.jobs[:max_jobs]:
        title = clean_job_title(item["title"]) or item["title"]
        company = _clean_linkedin_company(item["company"])
        payload = _build_linkedin_job_payload(
            source_id=source_obj.id,
            job_id=item.get("job_id"),
            title=title,
            raw_title=item["raw_title"],
            company=company,
            raw_loc=item["location"],
            description=item["description"],
            source_url=item["source_url"],
            posted_at=item["posted_at"],
            emp_type=item.get("employment_type", ""),
            seniority=item.get("seniority", ""),
            company_url=item.get("company_url"),
            company_logo_url=item.get("company_logo_url"),
        )
        # Preserve structured salary fields from the authorized feed if text parser found none
        if payload.get("salary_min") is None and item.get("salary_min") is not None:
            payload["salary_min"] = item["salary_min"]
        if payload.get("salary_max") is None and item.get("salary_max") is not None:
            payload["salary_max"] = item["salary_max"]
        if item.get("salary_currency"):
            payload["salary_currency"] = item["salary_currency"]
        if item.get("salary_period"):
            payload["salary_period"] = item["salary_period"]

        if not process_immediately:
            _record_raw_stage_lineage(
                db,
                platform="linkedin",
                source_name="LinkedIn",
                payload=payload,
                raw_text=payload.get("description") or "",
                target_job=None,
                is_new=False,
                dup_of=None,
            )
            staged_pending += 1
            continue

        target_job, is_new, dup_of = save_job_with_dedup(db, payload)
        _record_raw_stage_lineage(
            db,
            platform="linkedin",
            source_name="LinkedIn",
            payload=payload,
            raw_text=payload.get("description") or "",
            target_job=target_job,
            is_new=is_new,
            dup_of=dup_of,
        )
        if is_new and dup_of is None:
            new_jobs_count += 1
        else:
            duplicates_skipped += 1

    source_obj.last_scraped_at = datetime.now(timezone.utc)
    db.commit()
    enrich_companies_safely(db)

    return {
        "status": "staged_pending" if (not process_immediately and staged_pending > 0) else "success",
        "source": "LinkedIn",
        "source_mode": fetch_res.source_mode,
        "new_jobs_added": new_jobs_count,
        "duplicates_skipped": duplicates_skipped,
        "staged_pending": staged_pending,
        "filtered_non_cambodia": fetch_res.filtered_non_cambodia,
        "rate_limited": False,
        "total_jobs": db.query(JobListing).count(),
        "message": (
            f"Authorized LinkedIn ingestion complete ({fetch_res.source_mode}): "
            f"{new_jobs_count} added, {duplicates_skipped} duplicates, "
            f"{staged_pending} staged pending, {fetch_res.filtered_non_cambodia} non-Cambodia filtered."
        ),
    }


def scrape_and_ingest_web_url(
    db: Session,
    web_url: str,
    run_enrichment: bool = True,
    process_immediately: bool = True,
) -> Dict[str, Any]:
    """
    Directly scrapes a public web job posting URL and ingests it into PostgreSQL.
    Strictly validates URL safety, blocks private SSRF targets and non-job LinkedIn URLs.
    """
    clean_url, url_err = _validate_public_http_url(web_url)
    if url_err or not clean_url:
        return {
            "status": "rejected",
            "source": "Web",
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "total_jobs": db.query(JobListing).count(),
            "message": url_err or "Invalid URL.",
        }

    path_lower = urllib.parse.urlparse(clean_url).path.lower()
    if _is_linkedin_host(clean_url):
        if "/jobs/view" in path_lower:
            return _ingest_single_linkedin_url(db, clean_url, process_immediately=process_immediately)
        if "/jobs/search" in path_lower:
            return scrape_and_ingest_linkedin(db=db, search_url=clean_url, process_immediately=process_immediately)
        return {
            "status": "rejected",
            "source": "LinkedIn",
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "total_jobs": db.query(JobListing).count(),
            "message": "Strictly rejected: only public LinkedIn job search or job view URLs are permitted (profiles/feeds/authwalls are blocked).",
        }

    from app.services.decodo_client import (
        fetch_html_via_decodo,
        is_decodo_enabled,
        is_domain_authorized_for_decodo,
    )

    decodo_authorized, _ = is_domain_authorized_for_decodo(clean_url)
    if is_decodo_enabled() and decodo_authorized:
        decodo_res = fetch_html_via_decodo(clean_url)
        if not decodo_res.ok or not decodo_res.html:
            return {
                "status": "rate_limited" if decodo_res.error == "rate_limited" else "error",
                "source": _detect_source_name(clean_url),
                "new_jobs_added": 0,
                "duplicates_skipped": 0,
                "total_jobs": db.query(JobListing).count(),
                "message": f"Decodo fetch stopped safely ({decodo_res.error or 'empty_response'}).",
            }
        html = decodo_res.html
    else:
        headers = {
            'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
            'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
            'Accept-Language': 'en-US,en;q=0.5'
        }

        req = urllib.request.Request(clean_url, headers=headers)
        with urllib.request.urlopen(req, timeout=15) as response:
            html = response.read().decode('utf-8', errors='replace')

    soup = BeautifulSoup(html, 'html.parser')

    # Defaults
    source_name = _detect_source_name(clean_url)
    title = ""
    raw_title = ""
    company = "Hiring Organization"
    company_url = None
    company_logo_url = None
    location = "Phnom Penh"
    description = ""
    salary_min = None
    salary_max = None
    is_negotiable = False
    salary_currency = "USD"
    salary_period = "monthly"
    job_type = "full_time"
    experience_level = "entry"
    posted_date = datetime.now(timezone.utc).date()
    deadline = None
    openings = 1
    work_arrangement = "on-site"
    has_structured_job = False

    # 1. Attempt structured Schema.org JobPosting extraction
    json_ld_tags = soup.find_all('script', type='application/ld+json')
    for tag in json_ld_tags:
        try:
            data = json.loads(tag.string or "{}")
            if isinstance(data, list):
                postings = [p for p in data if isinstance(p, dict) and p.get("@type") == "JobPosting"]
                data = postings[0] if postings else {}
            if isinstance(data, dict) and data.get("@type") == "JobPosting":
                has_structured_job = True
                title = data.get("title", "")
                raw_title = title
                desc_html = data.get("description", "")
                if desc_html:
                    description = BeautifulSoup(desc_html, 'html.parser').get_text(separator="\n").strip()
                
                hiring_org = data.get("hiringOrganization")
                if isinstance(hiring_org, dict):
                    company = hiring_org.get("name", company)
                    company_logo_url = hiring_org.get("logo")
                    company_url = hiring_org.get("sameAs") or hiring_org.get("url")
                elif isinstance(hiring_org, str):
                    company = hiring_org

                if str(data.get("jobLocationType") or "").upper() == "TELECOMMUTE":
                    work_arrangement = "remote"

                job_loc = data.get("jobLocation")
                if isinstance(job_loc, dict):
                    addr = job_loc.get("address", {})
                    if isinstance(addr, dict):
                        location = addr.get("addressLocality") or addr.get("addressRegion") or location
                    elif isinstance(addr, str):
                        location = addr

                emp_type = data.get("employmentType")
                if emp_type:
                    emp_type_str = str(emp_type).lower()
                    if "intern" in emp_type_str:
                        job_type = "internship"
                    elif "part" in emp_type_str:
                        job_type = "part_time"
                    elif "contract" in emp_type_str:
                        job_type = "contract"

                base_sal = data.get("baseSalary")
                if isinstance(base_sal, dict):
                    val = base_sal.get("value")
                    if isinstance(val, dict):
                        salary_min = float(val.get("minValue") or 0) or None
                        salary_max = float(val.get("maxValue") or 0) or None
                        unit = str(val.get("unitText") or "").upper()
                        if unit == "HOUR":
                            salary_period = "hourly"
                        elif unit == "DAY":
                            salary_period = "daily"
                        elif unit == "YEAR":
                            salary_period = "yearly"
                        elif unit == "MONTH":
                            salary_period = "monthly"
                    elif val:
                        try:
                            salary_min = float(val)
                        except (ValueError, TypeError):
                            pass
                    salary_currency = str(base_sal.get("currency") or "USD")

                date_posted_str = data.get("datePosted")
                if date_posted_str:
                    try:
                        posted_date = datetime.fromisoformat(date_posted_str.replace("Z", "+00:00")).date()
                    except Exception:
                        pass

                valid_through_str = data.get("validThrough")
                if valid_through_str:
                    try:
                        deadline = datetime.fromisoformat(valid_through_str.replace("Z", "+00:00")).date()
                    except Exception:
                        pass
                break
        except Exception:
            continue

    # 2. Fallback to OpenGraph and semantic HTML tags
    if not title:
        og_title = soup.find('meta', property='og:title') or soup.find('meta', attrs={'name': 'twitter:title'})
        if og_title and og_title.get('content'):
            title = og_title['content'].strip()
        elif soup.find('h1'):
            title = soup.find('h1').get_text().strip()
        elif soup.title:
            title = soup.title.get_text().strip()
        raw_title = title
        # Strip common site titles like " - BongThom" or " | JobNet"
        title = re.sub(r'\s*[-|–]\s*(BongThom|JobNet|CamboJob|Khmer24|LinkedIn|Careers|Jobs).*$', '', title, flags=re.IGNORECASE).strip()

    if company == "Hiring Organization" or company.lower() in KNOWN_JOB_PORTALS or _is_disallowed_company(company):
        company = "Hiring Organization"
        # 1. Search for specific company elements in the page DOM first
        comp_elem = soup.find(class_=re.compile(r'\b(company-name|employer-name|hiring-company|company-title|company|employer)\b', re.I))
        if comp_elem and len(comp_elem.get_text().strip()) > 1:
            candidate_comp = comp_elem.get_text().strip()[:100]
            if candidate_comp.lower() not in KNOWN_JOB_PORTALS and not _is_disallowed_company(candidate_comp):
                company = candidate_comp

        # 2. Only fallback to og:site_name if it is NOT a known job aggregator/portal
        if company == "Hiring Organization":
            og_site = soup.find('meta', property='og:site_name')
            if og_site and og_site.get('content'):
                site_name = og_site['content'].strip()
                if site_name.lower() not in KNOWN_JOB_PORTALS and not _is_disallowed_company(site_name):
                    company = site_name[:100]

    if company == "Hiring Organization" or _is_disallowed_company(company):
        company = "Cambodia Hiring Organization"

    if not company_logo_url:
        og_img = soup.find('meta', property='og:image')
        if og_img and og_img.get('content'):
            company_logo_url = og_img['content'].strip()

    page_text = soup.get_text(separator="\n")
    if not description:
        desc_elem = soup.find('article') or soup.find(class_=re.compile(r'description|job-detail|vacancy-detail', re.I))
        if desc_elem:
            description = desc_elem.get_text(separator="\n").strip()
        else:
            description = page_text[:2000].strip()

    # Strictly reject empty, error, login, or non-job pages unless structured JobPosting JSON-LD was found
    title_low = (title or "").strip().lower()
    desc_low = (description or "").strip().lower()
    if not has_structured_job:
        error_markers = ("404", "page not found", "access denied", "just a moment", "sign in", "log in", "enable javascript")
        has_job_cues = bool(re.search(r'\b(?:job|hiring|vacancy|vacancies|career|intern|internship|salary|apply|position|role|recruit)\b|ជ្រើសរើស|ការងារ', f"{title_low} {desc_low}"))
        if not title_low or any(m in title_low for m in error_markers) or (len(desc_low) < 80 and not has_job_cues) or not has_job_cues:
            return {
                "status": "rejected",
                "source": source_name,
                "new_jobs_added": 0,
                "duplicates_skipped": 0,
                "total_jobs": db.query(JobListing).count(),
                "message": "Strictly rejected: target URL does not appear to contain a valid public job vacancy.",
            }

    page_text_lower = page_text.lower()

    # Normalize location & job attributes using shared canonical helpers
    loc_hint = _extract_location_hint(page_text)
    normalized_location = _normalize_location((location if location != "Phnom Penh" else (loc_hint or page_text_lower)).lower())
    if location == "Phnom Penh":
        location = normalized_location.replace(", Cambodia", "").strip() or "Phnom Penh"

    # Parse salary from text ONLY when Schema.org JSON-LD did not already supply salary bounds
    if salary_min is None and salary_max is None:
        sal_min, sal_max, sal_curr, sal_period, sal_neg = _parse_salary_from_text(page_text)
        salary_min = sal_min
        salary_max = sal_max
        salary_currency = sal_curr
        salary_period = sal_period
        is_negotiable = sal_neg

    # Normalize job_type & work_arrangement
    clean_title = title[:100] if title else "Job Vacancy"
    # Split BongThom "<Role> with <Company>" pattern into separate title & company
    if source_name == "BongThom" and title:
        bt_parts = re.split(r"\s+with\s+", title.strip(), flags=re.IGNORECASE)
        if len(bt_parts) >= 2:
            role_part = " with ".join(bt_parts[:-1]).strip()
            comp_part = bt_parts[-1].strip()
            if len(role_part) >= 3 and len(comp_part) >= 2:
                title = role_part
                if not company or company == "Cambodia Hiring Organization":
                    company = comp_part

    # Normalize job_type, title, location & work_arrangement
    clean_title = (clean_job_title(title) or title)[:100] if title else "Job Vacancy"
    location = clean_location(location)
    normalized_location = clean_location(normalized_location)
    clean_company = company[:150] if company else "Cambodia Hiring Organization"
    if not company_url:
        company_url = _extract_company_url(page_text, clean_url)
    if job_type == "full_time":
        job_type = normalize_job_type(title=clean_title, text=description or page_text)
    work_arrangement = normalize_work_arrangement(title=clean_title, text=description or page_text, default=work_arrangement)

    # Resolve Source master record if matching portal exists
    web_source_obj = (
        db.query(Source).filter(Source.code == source_name.lower()).first()
        or db.query(Source).filter(Source.name.ilike(f"%{source_name}%")).first()
    )
    web_source_id = web_source_obj.id if web_source_obj else None

    # Openings & Deadline
    openings = _parse_openings_from_text(page_text)
    if not deadline:
        deadline = _parse_deadline_from_text(page_text)

    # Deduplication hash (standardized cross-source SHA-256)
    dedup_hash = make_dedup_hash(clean_title, clean_company, normalized_location or location)

    # Source post id from URL
    url_slug = clean_url.rstrip("/").split("/")[-1].split("?")[0]
    source_post_id = url_slug[:100] if url_slug else None

    # Automatic Classification for Ingested Web Post
    classification = classify_job(
        title=clean_title,
        description=description,
        company=clean_company,
        existing_work_arrangement=work_arrangement
    )
    final_work_arr = normalize_work_arrangement(
        raw_val=classification.get("work_arrangement"),
        default=work_arrangement,
    )
    final_exp_level = canonicalize_experience_level(
        level_raw=classification.get("job_level"),
        title=clean_title,
        fallback="internship" if job_type == "internship" else experience_level,
    )

    # Save to JobListing using dedup_manager
    web_payload = {
        "source_id": web_source_id,
        "title": clean_title,
        "raw_title": raw_title[:255] if raw_title else clean_title,
        "company": clean_company,
        "company_url": company_url,
        "company_logo_url": company_logo_url,
        "location": location,
        "normalized_location": normalized_location,
        "experience_level": final_exp_level,
        "job_type": job_type,
        "salary_min": salary_min,
        "salary_max": salary_max,
        "salary_currency": salary_currency,
        "salary_period": salary_period,
        "is_negotiable": is_negotiable,
        "openings": openings,
        "description": description,
        "source": source_name,
        "source_url": clean_url,
        "source_post_id": source_post_id,
        "application_url": clean_url,
        "work_arrangement": final_work_arr,
        "job_category": classification.get("job_category", "Unknown"),
        "job_subcategory": classification.get("job_subcategory", "Unknown"),
        "job_level": classification.get("job_level", "Unknown"),
        "classification_confidence": classification.get("classification_confidence", 0.7),
        "classification_source": classification.get("classification_source", "rule"),
        "posted_at": posted_date,
        "deadline": deadline,
    }
    if not process_immediately:
        _record_raw_stage_lineage(
            db,
            platform=normalize_source_platform(source_name),
            source_name=source_name,
            payload=web_payload,
            raw_text=web_payload.get("description") or "",
            target_job=None,
            is_new=False,
            dup_of=None,
        )
        db.commit()
        return {
            "status": "staged_pending",
            "action": "staged",
            "source": source_name,
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "staged_pending": 1,
            "total_jobs": db.query(JobListing).count(),
            "message": "Stage 1 complete: raw row landed in raw_scraped_jobs (pending). Run EP-30 to normalize & classify into job_listings.",
        }

    target_job, is_new, dup_of = save_job_with_dedup(db, web_payload)
    _record_raw_stage_lineage(
        db,
        platform=normalize_source_platform(source_name),
        source_name=source_name,
        payload=web_payload,
        raw_text=web_payload.get("description") or "",
        target_job=target_job,
        is_new=is_new,
        dup_of=dup_of,
    )
    _upsert_web_job_record(db, web_payload, dedup_hash)

    db.commit()
    if run_enrichment:
        enrich_companies_safely(db)
    db.refresh(target_job)

    matched_skill_names = [js.skill.name for js in target_job.skills if js.skill]
    total_jobs = db.query(JobListing).count()
    curr_sym = "៛" if target_job.salary_currency == "KHR" else "$"
    salary_disp = (
        f"{curr_sym}{int(target_job.salary_min)}-{curr_sym}{int(target_job.salary_max)}"
        if target_job.salary_min and target_job.salary_max
        else ("Negotiable" if target_job.is_negotiable else "Not disclosed")
    )

    return {
        "status": "success",
        "action": "inserted" if is_new else "updated",
        "source": source_name,
        "new_jobs_added": 1 if is_new else 0,
        "duplicates_skipped": 0 if is_new else 1,
        "total_jobs": total_jobs,
        "job": {
            "id": target_job.id,
            "title": target_job.title,
            "company": target_job.company,
            "location": target_job.normalized_location or target_job.location,
            "job_type": target_job.job_type,
            "experience_level": target_job.experience_level,
            "salary": salary_disp,
            "skills_tagged": matched_skill_names,
            "source_url": target_job.source_url
        }
    }


def scrape_and_ingest_bongthom(db: Session, max_jobs: int = 18, process_immediately: bool = True) -> Dict[str, Any]:
    """
    Bulk-scrape live BongThom job detail pages discovered from @BongThomCom,
    ingesting full descriptions, companies, logos, deadlines, and skills.
    """
    headers = {
        "User-Agent": (
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
        ),
    }
    bt_source = _get_or_create_source(
        db=db,
        name="BongThom",
        code="bongthom",
        platform_type="web_portal",
        url="https://www.bongthom.com",
    )

    req = urllib.request.Request("https://t.me/s/BongThomCom", headers=headers)
    with urllib.request.urlopen(req, timeout=15) as resp:
        html = resp.read().decode("utf-8", errors="ignore")

    soup = BeautifulSoup(html, "html.parser")
    raw_urls: List[str] = []
    for a in soup.find_all("a", href=True):
        href = a["href"].split("?")[0].strip()
        if "bongthom.com/job_detail/" in href:
            raw_urls.append(href)
    detail_urls = list(dict.fromkeys(raw_urls))[:max_jobs]

    new_added = 0
    staged_pending = 0
    duplicates_skipped = 0
    errors = 0

    for idx, job_url in enumerate(detail_urls):
        existing = db.query(JobListing).filter(JobListing.source_url == job_url).first()
        if existing:
            duplicates_skipped += 1
            continue
        try:
            if idx > 0:
                time.sleep(0.5)
            res = scrape_and_ingest_web_url(db, job_url, run_enrichment=False, process_immediately=process_immediately)
            new_added += int(res.get("new_jobs_added", 0))
            staged_pending += int(res.get("staged_pending", 0))
            duplicates_skipped += int(res.get("duplicates_skipped", 0))
        except Exception as exc:
            db.rollback()
            errors += 1
            logger.warning("BongThom scrape error for %s: %s", job_url, exc)

    if bt_source:
        bt_source.last_scraped_at = datetime.now(timezone.utc)
        db.commit()

    enrich_companies_safely(db)
    total_jobs = db.query(JobListing).count()
    return {
        "status": "success",
        "source": "BongThom",
        "urls_found": len(detail_urls),
        "new_jobs_added": new_added,
        "staged_pending": staged_pending,
        "duplicates_skipped": duplicates_skipped,
        "errors": errors,
        "total_jobs": total_jobs,
    }


_JOB_DETAIL_PATH_RE = re.compile(
    r"/(?:job|jobs|job_detail|vacancy|vacancies|career|careers|position|positions)/[^/?#]+",
    re.IGNORECASE,
)
_NON_JOB_LINK_RE = re.compile(
    r"/(?:login|register|signup|auth|about|contact|privacy|terms|pricing|faq|alerts|category|categories|job-functions|company|companies|employer|employers)\b",
    re.IGNORECASE,
)


def scrape_and_ingest_web_portal(
    db: Session,
    portal_url: str,
    max_jobs: int = 15,
    process_immediately: bool = True,
) -> Dict[str, Any]:
    """
    Universal public web portal crawler:
    - Delegates bongthom.com URLs to scrape_and_ingest_bongthom.
    - Delegates LinkedIn search/job URLs to scrape_and_ingest_linkedin.
    - For any other public website, fetches HTML politely (never bypassing anti-bot/CAPTCHA),
      discovers same-host job detail links or JSON-LD JobPosting on the page, and ingests them.
    """
    clean_url, url_err = _validate_public_http_url(portal_url)
    if url_err or not clean_url:
        return {
            "status": "rejected",
            "source": "Web",
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "total_jobs": db.query(JobListing).count(),
            "message": url_err or "Invalid URL.",
        }

    parsed_base = urllib.parse.urlparse(clean_url)
    base_host = parsed_base.netloc.lower()
    if "bongthom.com" in base_host:
        return scrape_and_ingest_bongthom(db, max_jobs=max_jobs, process_immediately=process_immediately)
    if _is_linkedin_host(clean_url):
        return scrape_and_ingest_linkedin(
            db,
            search_url=clean_url if "/jobs/search" in parsed_base.path.lower() else None,
            location="Cambodia",
            max_jobs=max_jobs,
            fetch_details=True,
            max_detail_fetches=min(8, max_jobs),
            detail_delay=2.5,
            require_full_description=True,
            process_immediately=process_immediately,
        )

    headers = {
        "User-Agent": (
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
        ),
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "en-US,en;q=0.9",
    }

    try:
        req = urllib.request.Request(clean_url, headers=headers)
        with urllib.request.urlopen(req, timeout=12) as resp:
            html = resp.read().decode("utf-8", errors="ignore")
    except Exception as exc:
        return {
            "status": "unavailable",
            "source": base_host.replace("www.", ""),
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "total_jobs": db.query(JobListing).count(),
            "message": f"Portal unavailable or blocked ({exc}).",
        }

    low = html.lower()
    if any(k in low for k in ("cf-turnstile", "just a moment", "verify you are human", "attention required")):
        return {
            "status": "blocked",
            "source": base_host.replace("www.", ""),
            "new_jobs_added": 0,
            "duplicates_skipped": 0,
            "total_jobs": db.query(JobListing).count(),
            "message": "Portal uses anti-bot/CAPTCHA protection; skipped cleanly.",
        }

    soup = BeautifulSoup(html, "html.parser")
    discovered: List[str] = []
    for a in soup.find_all("a", href=True):
        full_href = urllib.parse.urljoin(clean_url, a["href"].strip()).split("#")[0]
        p = urllib.parse.urlparse(full_href)
        if p.scheme not in ("http", "https"):
            continue
        if p.netloc.lower() != base_host:
            continue
        if _NON_JOB_LINK_RE.search(p.path):
            continue
        if _JOB_DETAIL_PATH_RE.search(p.path) and full_href.rstrip("/") != clean_url.rstrip("/"):
            discovered.append(full_href)

    detail_urls = list(dict.fromkeys(discovered))[:max_jobs]
    if not detail_urls:
        # Single-page career listing or JSON-LD JobPosting page
        res = scrape_and_ingest_web_url(db, clean_url, run_enrichment=True, process_immediately=process_immediately)
        return res

    new_added = 0
    staged_pending = 0
    duplicates_skipped = 0
    errors = 0
    for idx, job_url in enumerate(detail_urls):
        existing = db.query(JobListing).filter(JobListing.source_url == job_url).first()
        if existing:
            duplicates_skipped += 1
            continue
        try:
            if idx > 0:
                time.sleep(0.5)
            res = scrape_and_ingest_web_url(db, job_url, run_enrichment=False, process_immediately=process_immediately)
            new_added += int(res.get("new_jobs_added", 0))
            staged_pending += int(res.get("staged_pending", 0))
            duplicates_skipped += int(res.get("duplicates_skipped", 0))
        except Exception as exc:
            db.rollback()
            errors += 1
            logger.warning("Web portal detail error (%s): %s", job_url, exc)

    enrich_companies_safely(db)
    total_jobs = db.query(JobListing).count()
    return {
        "status": "success",
        "source": base_host.replace("www.", ""),
        "urls_found": len(detail_urls),
        "new_jobs_added": new_added,
        "staged_pending": staged_pending,
        "duplicates_skipped": duplicates_skipped,
        "errors": errors,
        "total_jobs": total_jobs,
    }


def scrape_all_active_sources(db: Session, process_immediately: bool = True) -> Dict[str, Any]:
    """
    Dynamically iterate all active records in `sources` (Telegram, Web portals,
    and LinkedIn) so adding or toggling any source in DB runs automatically.
    """
    active_sources = (
        db.query(Source)
        .filter(Source.is_active == True)
        .order_by(Source.id.asc())
        .all()
    )

    total_new = 0
    total_dups = 0
    per_source: List[Dict[str, Any]] = []

    for src in active_sources:
        code = (src.code or "").strip().lower()
        ptype = (src.platform_type or "").strip().lower()

        try:
            if code == "linkedin":
                res = scrape_and_ingest_linkedin(
                    db,
                    location="Cambodia",
                    max_jobs=15,
                    fetch_details=True,
                    max_detail_fetches=8,
                    detail_delay=2.5,
                    require_full_description=True,
                    process_immediately=process_immediately,
                )
            elif ptype == "web_portal":
                res = scrape_and_ingest_web_portal(db, src.url, max_jobs=15, process_immediately=process_immediately)
            elif ptype == "telegram":
                # Avoid double-scraping BongThom URLs when bongthom web portal is active
                if code == "bongthom_telegram":
                    continue
                res = scrape_and_ingest_telegram(db, src.url, pages=2, process_immediately=process_immediately)
            else:
                continue

            added = int(res.get("new_jobs_added", 0))
            dups = int(res.get("duplicates_skipped", 0))
            total_new += added
            total_dups += dups
            per_source.append({
                "code": src.code,
                "name": src.name,
                "platform_type": src.platform_type,
                "status": res.get("status", "success"),
                "new_jobs_added": added,
                "duplicates_skipped": dups,
            })
        except Exception as exc:
            db.rollback()
            logger.warning("Source '%s' scrape skipped cleanly: %s", src.code, exc)
            per_source.append({
                "code": src.code,
                "name": src.name,
                "platform_type": src.platform_type,
                "status": "error",
                "new_jobs_added": 0,
                "duplicates_skipped": 0,
                "error": str(exc),
            })

    enrich_companies_safely(db)
    total_jobs = db.query(JobListing).count()
    return {
        "status": "success",
        "source": "All Active Sources",
        "sources_processed": len(per_source),
        "new_jobs_added": total_new,
        "duplicates_skipped": total_dups,
        "total_jobs": total_jobs,
        "results": per_source,
        "message": (
            f"Multi-source scrape finished across {len(per_source)} active sources: "
            f"{total_new} new jobs added, {total_dups} duplicates skipped."
        ),
    }

