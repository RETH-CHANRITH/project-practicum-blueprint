"""
backend/app/pipeline/parsed_post.py
===================================
The single in-memory data object returned by every source parser (`parse.py`),
plus the `NotAJob` rejection exception.

Fields hold the post's OWN words — normalization happens in `normalize.py`.
Unknown fields stay `None` (no fake today date, no default Phnom Penh).
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import List, Optional


class NotAJob(Exception):
    """Raised by a source parser or quality gate when a raw post is not a valid job vacancy."""

    def __init__(self, reason: str, detail: Optional[str] = None) -> None:
        self.reason = (reason or "non_job_post").strip()
        self.detail = (detail or "").strip() or None
        super().__init__(self.full_reason)

    @property
    def full_reason(self) -> str:
        if self.detail:
            return f"{self.reason} | {self.detail}"
        return self.reason


@dataclass
class ParsedPost:
    """In-memory parsed post in the source's own words."""
    title: Optional[str] = None        # e.g. "Junior ... (2 positions)"
    company: Optional[str] = None
    salary: Optional[str] = None       # e.g. "$400 - $650 / month"
    location: Optional[str] = None     # e.g. "PP"
    posted: Optional[str] = None       # e.g. "2026-11-20T09:00:00Z"
    deadline: Optional[str] = None     # e.g. "30-Nov-2026"
    contacts: List[str] = field(default_factory=list)
    description: str = ""
    # Optional metadata preserved from the source when explicitly present
    job_type: Optional[str] = None
    work_arrangement: Optional[str] = None
    experience_level: Optional[str] = None
    application_url: Optional[str] = None
    company_url: Optional[str] = None
    company_logo_url: Optional[str] = None
