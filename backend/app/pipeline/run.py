"""
backend/app/pipeline/run.py
===========================
Shared orchestrator for the 4-stage re-runnable pipeline:
  1. `connect_all(db, sources)`      — calls each source's pure `fetch(since)`
                                       and saves yielded `RawScrapedJob` rows.
  2. `process_pending(db, sources)`  — dispatches each pending row to its
                                       source's `parse(raw)`, then runs shared
                                       `normalize` -> `link` -> `dedup` -> `save`.
  3. `reset_to_pending(db)`          — resets rows back to `pending` so improved
                                       rules can re-run without scraping again.

Strict module rules:
  - Source folders NEVER touch the DB; `run.py` handles all staging writes.
  - `run.py` NEVER names any specific source — sources are passed in via `sources`.
  - If one source fails or gets blocked, the remaining sources still run.
"""

from __future__ import annotations

from datetime import datetime, timezone
import hashlib
import inspect
import logging
import time
from typing import Any, Dict, Iterable, List, Optional, Sequence, Set
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.models.models import RawScrapedJob
from app.pipeline.dedup import find_match
from app.pipeline.link import link
from app.pipeline.normalize import normalize
from app.pipeline.parsed_post import NotAJob
from app.pipeline.save import save_in_transaction
from app.pipeline.validate import validate_job_values
from app.services.realtime_events import publish_admin_event

logger = logging.getLogger("app.pipeline.run")


def _persist_yielded_raw_row(db: Session, row: RawScrapedJob) -> str:
    """
    Save one unsaved `RawScrapedJob` yielded by a source's `fetch(since)`.

    Immutable-raw rule: NEVER change `raw_text` on an existing row after it is saved.
    - Exact same `content_hash` already exists -> touch `last_seen_at` only (`'unchanged'`).
    - New post OR edited post (new `content_hash`) -> insert a new `pending` row so the
      original `raw_text` stays untouched for audit/debugging while the edited version
      updates the canonical `job_listings` row in Stage 4 (`'inserted'` or `'edited'`).
    """
    now = datetime.now(timezone.utc)
    if row.external_id and len(row.external_id) > 120:
        digest = hashlib.sha256(row.external_id.encode("utf-8")).hexdigest()[:48]
        row.external_id = f"sha256:{digest}"
    if row.content_hash:
        same_hash = (
            db.query(RawScrapedJob)
            .filter(RawScrapedJob.content_hash == row.content_hash)
            .first()
        )
        if same_hash is not None:
            same_hash.last_seen_at = now
            # Backfill missing poster image_url(s) on previously staged rows
            # (without ever mutating immutable raw_text) so rejected posters
            # can be rescued by Vision AI on the next pass.
            new_payload = row.raw_payload if isinstance(row.raw_payload, dict) else {}
            old_payload = dict(same_hash.raw_payload) if isinstance(same_hash.raw_payload, dict) else {}
            backfilled = False
            if new_payload.get("image_url") and not old_payload.get("image_url"):
                old_payload["image_url"] = new_payload["image_url"]
                backfilled = True
            if new_payload.get("image_urls") and not old_payload.get("image_urls"):
                old_payload["image_urls"] = new_payload["image_urls"]
                backfilled = True
            if backfilled:
                same_hash.raw_payload = old_payload
                if same_hash.processing_status == "rejected":
                    same_hash.processing_status = "pending"
                    same_hash.rejection_reason = None
                    same_hash.processed_at = None
                    db.commit()
                    return "updated"
            db.commit()
            return "unchanged"

    prior_same_post = (
        db.query(RawScrapedJob)
        .filter(
            RawScrapedJob.source_platform == row.source_platform,
            RawScrapedJob.external_id == row.external_id,
        )
        .first()
    )
    row.processing_status = "pending"
    row.scraped_at = row.scraped_at or now
    row.last_seen_at = now
    db.add(row)
    db.commit()
    return "updated" if prior_same_post is not None else "inserted"


def _last_seen_for_source(
    db: Session,
    source_name: str,
    channel_handle: Optional[str] = None,
) -> Optional[datetime]:
    q = db.query(func.max(RawScrapedJob.scraped_at)).filter(
        RawScrapedJob.source_platform == source_name
    )
    if channel_handle:
        handle_at = channel_handle if channel_handle.startswith("@") else f"@{channel_handle}"
        q = q.filter(RawScrapedJob.source_name.ilike(handle_at))
    return q.scalar()


def _has_legacy_missing_image_rejects(
    db: Session,
    source_name: str,
    channel_handle: Optional[str] = None,
) -> bool:
    q = db.query(RawScrapedJob.raw_payload).filter(
        RawScrapedJob.source_platform == source_name,
        RawScrapedJob.processing_status == "rejected",
    )
    if channel_handle:
        handle_at = channel_handle if channel_handle.startswith("@") else f"@{channel_handle}"
        q = q.filter(RawScrapedJob.source_name.ilike(handle_at))
    for (payload,) in q.limit(100).all():
        if isinstance(payload, dict) and payload.get("has_image") and not payload.get("image_url"):
            return True
    return False


