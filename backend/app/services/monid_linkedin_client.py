"""
backend/app/services/monid_linkedin_client.py
=============================================
Pure-Python REST client for fetching public Cambodia LinkedIn job listings via
the Monid Gateway API (`POST https://api.monid.ai/v1/run` -> `crawl4ai`
`/linkedin/jobs`).

Strict rules:
  - Public job listings ONLY — never collects personal LinkedIn profiles.
  - Zero Node.js dependency: works identically on local Mac and Render 24/7.
  - Implements advisor-validated Cambodia cleaning rules:
      1. Rejects LinkedIn mis-geocoded village locations (e.g. "Ou, Kampong Speu, Cambodia", "Phum ...").
      2. Rejects repetitive AI-training/annotator spam gigs.
      3. Deduplicates across multi-query pages by `job_id` and newest `(title, company)`.
  - Never logs or leaks `MONID_API_KEY`.
"""

from __future__ import annotations

import json
import logging
from pathlib import Path
import re
import time
from typing import Any, Dict, Iterable, List, Optional, Tuple

import requests

from app.core.config import settings
from app.services.linkedin_client import (
    LinkedInFetchResult,
    is_cambodia_location,
)

logger = logging.getLogger(__name__)

_COOLDOWN_STATE_FILE = Path(__file__).resolve().parents[2] / "uploads" / "monid_linkedin_last_run.json"


def _is_within_cooldown(min_hours: float) -> Tuple[bool, float]:
    """Return `(should_skip, hours_since_last)` based on persisted last successful run."""
    if min_hours <= 0:
        return False, 999.0
    try:
        if not _COOLDOWN_STATE_FILE.exists():
            return False, 999.0
        data = json.loads(_COOLDOWN_STATE_FILE.read_text(encoding="utf-8"))
        last_ts = float(data.get("last_run_epoch") or 0.0)
        if last_ts <= 0:
            return False, 999.0
        elapsed_h = (time.time() - last_ts) / 3600.0
        return elapsed_h < min_hours, elapsed_h
    except Exception:
        return False, 999.0


def _record_successful_run() -> None:
    try:
        _COOLDOWN_STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
        _COOLDOWN_STATE_FILE.write_text(
            json.dumps({"last_run_epoch": time.time()}),
            encoding="utf-8",
        )
    except Exception:
        pass

# Advisor-validated cleaning rules (from linkedin-jobs-sample/scripts/merge.py)
_REAL_CAMBODIA_CITIES_RE = re.compile(
    r"phnom\s*penh|siem\s*reap|battambang|sihanouk|preah\s*sihanouk|kampot|kandal|poipet|bavet|remote",
    re.IGNORECASE,
)
_GIG_SPAM_COMPANIES = {
    "sme careers",
    "volga partners",
    "khmerdata tech",
    "innodata india private limited",
    "productive playhouse",
}
_GIG_SPAM_TITLE_RE = re.compile(
    r"\b(?:annotator|data\s+training|contributor|ai\s+(?:performance\s+)?evaluator|computer[- ]use\s+trainer)\b",
    re.IGNORECASE,
)


def _redact_monid_key(message: str) -> str:
    redacted = str(message or "")
    key = (getattr(settings, "MONID_API_KEY", "") or "").strip()
    if key and len(key) >= 4:
        redacted = redacted.replace(key, "[REDACTED]")
    return redacted


def is_monid_linkedin_configured() -> bool:
    """Return True only when Monid LinkedIn gateway is enabled and has an API key."""
    enabled = bool(getattr(settings, "MONID_ENABLED", False))
    api_key = (getattr(settings, "MONID_API_KEY", "") or "").strip()
    return enabled and bool(api_key)


def is_valid_cambodia_linkedin_location(location: str) -> bool:
    """
    Filter out LinkedIn's mis-geocoded foreign postings placed into tiny
    Cambodian villages (e.g. 'Ou, Kampong Speu, Cambodia' or 'Phum ...').
    Keep real Cambodian cities or bare province/country labels (`<= 2` parts).
    """
    loc = (location or "").strip()
    if not loc:
        return False
    if not is_cambodia_location(loc, "Cambodia") and "remote" not in loc.lower():
        return False
    parts = [p.strip() for p in loc.split(",") if p.strip()]
    if not parts:
        return False
    if parts[0].lower().startswith("phum"):
        return False
    if _REAL_CAMBODIA_CITIES_RE.search(loc):
        return True
    return len(parts) <= 2


