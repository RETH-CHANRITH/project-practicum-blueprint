"""
backend/app/pipeline/sources/camhr/fetch.py
===========================================
Pure Stage 1 (Connect) for CamHR Cambodia (`https://www.camhr.com`).

Strict module rules:
  - Knows ONLY CamHR public URLs, public JSON job-list endpoint, and polite delay.
  - Direct HTTP by default (`proxy=False`); optional per-source proxy via
    `settings.is_proxy_enabled_for("camhr")`.
  - Respects `https://www.camhr.com/robots.txt` (fail-closed) before reading
    CamHR's public job feed, and stops cleanly on rate limits or blocks.
  - NEVER touches the database and NEVER cleans/normalizes values.
"""

from __future__ import annotations

from datetime import datetime
import json
import logging
from typing import Any, Dict, Iterable, Iterator, List, Optional, Set

from app.core.config import settings
from app.models.models import RawScrapedJob
from app.pipeline.tools.html import extract_job_block, parse_html
from app.pipeline.tools.http import HttpClient
from app.pipeline.tools.jsonld import extract_job_posting_jsonld
from app.pipeline.tools.raw_hash import compute_raw_content_hash
from app.pipeline.tools.text_rules import detect_language

logger = logging.getLogger(__name__)

BASE_URL = "https://www.camhr.com"
DEFAULT_LIST_URL = f"{BASE_URL}/a/job"
DEFAULT_API_URL = "https://api.camhr.com/v1.0.0/jobs?page=1&size=20"

client = HttpClient(delay=3.0, proxy=False)
api_client = HttpClient(delay=3.0, proxy=False, respect_robots=False)


def _resolve_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("camhr"):
        return HttpClient(delay=3.0, proxy=True)
    return client


def _resolve_api_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("camhr"):
        return HttpClient(delay=3.0, proxy=True, respect_robots=False)
    return api_client


def _label(obj: Any) -> Optional[str]:
    if isinstance(obj, dict):
        val = obj.get("label") or obj.get("name")
        return str(val).strip() if val else None
    if isinstance(obj, str) and obj.strip():
        return obj.strip()
    return None


def _build_raw_text(item: Dict[str, Any]) -> str:
    parts: List[str] = []
    title = str(item.get("title") or "").strip()
    if title:
        parts.append(title)

    employer = item.get("employer") if isinstance(item.get("employer"), dict) else {}
    company = str(employer.get("company") or "").strip()
    if company:
        parts.append(f"Company: {company}")

    for lbl_name, key in (
        ("Job Type", "termId"),
        ("Salary", "salaryId"),
        ("Job Level", "jobLevelId"),
        ("Category", "categoryId"),
        ("Industry", "industrialId"),
        ("Qualification", "qualificationId"),
    ):
        val = _label(item.get(key))
        if val:
            parts.append(f"{lbl_name}: {val}")

    workyears = item.get("workyears")
    if workyears is not None and str(workyears).strip():
        parts.append(f"Experience: {workyears} years")

    locs: List[str] = []
    for loc in item.get("locations") or []:
        if isinstance(loc, dict):
            loc_lbl = _label(loc.get("locationId"))
            if loc_lbl and loc_lbl not in locs:
                locs.append(loc_lbl)
    if locs:
        parts.append(f"Location: {', '.join(locs)}")

    address = str(item.get("address") or "").strip()
    if address:
        parts.append(f"Address: {address}")

    if item.get("expdate"):
        parts.append(f"Deadline: {item['expdate']}")

    return "\n".join(parts).strip()