def _known_ids_for_source(db: Session, source_name: str) -> Set[str]:
    rows = (
        db.query(
            RawScrapedJob.external_id,
            RawScrapedJob.source_url,
            RawScrapedJob.content_hash,
            RawScrapedJob.processing_status,
            RawScrapedJob.raw_payload,
        )
        .filter(RawScrapedJob.source_platform == source_name)
        .all()
    )
    known: Set[str] = set()
    for ext_id, url, c_hash, proc_status, payload in rows:
        # Allow legacy rejected poster rows that lacked `image_url` to be
        # re-yielded so `_persist_yielded_raw_row` backfills `image_url` for Vision AI.
        if (
            proc_status == "rejected"
            and isinstance(payload, dict)
            and payload.get("has_image")
            and not payload.get("image_url")
        ):
            continue
        if ext_id:
            known.add(str(ext_id))
        if url:
            known.add(str(url))
        if c_hash:
            known.add(str(c_hash))
    return known


def connect_source(
    db: Session,
    source: Any,
    since: Optional[datetime] = None,
    fetch_kwargs: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Run Stage 1 (`source.fetch(since)`) for one source and persist yielded rows.

    `fetch_kwargs` passes extra, source-specific arguments (e.g. `channels=[...]`,
    `urls=[...]`); only those accepted by the source's `fetch` signature are used.
    """
    name = getattr(source, "NAME", "unknown")
    channels_arg = (fetch_kwargs or {}).get("channels")
    single_channel = (
        str(channels_arg[0]).strip()
        if isinstance(channels_arg, (list, tuple)) and len(channels_arg) == 1
        else None
    )
    if since is not None:
        effective_since = since
    elif getattr(source, "USE_PER_ITEM_DEDUP_ONLY", False) or channels_arg:
        # Multi-channel sources must NEVER cut off slower channels using a busier
        # channel's timestamp; `known_ids` already deduplicates unchanged posts.
        if single_channel and not _has_legacy_missing_image_rejects(db, name, single_channel):
            effective_since = _last_seen_for_source(db, name, single_channel)
        else:
            effective_since = None
    else:
        effective_since = _last_seen_for_source(db, name)
    inserted = 0
    updated = 0
    unchanged = 0
    error: Optional[str] = None

    try:
        kwargs: Dict[str, Any] = {"since": effective_since}
        sig = inspect.signature(source.fetch)
        if "known_ids" in sig.parameters:
            kwargs["known_ids"] = _known_ids_for_source(db, name)
        for key, val in (fetch_kwargs or {}).items():
            if key in sig.parameters:
                kwargs[key] = val
        for raw_row in source.fetch(**kwargs):
            outcome = _persist_yielded_raw_row(db, raw_row)
            if outcome == "inserted":
                inserted += 1
            elif outcome == "updated":
                updated += 1
            else:
                unchanged += 1
    except Exception as exc:
        db.rollback()
        error = str(exc)
        logger.warning("Source '%s' failed during connect: %s", name, exc)

    return {
        "source": name,
        "inserted": inserted,
        "updated": updated,
        "unchanged": unchanged,
        "staged_pending": inserted + updated,
        "error": error,
    }


def connect_all(
    db: Session,
    sources: Sequence[Any],
    since: Optional[datetime] = None,
    fetch_kwargs: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Run Stage 1 across all given sources independently (one failure never stops others)."""
    results: List[Dict[str, Any]] = []
    total_staged = 0
    for src in sources:
        res = connect_source(db, src, since=since, fetch_kwargs=fetch_kwargs)
        results.append(res)
        total_staged += int(res["staged_pending"])
    return {
        "sources": results,
        "total_staged_pending": total_staged,
    }


def reset_to_pending(
    db: Session,
    source_platform: Optional[str] = None,
    include_rejected: bool = True,
) -> int:
    """
    Reset existing `raw_scraped_jobs` rows back to `pending` so improved parse,
    normalize, link, or dedup rules can be re-run without scraping again.
    """
    statuses = ["processed", "duplicate", "failed"]
    if include_rejected:
        statuses.append("rejected")

    q = db.query(RawScrapedJob).filter(RawScrapedJob.processing_status.in_(statuses))
    if source_platform:
        q = q.filter(RawScrapedJob.source_platform == source_platform.strip().lower())

    rows = q.all()
    for r in rows:
        r.processing_status = "pending"
        r.rejection_reason = None
        r.match_reason = None
        r.processed_at = None
    db.commit()
    return len(rows)


def process_pending(
    db: Session,
    sources: Iterable[Any],
    limit: int = 200,
    source_platform: Optional[str] = None,
    source_name: Optional[str] = None,
    raw_id: Optional[int] = None,
    raw_ids: Optional[Sequence[int]] = None,
    max_seconds: Optional[float] = None,
) -> Dict[str, Any]:
    """
    Run Stages 2, 3, and 4 on pending `raw_scraped_jobs` rows using the
    provided `sources` plug-in list (zero hardcoded source names).
    """
    parser_by_name = {
        getattr(src, "NAME", "").strip().lower(): src.parse
        for src in sources
        if getattr(src, "NAME", None)
    }

    q = db.query(RawScrapedJob).filter(RawScrapedJob.processing_status == "pending")
    if raw_id is not None:
        q = q.filter(RawScrapedJob.id == int(raw_id))
    if raw_ids is not None:
        clean_ids = [int(i) for i in raw_ids if i is not None]
        if not clean_ids:
            return {
                "scanned": 0,
                "processed": 0,
                "duplicates": 0,
                "rejected": 0,
                "failed": 0,
                "errors": [],
            }
        q = q.filter(RawScrapedJob.id.in_(clean_ids))
    if source_platform:
        q = q.filter(RawScrapedJob.source_platform == source_platform.strip().lower())
    if source_name:
        q = q.filter(RawScrapedJob.source_name.ilike(source_name.strip()))

    rows = q.order_by(RawScrapedJob.id.asc()).limit(max(1, int(limit))).all()

    summary: Dict[str, Any] = {
        "scanned": 0,
        "processed": 0,
        "duplicates": 0,
        "rejected": 0,
        "failed": 0,
        "by_source": {},
    }

    def _bump(plat: str, key: str) -> None:
        bucket = summary["by_source"].setdefault(
            plat or "unknown",
            {"scanned": 0, "processed": 0, "duplicates": 0, "rejected": 0, "failed": 0},
        )
        bucket[key] += 1

    deadline_mono = (time.monotonic() + float(max_seconds)) if max_seconds and max_seconds > 0 else None

    for raw_row in rows:
        if deadline_mono is not None and summary["scanned"] > 0 and time.monotonic() >= deadline_mono:
            break
        summary["scanned"] += 1
        platform = (raw_row.source_platform or "").strip().lower()
        _bump(platform, "scanned")
        parser = parser_by_name.get(platform)
        if parser is None:
            raw_row.processing_status = "failed"
            raw_row.rejection_reason = f"no_parser_registered_for_{platform or 'unknown'}"
            raw_row.processed_at = datetime.now(timezone.utc)
            db.commit()
            summary["failed"] += 1
            _bump(platform, "failed")
            continue

        try:
            # Stage 2: Parse (in memory, source-specific, post's own words)
            parsed = parser(raw_row)
        except NotAJob as rej:
            raw_row.processing_status = "rejected"
            raw_row.rejection_reason = rej.full_reason[:500]
            raw_row.processed_at = datetime.now(timezone.utc)
            db.commit()
            summary["rejected"] += 1
            _bump(platform, "rejected")
            continue
        except Exception as exc:
            db.rollback()
            raw_row.processing_status = "failed"
            raw_row.rejection_reason = f"parse_error:{str(exc)[:450]}"
            raw_row.processed_at = datetime.now(timezone.utc)
            db.commit()
            summary["failed"] += 1
            _bump(platform, "failed")
            continue

        try:
            # Stage 3a: Normalize (in memory, pure, zero DB)
            values = normalize(parsed, raw_row)
            # Stage 3b: Link (in memory, read-only DB lookups)
            linked = link(db, values)
            # Stage 3c: Quality & completeness gate (in memory, pure, zero DB)
            validate_job_values(linked)
            # Stage 4a: Dedup (read-only vacancy match)
            match, match_reason = find_match(db, linked)
            # Stage 4b: Save (one atomic transaction)
            _, outcome, _ = save_in_transaction(db, raw_row, linked, match, match_reason)
            if outcome == "duplicate":
                summary["duplicates"] += 1
                _bump(platform, "duplicates")
            else:
                summary["processed"] += 1
                _bump(platform, "processed")
        except NotAJob as rej:
            db.rollback()
            raw_row.processing_status = "rejected"
            raw_row.rejection_reason = rej.full_reason[:500]
            raw_row.processed_at = datetime.now(timezone.utc)
            db.commit()
            summary["rejected"] += 1
            _bump(platform, "rejected")
        except Exception as exc:
            db.rollback()
            logger.exception("Pipeline failed on raw_scraped_jobs.id=%s: %s", raw_row.id, exc)
            raw_row.processing_status = "failed"
            raw_row.rejection_reason = f"pipeline_error:{str(exc)[:450]}"
            raw_row.processed_at = datetime.now(timezone.utc)
            db.commit()
            summary["failed"] += 1
            _bump(platform, "failed")

    if summary["processed"] > 0:
        publish_admin_event(
            topic="jobs",
            action="published",
            summary=f"{summary['processed']} new or updated job(s) published",
            data={"processed": summary["processed"]},
        )

    return summary
