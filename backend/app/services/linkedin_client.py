"""
backend/app/services/linkedin_client.py
=======================================
Modular client for authorized LinkedIn job data collection.

Important platform & policy notes:
  - LinkedIn does NOT offer a public Jobs Search/Read API. Official LinkedIn
    Talent Solutions / Job Posting APIs require approved partner access.
  - LinkedIn User Agreement Section 8.2 prohibits automated scraping and
    bypassing rate limits, CAPTCHAs, authwalls, or IP blocks.
  - This client ONLY connects to an approved LinkedIn Partner API endpoint
    (LINKEDIN_API_BASE_URL + LINKEDIN_ACCESS_TOKEN) or an explicitly
    authorized JSON job feed (LINKEDIN_AUTHORIZED_FEED_URL).
  - Never automates account login, never collects private profile data,
    never routes through proxy rotation, and stops immediately on HTTP
    401, 403, 429, or 999 without IP-switching retries.
"""

from dataclasses import dataclass, field
from datetime import date, datetime, timezone
import logging
from typing import Any, Dict, List, Optional
import urllib.parse

import requests

from app.core.config import settings
from app.services.decodo_client import _validate_public_target_url

logger = logging.getLogger(__name__)

# Comprehensive Cambodia province/city markers for Cambodia-focused filtering
CAMBODIA_LOCATION_MARKERS = (
    "cambodia",
    "phnom penh",
    "siem reap",
    "sihanoukville",
    "preah sihanouk",
    "battambang",
    "kampong cham",
    "kampong speu",
    "kampong thom",
    "kampong chhnang",
    "kampot",
    "kandal",
    "kep",
    "koh kong",
    "kratie",
    "mondulkiri",
    "oddar meanchey",
    "pailin",
    "preah vihear",
    "prey veng",
    "pursat",
    "ratanakiri",
    "stung treng",
    "svay rieng",
    "takeo",
    "tboung khmum",
    "banteay meanchey",
    "poipet",
    "bavet",
    "ភ្នំពេញ",
    "សៀមរាប",
    "កម្ពុជា",
)


@dataclass
class LinkedInFetchResult:
    ok: bool
    status: str  # "success", "not_configured", "auth_failed", "rate_limited", "blocked", "timeout", "error"
    jobs: List[Dict[str, Any]] = field(default_factory=list)
    filtered_non_cambodia: int = 0
    status_code: Optional[int] = None
    error: Optional[str] = None
    source_mode: str = "unconfigured"


def _redact_token(message: str) -> str:
    redacted = str(message or "")
    token = (settings.LINKEDIN_ACCESS_TOKEN or "").strip()
    if token and len(token) >= 4:
        redacted = redacted.replace(token, "[REDACTED]")
    return redacted


def is_authorized_linkedin_configured() -> bool:
    """Return True only when authorized LinkedIn Partner API or feed settings are enabled & valid."""
    if not settings.LINKEDIN_PARTNER_API_ENABLED:
        return False
    has_partner_api = bool((settings.LINKEDIN_API_BASE_URL or "").strip()) and bool(
        (settings.LINKEDIN_ACCESS_TOKEN or "").strip()
    )
    has_authorized_feed = bool((settings.LINKEDIN_AUTHORIZED_FEED_URL or "").strip())
    return has_partner_api or has_authorized_feed


def is_cambodia_location(raw_location: str, location_filter: str = "Cambodia") -> bool:
    """Return True if a job location belongs to Cambodia (when filtering for Cambodia)."""
    if "cambodia" not in (location_filter or "cambodia").lower():
        return True
    low = (raw_location or "").strip().lower()
    if not low:
        return False
    return any(marker in low for marker in CAMBODIA_LOCATION_MARKERS)


def _parse_posted_date(raw_value: Any) -> date:
    """Parse ISO string, YYYY-MM-DD, or epoch milliseconds/seconds into a date."""
    if isinstance(raw_value, datetime):
        return raw_value.date()
    if isinstance(raw_value, date):
        return raw_value
    if isinstance(raw_value, (int, float)) and raw_value > 0:
        ts = float(raw_value)
        if ts > 1e12:
            ts /= 1000.0
        try:
            return datetime.fromtimestamp(ts, tz=timezone.utc).date()
        except (OSError, OverflowError, ValueError):
            return date.today()
    if isinstance(raw_value, str) and raw_value.strip():
        text = raw_value.strip()
        try:
            return datetime.fromisoformat(text.replace("Z", "+00:00")).date()
        except ValueError:
            try:
                return date.fromisoformat(text[:10])
            except ValueError:
                pass
    return date.today()


