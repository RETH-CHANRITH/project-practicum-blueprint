"""
backend/app/api/events.py
=========================
EP-46: Candidate Real-Time Server-Sent Events (`GET /api/v1/events/stream`)

Delivers instant `<100ms` push notifications to connected Flutter mobile clients
whenever new active job listings are published (whether from the in-process
auto-scraper, admin actions, or an external Render cron worker via lightweight
`MAX(job_listings.id)` change detection).

Security & resource guarantees:
  - Requires a valid candidate or admin JWT (`Authorization: Bearer <token>` or `?token=`).
  - Filters strictly to public job-publication topics (`jobs`, `scraper`, `pipeline`) —
    admin-only topics (`users`, `raw_queue`, `schedule`, `skills`) are NEVER leaked.
  - Uses a short-lived DB session solely for initial auth & lightweight watermark
    checks so open SSE connections hold ZERO persistent PostgreSQL pool slots.
"""

from __future__ import annotations

import asyncio
import logging
from typing import Optional

from fastapi import APIRouter, HTTPException, Query, Request, status
from fastapi.responses import StreamingResponse
from jose import JWTError, jwt
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.database import get_db
from app.models.models import JobListing, User
from app.services.realtime_events import format_sse, realtime_hub

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/events", tags=["Real-Time Events"])

# Only job-availability topics are exposed to candidates (never admin-only topics).
_CANDIDATE_PUBLIC_TOPICS = frozenset({"jobs", "scraper", "pipeline"})


def _extract_bearer_or_query_token(request: Request, token: Optional[str]) -> str:
    raw = (token or "").strip()
    if not raw:
        auth_header = request.headers.get("authorization", "")
        if auth_header.lower().startswith("bearer "):
            raw = auth_header[7:].strip()
    if not raw:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "error": {
                    "code": "UNAUTHORIZED",
                    "message": "Authentication required for real-time event stream",
                }
            },
        )
    return raw


def _authenticate_candidate_sse(request: Request, token: Optional[str], db: Session) -> User:
    raw = _extract_bearer_or_query_token(request, token)
    try:
        payload = jwt.decode(raw, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except JWTError:
        payload = None
    if not payload or "sub" not in payload:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "error": {
                    "code": "INVALID_TOKEN",
                    "message": "Invalid or expired authentication token",
                }
            },
        )
    try:
        user_id = int(payload["sub"])
    except (TypeError, ValueError):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "error": {
                    "code": "INVALID_TOKEN",
                    "message": "Invalid token subject",
                }
            },
        )
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "error": {
                    "code": "UNAUTHORIZED",
                    "message": "Authenticated user not found",
                }
            },
        )
    return user


def _query_latest_active_job_id(request: Request) -> int:
    """Short-lived indexed PK lookup for detecting jobs added by external cron workers."""
    db_dep = request.app.dependency_overrides.get(get_db, get_db)
    db_gen = db_dep()
    db = next(db_gen)
    try:
        latest = (
            db.query(func.max(JobListing.id))
            .filter(JobListing.is_active.is_(True))
            .scalar()
        )
        return int(latest or 0)
    except Exception:
        return 0
    finally:
        try:
            next(db_gen)
        except StopIteration:
            pass
        except Exception:
            try:
                db.close()
            except Exception:
                pass


@router.get("/stream")
async def stream_candidate_events(
    request: Request,
    token: Optional[str] = Query(None),
    once: bool = Query(False),
    max_events: Optional[int] = Query(None, ge=1, le=50),
):
    """
    EP-46: Real-time Server-Sent Events (`text/event-stream`) stream for mobile candidates.
    Emits `connected`, periodic `heartbeat`, and `jobs_updated` events whenever new jobs
    are published in-process or by the external Render scraper cron.
    """
    db_dep = request.app.dependency_overrides.get(get_db, get_db)
    db_gen = db_dep()
    db = next(db_gen)
    try:
        user = _authenticate_candidate_sse(request, token, db)
        user_id = user.id
        initial_max_id = (
            db.query(func.max(JobListing.id))
            .filter(JobListing.is_active.is_(True))
            .scalar()
        )
        last_seen_job_id = int(initial_max_id or 0)
    finally:
        try:
            next(db_gen)
        except StopIteration:
            pass
        except Exception:
            try:
                db.close()
            except Exception:
                pass

    async def event_generator():
        nonlocal last_seen_job_id
        sub = realtime_hub.subscribe()
        _, queue = sub
        emitted = 0
        try:
            yield format_sse(
                "connected",
                {
                    "type": "connected",
                    "user_id": user_id,
                    "latest_job_id": last_seen_job_id,
                },
            )
            emitted += 1
            if once or (max_events is not None and emitted >= max_events):
                return

            while True:
                if await request.is_disconnected():
                    break
                try:
                    event = await asyncio.wait_for(queue.get(), timeout=25.0)
                    topic = str(event.get("topic") or "").lower()
                    if topic not in _CANDIDATE_PUBLIC_TOPICS:
                        continue
                    yield format_sse(
                        "jobs_updated",
                        {
                            "type": "jobs_updated",
                            "topic": topic,
                            "action": event.get("action") or "updated",
                            "summary": event.get("summary") or "New jobs available",
                            "timestamp": event.get("timestamp"),
                        },
                        event_id=event.get("id"),
                    )
                    # Advance watermark so the 25s external-cron check doesn't
                    # emit a duplicate jobs_updated for this same in-process batch.
                    latest_after = await asyncio.to_thread(
                        _query_latest_active_job_id, request
                    )
                    if latest_after > last_seen_job_id:
                        last_seen_job_id = latest_after
                    emitted += 1
                    if max_events is not None and emitted >= max_events:
                        return
                except asyncio.TimeoutError:
                    # Lightweight cross-process check so jobs published by external
                    # Render Cron workers also notify connected mobile clients.
                    latest_id = await asyncio.to_thread(
                        _query_latest_active_job_id, request
                    )
                    if latest_id > last_seen_job_id:
                        last_seen_job_id = latest_id
                        yield format_sse(
                            "jobs_updated",
                            {
                                "type": "jobs_updated",
                                "topic": "jobs",
                                "action": "published",
                                "latest_job_id": latest_id,
                                "summary": "New matching vacancies published",
                            },
                        )
                    else:
                        yield format_sse(
                            "heartbeat",
                            {
                                "type": "heartbeat",
                                "latest_job_id": last_seen_job_id,
                            },
                        )
                    emitted += 1
                    if max_events is not None and emitted >= max_events:
                        return
        except asyncio.CancelledError:
            pass
        finally:
            realtime_hub.unsubscribe(sub)

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache, no-transform",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )
