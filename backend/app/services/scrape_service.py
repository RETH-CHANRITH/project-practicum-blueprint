"""
backend/app/services/scrape_service.py
======================================
Business logic behind the admin "scrape now" button and dynamic source registry.
Resolves what the admin typed (a source name, a public job URL, or a Telegram
channel) into plug-in sources, saves new Telegram channels / public web URLs to
the existing `sources` table so future worker runs include them automatically,
and runs the SAME 4-stage pipeline as `python -m app.worker`.
"""

from __future__ import annotations

from datetime import datetime, timezone
import re
from typing import Any, Dict, List, Optional, Tuple
import urllib.parse

from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.models import RawScrapedJob, Source
from app.pipeline.run import connect_all, process_pending

_NAMED = {
    "telegram",
    "bongthom",
    "jobnet",
    "web",
    "linkedin",
    "khmer24",
    "cambojob",
    "camhr",
    "jobify",
    "reliefweb",
}
# Hosts already handled by dedicated plug-ins or disallowed for generic web fetch
_EXCLUDED_WEB_HOSTS = ("bongthom.com", "jobnet.com.kh", "linkedin.com", "t.me")


def _extract_tg_handle(raw: str) -> str:
    return re.sub(r"^(https?://)?t\.me/(s/)?", "", (raw or "").strip()).lstrip("@").split("/")[0].strip()


def resolve_target(source: str) -> Tuple[str, List[str], Dict[str, Any], Optional[str]]:
    """Return (label, plug-in names, fetch_kwargs, platform_filter) for a typed source."""
    raw = (source or "all").strip()
    low = raw.lower()

    if low in ("", "all"):
        return "All Active Sources", [], {}, None
    if low in _NAMED:
        return raw.title(), [low], {}, low
    if low.startswith("linkedin:"):
        kw = raw.split(":", 1)[1].strip() or None
        return "LinkedIn", ["linkedin"], {"keywords": kw}, "linkedin"
    if low.startswith(("http://", "https://")) and "t.me" not in low:
        return "Web", ["web"], {"urls": [raw]}, "web"
    # Anything else is treated as a Telegram channel (@name, name or t.me link)
    handle = _extract_tg_handle(raw)
    return "Telegram", ["telegram"], {"channels": [handle]}, "telegram"


def register_source_if_new(db: Session, fetch_kwargs: Dict[str, Any]) -> None:
    """Persist an admin-entered Telegram channel or public web URL into `sources`
    so the standalone worker automatically scrapes it on future cycles."""
    now = datetime.now(timezone.utc)

    for handle in fetch_kwargs.get("channels") or []:
        clean = _extract_tg_handle(handle)
        if not clean:
            continue
        code = f"tg_{re.sub(r'[^a-z0-9_]+', '_', clean.lower())[:44]}"
        url = f"https://t.me/s/{clean}"
        existing = db.query(Source).filter((Source.code == code) | (Source.url == url)).first()
        if existing:
            existing.is_active = True
            existing.last_scraped_at = now
        else:
            db.add(
                Source(
                    name=f"Telegram @{clean}"[:100],
                    code=code,
                    platform_type="telegram",
                    url=url,
                    is_active=True,
                    scrape_interval_minutes=settings.SCRAPER_INTERVAL_MINUTES,
                    last_scraped_at=now,
                )
            )
        db.commit()

    for raw_url in fetch_kwargs.get("urls") or []:
        url = raw_url.strip()
        parsed = urllib.parse.urlparse(url)
        host = (parsed.netloc or "").lower()
        if not host or any(ex in host for ex in _EXCLUDED_WEB_HOSTS):
            continue
        slug = re.sub(r"[^a-z0-9]+", "_", f"{host}{parsed.path}".lower()).strip("_")[:45]
        code = f"web_{slug}"
        existing = db.query(Source).filter((Source.code == code) | (Source.url == url)).first()
        if existing:
            existing.is_active = True
            existing.last_scraped_at = now
        else:
            db.add(
                Source(
                    name=f"Web {host}"[:100],
                    code=code,
                    platform_type="web_portal",
                    url=url,
                    is_active=True,
                    scrape_interval_minutes=settings.SCRAPER_INTERVAL_MINUTES,
                    last_scraped_at=now,
                )
            )
        db.commit()


