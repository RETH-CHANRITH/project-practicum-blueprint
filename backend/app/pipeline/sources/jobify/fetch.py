"""
backend/app/pipeline/sources/jobify/fetch.py
============================================
Pure Stage 1 (Connect) for Jobify Cambodia (`https://jobify.works`).

Strict module rules:
  - Knows ONLY Jobify public URLs, public JSON jobposts endpoint, and polite delay.
  - Direct HTTP by default (`proxy=False`); optional per-source proxy via
    `settings.is_proxy_enabled_for("jobify")`.
  - Respects `robots.txt` (fail-closed) and stops cleanly on rate limits or blocks.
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

BASE_URL = "https://jobify.works"
DEFAULT_API_URL = "https://api-v1.jobify.works/api/v1/jobposts"

client = HttpClient(delay=3.0, proxy=False)


def _resolve_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("jobify"):
        return HttpClient(delay=3.0, proxy=True)
    return client


def _format_salary(item: Dict[str, Any]) -> Optional[str]:
    sal_str = str(item.get("salary") or "").strip()
    if sal_str:
        return sal_str
    min_sal = item.get("min_salary")
    max_sal = item.get("max_salary")
    if isinstance(min_sal, (int, float)) and isinstance(max_sal, (int, float)) and (min_sal > 0 or max_sal > 0):
        if min_sal > 0 and max_sal > 0:
            return f"${int(min_sal)} - ${int(max_sal)}"
        return f"${int(min_sal or max_sal)}"
    if item.get("is_negotiable"):
        return "Negotiable"
    return None


def _build_raw_text(item: Dict[str, Any]) -> str:
    parts: List[str] = []
    title = str(item.get("job_title") or "").strip()
    if title:
        parts.append(title)
    company = str(item.get("company_name") or "").strip()
    if company:
        parts.append(f"Company: {company}")
    for lbl, key in (
        ("Category", "category"),
        ("Industry", "industry"),
        ("Job Type", "job_type"),
        ("Job Level", "job_level"),
        ("Working Hours", "working_hour"),
        ("Working Days", "working_day"),
    ):
        val = str(item.get(key) or "").strip()
        if val:
            parts.append(f"{lbl}: {val}")

    salary = _format_salary(item)
    if salary:
        parts.append(f"Salary: {salary}")

    loc_parts = [
        str(item.get(k) or "").strip()
        for k in ("district", "city_province", "country")
        if str(item.get(k) or "").strip()
    ]
    if loc_parts:
        parts.append(f"Location: {', '.join(loc_parts)}")

    skills = item.get("skills")
    if isinstance(skills, list) and skills:
        skill_names = [
            str(s.get("name") if isinstance(s, dict) else s).strip()
            for s in skills
            if (s.get("name") if isinstance(s, dict) else s)
        ]
        if skill_names:
            parts.append(f"Skills: {', '.join(skill_names)}")
    elif isinstance(skills, str) and skills.strip():
        parts.append(f"Skills: {skills.strip()}")

    if item.get("closing_date"):
        parts.append(f"Deadline: {item['closing_date']}")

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
    """Yield one new, unsaved `RawScrapedJob` per Jobify job post."""
    active_client = _resolve_client(http_client)
    seen = set(known_urls or ()) | set(known_ids or ())

    # Explicit HTML detail URLs mode (preserved for targeted fetches and tests)
    if detail_urls is not None:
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
                source_platform="jobify",
                source_name="Jobify",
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
                content_hash=compute_raw_content_hash("jobify", final_url, final_url, visible_text),
                processing_status="pending",
            )
        return

    # Public JSON jobposts feed
    yielded = 0
    for api_url in (list(api_urls) if api_urls is not None else [DEFAULT_API_URL]):
        resp = active_client.get(api_url)
        if not resp.ok or not resp.text:
            logger.warning(
                "Jobify API fetch stopped safely: %s (%s)",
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
            logger.warning("Jobify JSON decode error for %s: %s", api_url, exc)
            continue

        jp = body.get("job_posts") if isinstance(body, dict) else None
        items = jp.get("data") if isinstance(jp, dict) else (jp if isinstance(jp, list) else None)
        if not isinstance(items, list):
            continue

        for item in items:
            if yielded >= max_jobs:
                return
            if not isinstance(item, dict):
                continue
            status = str(item.get("status") or "").strip().lower()
            if status and status != "active":
                continue

            job_id = str(item.get("id") or "").strip()
            title = str(item.get("job_title") or "").strip()
            if not job_id or not title:
                continue

            job_url = f"{BASE_URL}/jobs/{job_id}"
            if job_id in seen or job_url in seen:
                break  # "Ask less": stop at first already-known job

            raw_text = _build_raw_text(item)
            if not raw_text:
                continue

            company = str(item.get("company_name") or "").strip() or None
            posted = str(item.get("created_at") or "").strip() or None
            deadline = str(item.get("closing_date") or "").strip() or None
            salary = _format_salary(item)
            job_type = str(item.get("job_type") or "").strip() or None
            job_level = str(item.get("job_level") or "").strip() or None

            yield RawScrapedJob(
                source_platform="jobify",
                source_name="Jobify",
                external_id=job_url,
                source_url=job_url,
                raw_text=raw_text,
                raw_company=company,
                raw_posted_at=posted,
                raw_deadline=deadline,
                raw_salary=salary,
                raw_job_type=job_type,
                raw_experience_level=job_level,
                raw_language=detect_language(raw_text),
                raw_payload={
                    "format": "json",
                    "job": item,
                    "url": job_url,
                },
                content_hash=compute_raw_content_hash("jobify", job_url, job_url, raw_text),
                processing_status="pending",
            )
            yielded += 1
