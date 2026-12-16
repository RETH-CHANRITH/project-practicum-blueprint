"""
Thread-safe & asyncio-safe Real-Time Event Hub for Admin Dashboard SSE (`EP-44`).

Broadcasts lightweight JSON events from any FastAPI sync route, async route,
or background scheduler thread to all connected Admin Dashboard SSE clients
with sub-100ms latency and zero external broker dependency.
"""

from __future__ import annotations

import asyncio
import json
import logging
import threading
from datetime import datetime, timezone
from typing import Any, Dict, Optional, Set, Tuple

logger = logging.getLogger(__name__)


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def _put_nowait_drop_oldest(queue: asyncio.Queue, item: Dict[str, Any]) -> None:
    """Enqueue an event without blocking; drop the oldest unread item if full."""
    try:
        if queue.full():
            try:
                queue.get_nowait()
            except asyncio.QueueEmpty:
                pass
        queue.put_nowait(item)
    except Exception:
        pass


def format_sse(event_name: str, payload: Dict[str, Any], event_id: Optional[int] = None) -> str:
    """Serialize a payload into standard Server-Sent Events wire format."""
    lines = []
    if event_id is not None:
        lines.append(f"id: {event_id}")
    lines.append(f"event: {event_name}")
    lines.append(f"data: {json.dumps(payload, default=str, ensure_ascii=False)}")
    return "\n".join(lines) + "\n\n"


class AdminRealtimeHub:
    """In-process pub/sub hub supporting cross-thread publishing to async SSE streams."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._subscribers: Set[Tuple[asyncio.AbstractEventLoop, asyncio.Queue]] = set()
        self._seq: int = 0

    @property
    def subscriber_count(self) -> int:
        with self._lock:
            return len(self._subscribers)

    def subscribe(self, maxsize: int = 64) -> Tuple[asyncio.AbstractEventLoop, asyncio.Queue]:
        loop = asyncio.get_running_loop()
        queue: asyncio.Queue = asyncio.Queue(maxsize=maxsize)
        entry = (loop, queue)
        with self._lock:
            self._subscribers.add(entry)
        return entry

    def unsubscribe(self, entry: Tuple[asyncio.AbstractEventLoop, asyncio.Queue]) -> None:
        with self._lock:
            self._subscribers.discard(entry)

    def publish(
        self,
        topic: str,
        action: str,
        summary: str = "",
        data: Optional[Dict[str, Any]] = None,
        actor_id: Optional[int] = None,
    ) -> Dict[str, Any]:
        """Publish an event safely from any thread or coroutine."""
        with self._lock:
            self._seq += 1
            seq = self._seq
            subscribers = list(self._subscribers)

        event = {
            "id": seq,
            "topic": topic,
            "action": action,
            "summary": summary,
            "actor_id": actor_id,
            "data": data or {},
            "timestamp": _utc_now_iso(),
        }

        stale = []
        for loop, queue in subscribers:
            try:
                if loop.is_closed():
                    stale.append((loop, queue))
                    continue
                loop.call_soon_threadsafe(_put_nowait_drop_oldest, queue, event)
            except RuntimeError:
                stale.append((loop, queue))
            except Exception as exc:
                logger.debug("SSE publish dispatch skipped: %s", exc)

        if stale:
            with self._lock:
                for entry in stale:
                    self._subscribers.discard(entry)

        return event


realtime_hub = AdminRealtimeHub()


def publish_admin_event(
    topic: str,
    action: str,
    summary: str = "",
    data: Optional[Dict[str, Any]] = None,
    actor_id: Optional[int] = None,
) -> Dict[str, Any]:
    """Convenience helper to broadcast a real-time admin event without ever raising."""
    try:
        return realtime_hub.publish(
            topic=topic,
            action=action,
            summary=summary,
            data=data,
            actor_id=actor_id,
        )
    except Exception as exc:
        logger.debug("publish_admin_event suppressed error: %s", exc)
        return {}