# Deprecated/dead Telegram channels excluded from automatic worker cycles
_EXCLUDED_TG_HANDLES = {"workingnajob", "bongthomcom"}


def load_dynamic_fetch_kwargs(db: Session) -> Dict[str, Any]:
    """Read active Telegram channels and custom web URLs from `sources` + env
    so the worker automatically includes all default channels plus anything added via Admin."""
    try:
        active_rows = db.query(Source).filter(Source.is_active == True).all()  # noqa: E712
    except Exception:
        return {}
    if not isinstance(active_rows, list) or not active_rows:
        return {}

    from app.pipeline.sources.telegram.fetch import DEFAULT_CHANNELS as TG_DEFAULT_CHANNELS

    tg_channels: List[str] = []
    seen_tg_low: set[str] = set()
    web_urls: List[str] = []

    def _add_tg(raw_ch: str) -> None:
        h = _extract_tg_handle(raw_ch)
        if not h or " " in h:
            return
        low = h.lower()
        if low in _EXCLUDED_TG_HANDLES or low in seen_tg_low:
            return
        seen_tg_low.add(low)
        tg_channels.append(h)

    env_tg = [c.strip() for c in (getattr(settings, "TELEGRAM_CHANNELS", "") or "").split(",") if c.strip()]
    for ch in (env_tg or list(TG_DEFAULT_CHANNELS)):
        _add_tg(ch)

    env_web = [u.strip() for u in (getattr(settings, "WEB_SOURCE_URLS", "") or "").split(",") if u.strip()]
    for u in env_web:
        if u not in web_urls:
            web_urls.append(u)

    for row in active_rows:
        ptype = (getattr(row, "platform_type", "") or "").strip().lower()
        url = (getattr(row, "url", "") or "").strip()
        if not url:
            continue
        if ptype == "telegram" and "t.me" in url.lower() and " " not in url:
            _add_tg(url)
        elif ptype == "web_portal" and url.lower().startswith(("http://", "https://")):
            host = (urllib.parse.urlparse(url).netloc or "").lower()
            if host and not any(ex in host for ex in _EXCLUDED_WEB_HOSTS) and url not in web_urls:
                web_urls.append(url)

    kwargs: Dict[str, Any] = {}
    if tg_channels:
        kwargs["channels"] = tg_channels
    if web_urls:
        kwargs["urls"] = web_urls
    return kwargs


def run_scrape(db: Session, source: str, process_immediately: bool = True, limit: int = 200) -> Dict[str, Any]:
    """Connect (fetch -> raw rows) and optionally process pending rows via the shared pipeline."""
    from app.worker import SOURCES

    label, names, fetch_kwargs, platform = resolve_target(source)
    selected = [s for s in SOURCES if not names or getattr(s, "NAME", "") in names]
    if not selected:
        return {"label": label, "connect": {"total_staged_pending": 0, "sources": []}, "process": {}}

    # Save any newly entered Telegram channel or public web URL to `sources`
    if fetch_kwargs:
        register_source_if_new(db, fetch_kwargs)
    else:
        fetch_kwargs = load_dynamic_fetch_kwargs(db)

    connect = connect_all(db, selected, fetch_kwargs=fetch_kwargs) if fetch_kwargs else connect_all(db, selected)
    process = (
        process_pending(db, sources=selected, limit=limit, source_platform=platform)
        if process_immediately
        else {"processed": 0, "duplicates": 0, "rejected": 0, "failed": 0}
    )
    return {"label": label, "connect": connect, "process": process}


def pipeline_status(db: Session) -> Dict[str, Any]:
    """Live status from the raw table (the worker runs in a separate process)."""
    from sqlalchemy import func

    last = db.query(func.max(RawScrapedJob.last_seen_at)).scalar()
    pending = db.query(RawScrapedJob).filter(RawScrapedJob.processing_status == "pending").count()
    return {
        "current_status": "pending_rows" if pending else "active",
        "last_scraped_at": last.isoformat() if last else None,
    }