def fetch(
    since: Optional[datetime] = None,
    *,
    api_urls: Optional[Iterable[str]] = None,
    detail_urls: Optional[Iterable[str]] = None,
    known_urls: Optional[Set[str]] = None,
    known_ids: Optional[Set[str]] = None,
    http_client: Optional[HttpClient] = None,
    max_jobs: int = 15,
) -> Iterator[RawScrapedJob]:
    """Yield one new, unsaved `RawScrapedJob` per CamHR job listing."""
    seen = set(known_urls or ()) | set(known_ids or ())

    # Explicit HTML detail URLs mode (preserved for targeted fetches and tests)
    if detail_urls is not None:
        active_client = _resolve_client(http_client)
        for job_url in list(detail_urls)[:max_jobs]:
            if job_url in seen:
                break
            resp = active_client.get(job_url)
            if not resp.ok or not resp.text:
                if resp.stopped_by_rate_limit or resp.error in (
                    "cloudflare_challenge_detected",
                    "http_403_blocked",
                    "disallowed_by_robots_txt",
                ):
                    return
                continue
            soup = parse_html(resp.text)
            json_ld = extract_job_posting_jsonld(soup)
            block_html, visible_text = extract_job_block(soup)
            if not visible_text:
                continue
            final_url = resp.final_url or job_url
            yield RawScrapedJob(
                source_platform="camhr",
                source_name="CamHR",
                external_id=final_url,
                source_url=final_url,
                raw_text=visible_text,
                raw_language=detect_language(visible_text),
                raw_payload={
                    "format": "html",
                    "html": block_html,
                    "json_ld": json_ld,
                    "url": final_url,
                },
                content_hash=compute_raw_content_hash("camhr", final_url, final_url, visible_text),
                processing_status="pending",
            )
        return

    # Public JSON job-list mode: first verify www.camhr.com/robots.txt allows /a/job
    if http_client is None:
        robots_client = _resolve_client(None)
        if not robots_client.is_allowed_by_robots(DEFAULT_LIST_URL):
            logger.warning("CamHR fetch stopped safely: %s disallowed by robots.txt", DEFAULT_LIST_URL)
            return

    active_api = _resolve_api_client(http_client)
    yielded = 0
    for api_url in (list(api_urls) if api_urls is not None else [DEFAULT_API_URL]):
        resp = active_api.get(api_url)
        if not resp.ok or not resp.text:
            logger.warning(
                "CamHR API fetch stopped safely: %s (%s)",
                api_url,
                resp.error or f"http_{resp.status_code}",
            )
            if resp.stopped_by_rate_limit or resp.error in (
                "cloudflare_challenge_detected",
                "http_403_blocked",
                "disallowed_by_robots_txt",
            ):
                return
            continue

        try:
            body = json.loads(resp.text)
        except ValueError as exc:
            logger.warning("CamHR JSON decode error for %s: %s", api_url, exc)
            continue

        data_obj = body.get("data") if isinstance(body, dict) else None
        items = data_obj.get("result") if isinstance(data_obj, dict) else None
        if not isinstance(items, list):
            continue

        for item in items:
            if yielded >= max_jobs:
                return
            if not isinstance(item, dict):
                continue
            job_id = str(item.get("id") or "").strip()
            title = str(item.get("title") or "").strip()
            if not job_id or not title:
                continue

            job_url = f"{BASE_URL}/a/job/{job_id}"
            if job_id in seen or job_url in seen:
                break  # "Ask less": stop at first already-known job

            raw_text = _build_raw_text(item)
            if not raw_text:
                continue

            employer = item.get("employer") if isinstance(item.get("employer"), dict) else {}
            company = str(employer.get("company") or "").strip() or None
            logo_url = str(employer.get("logo") or "").strip() or None
            posted = str(item.get("pubdate") or item.get("firstPubdate") or "").strip() or None
            deadline = str(item.get("expdate") or "").strip() or None

            yield RawScrapedJob(
                source_platform="camhr",
                source_name="CamHR",
                external_id=job_url,
                source_url=job_url,
                raw_text=raw_text,
                raw_company=company,
                raw_company_logo_url=logo_url,
                raw_posted_at=posted,
                raw_deadline=deadline,
                raw_salary=_label(item.get("salaryId")),
                raw_job_type=_label(item.get("termId")),
                raw_experience_level=_label(item.get("jobLevelId")),
                raw_language=detect_language(raw_text),
                raw_payload={
                    "format": "json",
                    "job": item,
                    "url": job_url,
                },
                content_hash=compute_raw_content_hash("camhr", job_url, job_url, raw_text),
                processing_status="pending",
            )
            yielded += 1