def is_ai_training_gig_spam(title: str, company: str) -> bool:
    """Return True for repetitive AI-data-training gig spam listings."""
    comp = (company or "").strip().lower()
    if comp in _GIG_SPAM_COMPANIES:
        return True
    return bool(_GIG_SPAM_TITLE_RE.search(title or ""))


def _configured_queries(keywords: Optional[str] = None) -> List[str]:
    if keywords and keywords.strip():
        return [q.strip() for q in keywords.split(",") if q.strip()]
    raw = (getattr(settings, "MONID_LINKEDIN_QUERIES", "") or "").strip()
    queries = [q.strip() for q in raw.split(",") if q.strip()]
    return queries or ["software engineer", "developer", "IT", "data", "marketing"]


def _extract_rows_from_monid_response(data: Dict[str, Any]) -> Tuple[Optional[List[Dict[str, Any]]], int, str]:
    """Return `(rows_or_none, provider_http_status, status_label)` from a Monid `/v1/run` payload."""
    status = str(data.get("status") or "").upper()
    pr = data.get("providerResponse") if isinstance(data.get("providerResponse"), dict) else {}
    http_status = int(pr.get("httpStatus") or (200 if status == "COMPLETED" else 0))

    if status != "COMPLETED" or http_status != 200:
        return None, http_status, f"{status or 'UNKNOWN'} / provider {http_status}"

    output = data.get("output")
    if isinstance(output, dict) and isinstance(output.get("rows"), list):
        return output["rows"], http_status, "ok"
    if isinstance(data.get("rows"), list):
        return data["rows"], http_status, "ok"
    return [], http_status, "ok"


def _poll_monid_run(
    base_url: str,
    run_id: str,
    headers: Dict[str, str],
    timeout_seconds: int,
) -> Optional[Dict[str, Any]]:
    """Poll `GET /v1/runs/{run_id}` until COMPLETED/FAILED or timeout."""
    deadline = time.monotonic() + max(10, timeout_seconds)
    url = f"{base_url}/runs/{run_id}"
    while time.monotonic() < deadline:
        time.sleep(2.0)
        resp = requests.get(url, headers=headers, timeout=20)
        if resp.status_code != 200:
            return None
        data = resp.json()
        st = str(data.get("status") or "").upper()
        if st not in ("QUEUED", "RUNNING", "PENDING"):
            return data
    return None


def normalize_monid_linkedin_row(
    row: Dict[str, Any],
    *,
    found_by: Optional[List[str]] = None,
) -> Optional[Dict[str, Any]]:
    """
    Convert a raw Monid `crawl4ai /linkedin/jobs` row into the standard
    LinkedIn job record dict consumed by `linkedin/fetch.py` & `linkedin/parse.py`.
    Returns `None` if invalid, mis-geocoded village, or AI-training gig spam.
    """
    title = str(row.get("title") or "").strip()
    company = str(row.get("company") or "").strip()
    location = str(row.get("location") or "").strip()
    url = str(row.get("url") or row.get("source_url") or "").strip()
    job_id = str(row.get("job_id") or url).strip()

    if len(title) < 3 or not company or not url:
        return None
    if not is_valid_cambodia_linkedin_location(location):
        return None
    if is_ai_training_gig_spam(title, company):
        return None

    posted_on = str(row.get("posted_on") or row.get("posted_at") or "").strip() or None
    description = str(row.get("description") or "").strip()
    employment_type = str(row.get("employment_type") or "").strip() or None
    seniority = str(row.get("seniority") or "").strip() or None
    industries = str(row.get("industries") or "").strip() or None
    salary_raw = str(row.get("salary") or "").strip() or None

    # Only ~25% of LinkedIn search cards return a full description; when absent,
    # synthesize a concise factual summary strictly from the returned card fields
    # (never fabricating salary or requirements).
    if not description:
        summary_parts = [f"Position: {title}", f"Company: {company}", f"Location: {location}"]
        if employment_type:
            summary_parts.append(f"Employment Type: {employment_type}")
        if seniority:
            summary_parts.append(f"Seniority: {seniority}")
        if industries:
            summary_parts.append(f"Industry: {industries}")
        if salary_raw:
            summary_parts.append(f"Salary: {salary_raw}")
        summary_parts.append(f"Apply on LinkedIn: {url}")
        description = "\n".join(summary_parts)

    return {
        "job_id": job_id,
        "title": title,
        "raw_title": title,
        "company": company,
        "location": location,
        "description": description,
        "source_url": url,
        "posted_at": posted_on,
        "employment_type": employment_type,
        "seniority": seniority,
        "industries": industries,
        "salary_raw": salary_raw,
        "applicants_count": row.get("applicants_count"),
        "found_by": list(found_by or row.get("found_by") or []),
        "source_provider": "monid_crawl4ai",
    }


def fetch_monid_linkedin_jobs(
    *,
    keywords: Optional[str] = None,
    location: Optional[str] = None,
    max_pages: Optional[int] = None,
    page_size: Optional[int] = None,
    with_description: Optional[bool] = None,
    queries: Optional[Iterable[str]] = None,
    respect_cooldown: bool = False,
) -> LinkedInFetchResult:
    """Fetch public Cambodia LinkedIn jobs through Monid's `crawl4ai /linkedin/jobs` API."""
    if not is_monid_linkedin_configured():
        return LinkedInFetchResult(
            ok=False,
            status="not_configured",
            source_mode="monid_unconfigured",
            error="Monid LinkedIn API is not enabled or MONID_API_KEY is empty.",
        )

    # Protect Monid credit during frequent cron cycles (default 4h cooldown; manual keyword runs bypass)
    min_hours = float(getattr(settings, "MONID_LINKEDIN_MIN_INTERVAL_HOURS", 4.0) or 0.0)
    if respect_cooldown and not keywords and queries is None:
        skip, elapsed_h = _is_within_cooldown(min_hours)
        if skip:
            logger.info(
                "Monid LinkedIn skipped by %.1fh cooldown (last run %.2fh ago).",
                min_hours,
                elapsed_h,
            )
            return LinkedInFetchResult(
                ok=True,
                status="success",
                jobs=[],
                source_mode="monid_cooldown_skip",
            )

    base_url = (getattr(settings, "MONID_API_BASE_URL", "https://api.monid.ai/v1") or "https://api.monid.ai/v1").rstrip("/")
    api_key = (settings.MONID_API_KEY or "").strip()
    target_location = (location or getattr(settings, "MONID_LINKEDIN_LOCATION", "Cambodia") or "Cambodia").strip()
    limit_per_page = max(1, min(60, int(page_size or getattr(settings, "MONID_LINKEDIN_PAGE_SIZE", 60))))
    pages = max(1, min(4, int(max_pages or getattr(settings, "MONID_LINKEDIN_MAX_PAGES", 2))))
    fetch_desc = (
        bool(with_description)
        if with_description is not None
        else bool(getattr(settings, "MONID_LINKEDIN_WITH_DESCRIPTION", True))
    )
    timeout_s = max(10, min(120, int(getattr(settings, "MONID_LINKEDIN_TIMEOUT_SECONDS", 120))))
    query_list = list(queries) if queries is not None else _configured_queries(keywords)

    headers = {
        "Authorization": f"Bearer {api_key}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    }

    by_job_id: Dict[str, Dict[str, Any]] = {}
    filtered_count = 0
    total_cost = 0.0
    any_success = False

    for query in query_list:
        for page in range(pages):
            start = page * limit_per_page
            payload = {
                "provider": "crawl4ai",
                "endpoint": "/linkedin/jobs",
                "input": {
                    "query": query,
                    "location": target_location,
                    "limit": limit_per_page,
                    "start": start,
                    "with_description": fetch_desc,
                    "timeout": timeout_s,
                },
            }
            try:
                resp = requests.post(
                    f"{base_url}/run",
                    json=payload,
                    headers=headers,
                    timeout=timeout_s + 15,
                )
            except requests.Timeout:
                logger.warning("Monid LinkedIn call timed out for query=%r page=%d", query, page + 1)
                break
            except requests.RequestException as exc:
                return LinkedInFetchResult(
                    ok=False,
                    status="error",
                    source_mode="monid_crawl4ai",
                    error=_redact_monid_key(str(exc)),
                )

            if resp.status_code in (401, 403):
                return LinkedInFetchResult(
                    ok=False,
                    status="auth_failed",
                    status_code=resp.status_code,
                    source_mode="monid_crawl4ai",
                    error="Monid API authentication failed (check MONID_API_KEY / balance).",
                )
            if resp.status_code == 429:
                return LinkedInFetchResult(
                    ok=False,
                    status="rate_limited",
                    status_code=429,
                    source_mode="monid_crawl4ai",
                    error="Monid API rate limited (HTTP 429).",
                )
            if resp.status_code >= 400:
                logger.warning("Monid LinkedIn query=%r page=%d returned HTTP %s", query, page + 1, resp.status_code)
                break

            try:
                data = resp.json()
            except ValueError:
                break

            if str(data.get("status") or "").upper() in ("QUEUED", "RUNNING", "PENDING") and data.get("runId"):
                polled = _poll_monid_run(base_url, str(data["runId"]), headers, timeout_s)
                if not polled:
                    break
                data = polled

            cost_val = (data.get("cost") or {}).get("value") if isinstance(data.get("cost"), dict) else 0.0
            try:
                total_cost += float(cost_val or 0.0)
            except (TypeError, ValueError):
                pass

            rows, provider_http, status_label = _extract_rows_from_monid_response(data)
            if rows is None:
                # Per advisor's README: empty page 2 returns HTTP 503 (free) -> stop paging cleanly
                logger.info("Monid LinkedIn query=%r page=%d ended (%s)", query, page + 1, status_label)
                break

            any_success = True
            for raw_row in rows:
                if not isinstance(raw_row, dict):
                    continue
                jid = str(raw_row.get("job_id") or raw_row.get("url") or "").strip()
                if not jid:
                    continue
                if jid in by_job_id:
                    fb = by_job_id[jid].setdefault("found_by", [])
                    if query not in fb:
                        fb.append(query)
                    # Upgrade description if a later call returned a richer one
                    if raw_row.get("description") and not by_job_id[jid].get("description"):
                        by_job_id[jid]["description"] = raw_row["description"]
                else:
                    by_job_id[jid] = {**raw_row, "found_by": [query]}

            if len(rows) < limit_per_page:
                break

    # Normalize & deduplicate by newest (title.lower(), company.lower()) per advisor's merge.py
    kept_by_role: Dict[Tuple[str, str], Dict[str, Any]] = {}
    for raw_row in by_job_id.values():
        norm = normalize_monid_linkedin_row(raw_row, found_by=raw_row.get("found_by"))
        if norm is None:
            filtered_count += 1
            continue
        key = (norm["title"].lower(), norm["company"].lower())
        existing = kept_by_role.get(key)
        if existing is None or (norm.get("posted_at") or "") > (existing.get("posted_at") or ""):
            kept_by_role[key] = norm

    jobs = sorted(kept_by_role.values(), key=lambda r: r.get("posted_at") or "", reverse=True)
    if any_success and respect_cooldown:
        _record_successful_run()

    logger.info(
        "Monid LinkedIn fetch complete: raw=%d kept=%d filtered=%d total_cost=$%.5f",
        len(by_job_id),
        len(jobs),
        filtered_count,
        total_cost,
    )
    return LinkedInFetchResult(
        ok=any_success,
        status="success" if any_success else "error",
        jobs=jobs,
        filtered_non_cambodia=filtered_count,
        status_code=200 if any_success else None,
        source_mode="monid_crawl4ai",
        error=None if any_success else "No successful Monid LinkedIn query responses.",
    )
