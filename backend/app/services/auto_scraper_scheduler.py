"""
backend/app/services/auto_scraper_scheduler.py
==============================================
Persistent, thread-safe Auto-Scraper & Schedule Manager for the Admin Dashboard
(EP-35 GET /admin/scraper-schedule & EP-36 PUT /admin/scraper-schedule).

- Stores schedule config + recent run history in `backend/uploads/scraper_schedule.json`
  (backed by Render's persistent `/uploads` disk; zero schema migrations needed).
- Runs a lightweight background timer thread when `enabled=True`, invoking the
  exact shared 4-stage pipeline (`run_scrape`) without overlapping runs.
- Also records manual scrapes triggered via `POST /admin/scrape` so the admin sees
  one unified real-time run timeline.
"""

from __future__ import annotations

import json
import logging
import os
import re
import threading
import urllib.parse
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional

from sqlalchemy import func
from sqlalchemy.orm import Session

from app.models.models import JobListing, RawScrapedJob

logger = logging.getLogger("app.auto_scraper_scheduler")

_DEFAULT_STATE_FILE = Path(__file__).resolve().parents[2] / "uploads" / "scraper_schedule.json"

AVAILABLE_SOURCE_CATALOG: List[Dict[str, Any]] = [
    {"key": "telegram", "label": "Telegram Channels", "category": "Messaging", "supports_auto": True},
    {"key": "bongthom", "label": "BongThom", "category": "Job Portal", "supports_auto": True},
    {"key": "camhr", "label": "CamHR", "category": "Job Portal", "supports_auto": True},
    {"key": "jobnet", "label": "JobNet Cambodia", "category": "Job Portal", "supports_auto": True},
    {"key": "jobify", "label": "Jobify", "category": "Tech Board", "supports_auto": True},
    {"key": "cambojob", "label": "CamboJob", "category": "Job Portal", "supports_auto": True},
    {"key": "aseanworks", "label": "Asean-Works", "category": "Job Portal", "supports_auto": True},
    {"key": "reliefweb", "label": "ReliefWeb", "category": "NGO / Dev", "supports_auto": True},
    {"key": "linkedin", "label": "LinkedIn Feed", "category": "Professional", "supports_auto": True},
    {"key": "web", "label": "Custom Web URLs", "category": "Public Web", "supports_auto": True},
]

_VALID_SOURCE_KEYS = {item["key"] for item in AVAILABLE_SOURCE_CATALOG}
_DEFAULT_SELECTED_SOURCES = ["telegram", "bongthom", "camhr", "jobnet", "jobify", "cambojob", "aseanworks", "reliefweb", "linkedin"]


def cron_from_interval(interval_minutes: int) -> str:
    """Convert an interval in minutes into a standard 5-field cron expression."""
    mins = max(5, min(1440, int(interval_minutes)))
    if mins < 60:
        return f"*/{mins} * * * *"
    if mins == 60:
        return "0 * * * *"
    if mins == 1440:
        return "0 0 * * *"
    if mins % 60 == 0:
        hours = mins // 60
        return f"0 */{hours} * * *"
    return f"*/{mins} * * * *"


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


def _to_iso(dt: Optional[datetime]) -> Optional[str]:
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.isoformat()