def _is_private_profile_url(url: str) -> bool:
    path = (urllib.parse.urlparse(url).path or "").lower()
    return any(seg in path for seg in ("/in/", "/pub/", "/mwlite/in/", "/messaging/"))


def normalize_authorized_job_record(raw: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    """
    Normalize a single job record from an approved LinkedIn Partner API or
    authorized JSON feed into the canonical dict consumed by scraper.py.
    """
    if not isinstance(raw, dict):
        return None

    title = str(raw.get("title") or raw.get("jobTitle") or "").strip()
    if not title or len(title) < 3:
        return None

    company_val = raw.get("company") or raw.get("companyName") or ""
    company_url = raw.get("company_url") or raw.get("companyUrl")
    company_logo_url = raw.get("company_logo_url") or raw.get("companyLogoUrl")
    if isinstance(company_val, dict):
        company = str(company_val.get("name") or "").strip()
        company_url = company_url or company_val.get("url")
        company_logo_url = company_logo_url or company_val.get("logoUrl") or company_val.get("logo_url")
    else:
        company = str(company_val).strip()
    if not company:
        company = "Cambodia Hiring Organization"

    source_url = str(
        raw.get("source_url")
        or raw.get("jobPostingUrl")
        or raw.get("applyUrl")
        or raw.get("url")
        or ""
    ).strip()
    if not source_url:
        return None
    clean_url, url_err = _validate_public_target_url(source_url)
    if url_err or not clean_url or _is_private_profile_url(clean_url):
        return None

    raw_loc = str(
        raw.get("location")
        or raw.get("formattedLocation")
        or raw.get("workplaceLocation")
        or ""
    ).strip()

    description = str(
        raw.get("description")
        or raw.get("jobDescription")
        or ""
    ).strip()

    job_id_raw = (
        raw.get("job_id")
        or raw.get("jobPostingId")
        or raw.get("externalJobPostingId")
        or raw.get("id")
    )
    job_id = str(job_id_raw).strip() if job_id_raw is not None and str(job_id_raw).strip() else None

    employment_type = str(
        raw.get("employment_type")
        or raw.get("employmentStatus")
        or raw.get("employmentType")
        or ""
    ).strip()
    seniority = str(
        raw.get("seniority")
        or raw.get("experienceLevel")
        or raw.get("experience_level")
        or ""
    ).strip()

    posted_at = _parse_posted_date(
        raw.get("posted_at") or raw.get("listedAt") or raw.get("postedAt")
    )

    salary_min = raw.get("salary_min")
    salary_max = raw.get("salary_max")
    salary_currency = raw.get("salary_currency")
    salary_period = raw.get("salary_period")
    salary_obj = raw.get("salary")
    if isinstance(salary_obj, dict):
        salary_min = salary_min if salary_min is not None else salary_obj.get("min")
        salary_max = salary_max if salary_max is not None else salary_obj.get("max")
        salary_currency = salary_currency or salary_obj.get("currency")
        salary_period = salary_period or salary_obj.get("period")

    return {
        "job_id": job_id,
        "title": title[:100],
        "raw_title": title[:255],
        "company": company[:150],
        "company_url": str(company_url).strip() if company_url else None,
        "company_logo_url": str(company_logo_url).strip() if company_logo_url else None,
        "location": raw_loc or "Phnom Penh, Cambodia",
        "description": description or f"{title} at {company} in {raw_loc or 'Cambodia'}.",
        "source_url": clean_url.split("?")[0],
        "posted_at": posted_at,
        "employment_type": employment_type,
        "seniority": seniority,
        "salary_min": salary_min,
        "salary_max": salary_max,
        "salary_currency": salary_currency,
        "salary_period": salary_period,
    }


def _extract_job_items_from_response(payload: Any) -> List[Dict[str, Any]]:
    if isinstance(payload, list):
        return [item for item in payload if isinstance(item, dict)]
    if isinstance(payload, dict):
        for key in ("elements", "jobs", "items", "data", "results"):
            val = payload.get(key)
            if isinstance(val, list):
                return [item for item in val if isinstance(item, dict)]
    return []


def fetch_authorized_linkedin_jobs(
    keywords: Optional[str] = None,
    location: str = "Cambodia",
    limit: int = 25,
    timeout: Optional[int] = None,
) -> LinkedInFetchResult:
    """
    Fetch Cambodia-focused LinkedIn job listings via an approved LinkedIn Partner API
    or explicitly authorized JSON feed.

    Stops immediately on HTTP 401/403/429/999 without retrying or rotating IPs.
    """
    if not is_authorized_linkedin_configured():
        return LinkedInFetchResult(
            ok=False,
            status="not_configured",
            error=(
                "LinkedIn does not provide a public Jobs Search API. "
                "Configure LINKEDIN_PARTNER_API_ENABLED=true with an approved "
                "LINKEDIN_API_BASE_URL + LINKEDIN_ACCESS_TOKEN or LINKEDIN_AUTHORIZED_FEED_URL."
            ),
            source_mode="unconfigured",
        )

    feed_url = (settings.LINKEDIN_AUTHORIZED_FEED_URL or "").strip()
    api_base = (settings.LINKEDIN_API_BASE_URL or "").strip()
    token = (settings.LINKEDIN_ACCESS_TOKEN or "").strip()

    if api_base and token:
        endpoint = api_base
        source_mode = "partner_api"
    else:
        endpoint = feed_url
        source_mode = "authorized_feed"

    clean_endpoint, url_err = _validate_public_target_url(endpoint)
    if url_err or not clean_endpoint:
        return LinkedInFetchResult(
            ok=False,
            status="error",
            error=f"invalid_endpoint: {url_err or 'invalid_url'}",
            source_mode=source_mode,
        )

    headers = {
        "Accept": "application/json",
        "X-Restli-Protocol-Version": "2.0.0",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"

    params: Dict[str, Any] = {
        "location": location,
        "count": max(1, min(int(limit or 25), 100)),
    }
    if keywords and keywords.strip():
        params["keywords"] = keywords.strip()

    effective_timeout = max(1, int(timeout or settings.LINKEDIN_API_TIMEOUT_SECONDS or 15))

    try:
        resp = requests.get(
            clean_endpoint,
            headers=headers,
            params=params,
            timeout=effective_timeout,
        )
    except requests.Timeout:
        return LinkedInFetchResult(
            ok=False,
            status="timeout",
            error="timeout",
            source_mode=source_mode,
        )
    except requests.RequestException as exc:
        safe_msg = _redact_token(str(exc))
        logger.warning("Authorized LinkedIn fetch failed: %s", safe_msg)
        return LinkedInFetchResult(
            ok=False,
            status="error",
            error=f"network_error: {safe_msg}",
            source_mode=source_mode,
        )

    if resp.status_code == 401:
        return LinkedInFetchResult(
            ok=False,
            status="auth_failed",
            status_code=401,
            error="unauthorized",
            source_mode=source_mode,
        )
    if resp.status_code in (403, 429, 999):
        return LinkedInFetchResult(
            ok=False,
            status="rate_limited" if resp.status_code in (429, 999) else "blocked",
            status_code=resp.status_code,
            error=f"http_{resp.status_code}_stopped_safely",
            source_mode=source_mode,
        )
    if resp.status_code >= 400:
        return LinkedInFetchResult(
            ok=False,
            status="error",
            status_code=resp.status_code,
            error=f"http_{resp.status_code}",
            source_mode=source_mode,
        )

    try:
        payload = resp.json()
    except ValueError:
        return LinkedInFetchResult(
            ok=False,
            status="error",
            status_code=resp.status_code,
            error="invalid_json_response",
            source_mode=source_mode,
        )

    raw_items = _extract_job_items_from_response(payload)
    normalized_jobs: List[Dict[str, Any]] = []
    filtered_non_cambodia = 0

    for item in raw_items:
        norm = normalize_authorized_job_record(item)
        if not norm:
            continue
        if not is_cambodia_location(norm["location"], location_filter=location):
            filtered_non_cambodia += 1
            continue
        normalized_jobs.append(norm)
        if len(normalized_jobs) >= max(1, int(limit or 25)):
            break

    return LinkedInFetchResult(
        ok=True,
        status="success",
        jobs=normalized_jobs,
        filtered_non_cambodia=filtered_non_cambodia,
        status_code=resp.status_code,
        source_mode=source_mode,
    )