def _parse_iso(val: Optional[str]) -> Optional[datetime]:
    if not val:
        return None
    try:
        dt = datetime.fromisoformat(str(val).replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except ValueError:
        return None


def _canonical_source_key(source_name: str) -> str:
    low = (source_name or "").strip().lower()
    if low.startswith("@") or "telegram" in low:
        return "telegram"
    if "bongthom" in low:
        return "bongthom"
    if "camhr" in low:
        return "camhr"
    if "jobnet" in low:
        return "jobnet"
    if "jobify" in low:
        return "jobify"
    if "cambojob" in low:
        return "cambojob"
    if "asean" in low:
        return "aseanworks"
    if "reliefweb" in low:
        return "reliefweb"
    if "linkedin" in low:
        return "linkedin"
    return "web"


class AutoScraperScheduler:
    """Thread-safe persistent auto-scraper scheduler."""

    def __init__(self, state_file: Optional[Path] = None) -> None:
        env_path = os.getenv("SCRAPER_SCHEDULE_FILE")
        self._state_file = Path(env_path) if env_path else (state_file or _DEFAULT_STATE_FILE)
        self._lock = threading.RLock()
        self._run_lock = threading.Lock()
        self._wake_event = threading.Event()
        self._stop_event = threading.Event()
        self._thread: Optional[threading.Thread] = None
        self._is_running_cycle = False

        self._config: Dict[str, Any] = {
            "enabled": False,
            "interval_minutes": 120,
            "selected_sources": list(_DEFAULT_SELECTED_SOURCES),
            "custom_sources": [],
            "process_immediately": True,
            "last_run_at": None,
            "next_run_at": None,
            "last_run_summary": None,
            "total_runs": 0,
            "run_history": [],
        }
        self._load_state()

    def _valid_keys_locked(self) -> set:
        custom_keys = {str(c.get("key") or "").strip().lower() for c in (self._config.get("custom_sources") or []) if c.get("key")}
        return _VALID_SOURCE_KEYS | custom_keys

    def _load_state(self) -> None:
        try:
            if self._state_file.is_file():
                raw = json.loads(self._state_file.read_text(encoding="utf-8"))
                if isinstance(raw, dict):
                    self._config["enabled"] = bool(raw.get("enabled", False))
                    interval = int(raw.get("interval_minutes", 120))
                    self._config["interval_minutes"] = max(5, min(1440, interval))
                    customs = raw.get("custom_sources")
                    self._config["custom_sources"] = [c for c in customs if isinstance(c, dict) and c.get("key")] if isinstance(customs, list) else []
                    valid_keys = self._valid_keys_locked()
                    srcs = [s for s in (raw.get("selected_sources") or []) if str(s).lower() in valid_keys]
                    self._config["selected_sources"] = srcs or list(_DEFAULT_SELECTED_SOURCES)
                    self._config["process_immediately"] = bool(raw.get("process_immediately", True))
                    self._config["last_run_at"] = raw.get("last_run_at")
                    self._config["next_run_at"] = raw.get("next_run_at")
                    self._config["last_run_summary"] = raw.get("last_run_summary")
                    self._config["total_runs"] = int(raw.get("total_runs", 0))
                    hist = raw.get("run_history")
                    self._config["run_history"] = hist[:20] if isinstance(hist, list) else []
        except Exception as exc:
            logger.warning("Could not load scraper schedule state (%s); using defaults.", exc)

    def _save_state(self) -> None:
        try:
            self._state_file.parent.mkdir(parents=True, exist_ok=True)
            tmp = self._state_file.with_suffix(".tmp")
            tmp.write_text(json.dumps(self._config, indent=2), encoding="utf-8")
            tmp.replace(self._state_file)
        except Exception as exc:
            logger.warning("Could not persist scraper schedule state: %s", exc)

    def start(self) -> None:
        """Start the lightweight background scheduler daemon thread."""
        with self._lock:
            if self._thread is not None and self._thread.is_alive():
                return
            self._stop_event.clear()
            if self._config["enabled"] and not self._config.get("next_run_at"):
                self._config["next_run_at"] = _to_iso(
                    _utc_now() + timedelta(minutes=self._config["interval_minutes"])
                )
                self._save_state()
            self._thread = threading.Thread(
                target=self._loop,
                name="auto-scraper-scheduler",
                daemon=True,
            )
            self._thread.start()

    def stop(self) -> None:
        """Gracefully stop the scheduler thread on app shutdown."""
        self._stop_event.set()
        self._wake_event.set()

    def _loop(self) -> None:
        while not self._stop_event.is_set():
            self._wake_event.clear()
            with self._lock:
                enabled = bool(self._config["enabled"])
                interval_mins = int(self._config["interval_minutes"])
                next_dt = _parse_iso(self._config.get("next_run_at"))

            if not enabled:
                self._wake_event.wait(timeout=30.0)
                continue

            now = _utc_now()
            if next_dt is None:
                next_dt = now + timedelta(minutes=interval_mins)
                with self._lock:
                    self._config["next_run_at"] = _to_iso(next_dt)
                    self._save_state()

            wait_seconds = (next_dt - now).total_seconds()
            if wait_seconds > 0:
                self._wake_event.wait(timeout=min(wait_seconds, 30.0))
                continue

            # Scheduled time reached -> execute one full cycle
            self.run_scheduled_cycle(trigger="auto")

    def run_scheduled_cycle(self, trigger: str = "auto") -> Optional[Dict[str, Any]]:
        """Execute selected sources sequentially via `run_scrape` in a fresh DB session."""
        if not self._run_lock.acquire(blocking=False):
            return None

        started_at = _utc_now()
        with self._lock:
            self._is_running_cycle = True
            selected = list(self._config["selected_sources"]) or list(_DEFAULT_SELECTED_SOURCES)
            process_now = bool(self._config["process_immediately"])

        from app.services.realtime_events import publish_admin_event
        publish_admin_event(
            topic="schedule",
            action="cycle_started",
            summary=f"Auto-scraper started ({len(selected)} sources)",
            data={"trigger": trigger, "sources": selected},
        )

        staged_total = 0
        processed_total = 0
        dup_total = 0
        rejected_total = 0
        errors: List[str] = []

        try:
            from app.core.database import SessionLocal
            from app.services.scrape_service import run_scrape

            with SessionLocal() as db:
                for src in selected:
                    try:
                        res = run_scrape(db, src, process_immediately=process_now)
                        conn = res.get("connect") or {}
                        proc = res.get("process") or {}
                        staged_total += int(conn.get("total_staged_pending", 0))
                        processed_total += int(proc.get("processed", 0))
                        dup_total += int(proc.get("duplicates", 0))
                        rejected_total += int(proc.get("rejected", 0))
                        for sr in conn.get("sources", []):
                            if sr.get("error"):
                                errors.append(f"{sr['source']}: {sr['error']}")
                    except Exception as exc:
                        errors.append(f"{src}: {exc}")
        except Exception as exc:
            errors.append(str(exc))
        finally:
            finished_at = _utc_now()
            status_str = "success" if not errors else ("partial" if processed_total > 0 or staged_total > 0 else "failed")
            summary = (
                f"{len(selected)} sources: {staged_total} staged, +{processed_total} new, "
                f"{dup_total} dup, {rejected_total} rejected"
            )
            if errors:
                summary += f" ({len(errors)} warnings)"

            entry = {
                "started_at": _to_iso(started_at),
                "finished_at": _to_iso(finished_at),
                "trigger": trigger,
                "sources": selected,
                "staged": staged_total,
                "processed": processed_total,
                "duplicates": dup_total,
                "rejected": rejected_total,
                "status": status_str,
                "message": summary,
            }

            with self._lock:
                self._is_running_cycle = False
                self._config["last_run_at"] = _to_iso(finished_at)
                self._config["last_run_summary"] = summary
                self._config["total_runs"] = int(self._config.get("total_runs", 0)) + 1
                self._config["run_history"] = [entry] + list(self._config.get("run_history") or [])[:19]
                if self._config["enabled"]:
                    self._config["next_run_at"] = _to_iso(
                        finished_at + timedelta(minutes=int(self._config["interval_minutes"]))
                    )
                else:
                    self._config["next_run_at"] = None
                self._save_state()

            self._run_lock.release()
            publish_admin_event(
                topic="schedule",
                action="cycle_completed",
                summary=f"Auto-scraper finished: {summary}",
                data={
                    "trigger": trigger,
                    "processed": processed_total,
                    "duplicates": dup_total,
                    "rejected": rejected_total,
                    "status": status_str,
                },
            )
            return entry

    def record_manual_run(
        self,
        *,
        sources: List[str],
        staged: int,
        processed: int,
        duplicates: int,
        rejected: int,
        status: str,
        message: str,
    ) -> None:
        """Record a manual `POST /admin/scrape` run in the unified timeline."""
        now_iso = _to_iso(_utc_now())
        entry = {
            "started_at": now_iso,
            "finished_at": now_iso,
            "trigger": "manual",
            "sources": sources,
            "staged": int(staged),
            "processed": int(processed),
            "duplicates": int(duplicates),
            "rejected": int(rejected),
            "status": status,
            "message": message,
        }
        with self._lock:
            self._config["last_run_at"] = now_iso
            self._config["last_run_summary"] = message
            self._config["total_runs"] = int(self._config.get("total_runs", 0)) + 1
            self._config["run_history"] = [entry] + list(self._config.get("run_history") or [])[:19]
            self._save_state()

    def register_custom_source(self, raw_source: str) -> Optional[Dict[str, Any]]:
        """Auto-save a custom Telegram channel or website URL triggered via EP-13 into the schedule."""
        src = (raw_source or "").strip()
        if not src:
            return None
        low = src.lower()
        if low in _VALID_SOURCE_KEYS or low == "all":
            return None

        entry: Optional[Dict[str, Any]] = None
        # Case 1: Telegram channel (@handle or https://t.me/handle)
        tg_match = re.search(r"t\.me/(?:s/)?([A-Za-z0-9_]{3,})", src, re.IGNORECASE)
        if src.startswith("@") or tg_match:
            handle = tg_match.group(1) if tg_match else src.lstrip("@").split("/")[0].strip()
            if handle:
                key = f"@{handle.lower()}"
                entry = {
                    "key": key,
                    "label": f"@{handle}",
                    "category": "Telegram Channel",
                    "logo_url": "assets/telegram.svg",
                }
        # Case 2: Public job-site URL (https://...)
        elif low.startswith("http://") or low.startswith("https://"):
            parsed = urllib.parse.urlparse(src)
            host = (parsed.hostname or "").replace("www.", "").strip()
            if host:
                entry = {
                    "key": src,
                    "label": host,
                    "category": "Custom Website",
                    "logo_url": f"https://www.google.com/s2/favicons?domain={urllib.parse.quote(host)}&sz=128",
                }

        if not entry:
            return None

        with self._lock:
            customs = list(self._config.get("custom_sources") or [])
            key_low = entry["key"].lower()
            if not any(str(c.get("key") or "").lower() == key_low for c in customs):
                customs.append(entry)
                self._config["custom_sources"] = customs
            selected = list(self._config.get("selected_sources") or [])
            if not any(str(s).lower() == key_low for s in selected):
                selected.append(entry["key"])
                self._config["selected_sources"] = selected
            self._save_state()
        return entry

    def remove_custom_source(self, key: str) -> bool:
        """Permanently remove a custom-added source from `custom_sources` and `selected_sources`."""
        target = (key or "").strip().lower()
        if not target or target in _VALID_SOURCE_KEYS:
            return False
        with self._lock:
            customs = list(self._config.get("custom_sources") or [])
            next_customs = [c for c in customs if str(c.get("key") or "").strip().lower() != target]
            if len(next_customs) == len(customs):
                return False
            self._config["custom_sources"] = next_customs
            selected = [s for s in (self._config.get("selected_sources") or []) if str(s).strip().lower() != target]
            self._config["selected_sources"] = selected or list(_DEFAULT_SELECTED_SOURCES)
            self._save_state()
        self._wake_event.set()
        return True

    def update_schedule(
        self,
        *,
        enabled: Optional[bool] = None,
        interval_minutes: Optional[int] = None,
        selected_sources: Optional[List[str]] = None,
        process_immediately: Optional[bool] = None,
    ) -> None:
        """Update schedule settings, persist immediately, and reschedule the timer."""
        with self._lock:
            valid_keys = self._valid_keys_locked()
            if enabled is not None:
                self._config["enabled"] = bool(enabled)
            if interval_minutes is not None:
                self._config["interval_minutes"] = max(5, min(1440, int(interval_minutes)))
            if selected_sources is not None:
                cleaned = [s.strip() for s in selected_sources if s and s.strip().lower() in valid_keys]
                if cleaned:
                    # Preserve order without case-insensitive duplicates
                    seen_low = set()
                    deduped = []
                    for item in cleaned:
                        il = item.lower()
                        if il not in seen_low:
                            seen_low.add(il)
                            deduped.append(item if il not in _VALID_SOURCE_KEYS else il)
                    self._config["selected_sources"] = deduped
            if process_immediately is not None:
                self._config["process_immediately"] = bool(process_immediately)

            if self._config["enabled"]:
                self._config["next_run_at"] = _to_iso(
                    _utc_now() + timedelta(minutes=int(self._config["interval_minutes"]))
                )
            else:
                self._config["next_run_at"] = None

            self._save_state()
        self._wake_event.set()

    def get_snapshot(self, db: Session) -> Dict[str, Any]:
        """Build the live EP-35 payload combining persisted schedule state + live DB metrics."""
        # Count active jobs per canonical source key
        counts: Dict[str, int] = {item["key"]: 0 for item in AVAILABLE_SOURCE_CATALOG}
        rows = (
            db.query(JobListing.source, func.count(JobListing.id))
            .filter(JobListing.is_active == True)  # noqa: E712
            .group_by(JobListing.source)
            .all()
        )
        for src_name, cnt in rows:
            key = _canonical_source_key(src_name)
            if key in counts:
                counts[key] += int(cnt)

        # Fallback last_run_at from DB if no scheduler run logged yet
        db_last_scraped = db.query(func.max(RawScrapedJob.scraped_at)).scalar() or db.query(
            func.max(JobListing.scraped_at)
        ).scalar()

        with self._lock:
            enabled = bool(self._config["enabled"])
            interval_minutes = int(self._config["interval_minutes"])
            selected_sources = list(self._config["selected_sources"])
            custom_sources = list(self._config.get("custom_sources") or [])
            process_immediately = bool(self._config["process_immediately"])
            last_run_at = self._config.get("last_run_at") or _to_iso(db_last_scraped)
            next_run_at = self._config.get("next_run_at") if enabled else None
            last_run_summary = self._config.get("last_run_summary")
            total_runs = int(self._config.get("total_runs", 0))
            run_history = list(self._config.get("run_history") or [])
            is_running = self._is_running_cycle

        status_label = "running" if is_running else ("scheduled" if enabled else "paused")
        selected_lower = {str(s).lower() for s in selected_sources}

        available = [
            {
                "key": item["key"],
                "label": item["label"],
                "category": item["category"],
                "supports_auto": item["supports_auto"],
                "total_jobs": counts.get(item["key"], 0),
                "selected": item["key"] in selected_lower,
                "logo_url": None,
                "is_custom": False,
            }
            for item in AVAILABLE_SOURCE_CATALOG
        ]
        for cust in custom_sources:
            ckey = str(cust.get("key") or "").strip()
            if not ckey:
                continue
            clabel = str(cust.get("label") or ckey)
            cust_count = (
                db.query(JobListing)
                .filter(
                    JobListing.is_active == True,  # noqa: E712
                    (JobListing.source == clabel) | (JobListing.source_url.ilike(f"%{clabel.lstrip('@')}%")),
                )
                .count()
            )
            available.append(
                {
                    "key": ckey,
                    "label": clabel,
                    "category": str(cust.get("category") or "Custom Source"),
                    "supports_auto": True,
                    "total_jobs": int(cust_count),
                    "selected": ckey.lower() in selected_lower,
                    "logo_url": cust.get("logo_url"),
                    "is_custom": True,
                }
            )

        return {
            "enabled": enabled,
            "interval_minutes": interval_minutes,
            "cron_expression": cron_from_interval(interval_minutes),
            "render_cron_schedule": "0 */2 * * *",
            "status": status_label,
            "process_immediately": process_immediately,
            "selected_sources": selected_sources,
            "available_sources": available,
            "last_run_at": last_run_at,
            "next_run_at": next_run_at,
            "last_run_summary": last_run_summary,
            "total_runs": total_runs,
            "run_history": run_history,
        }


auto_scraper_scheduler = AutoScraperScheduler()
