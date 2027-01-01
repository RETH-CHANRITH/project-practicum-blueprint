"""
backend/app/core/raw_constants.py
=================================
Database CHECK constants and deterministic content-hash helper for
`raw_scraped_jobs`. Kept in `app/core/` so `app/pipeline/tools/` remains
strictly source-agnostic (Rule 2).
"""

from __future__ import annotations

import hashlib
from typing import Optional

ALLOWED_PLATFORMS = frozenset({
    "telegram",
    "bongthom",
    "linkedin",
    "jobnet",
    "khmer24",
    "cambojob",
    "camhr",
    "jobify",
    "reliefweb",
    "aseanworks",
    "web",
})

ALLOWED_STATUSES = frozenset({
    "pending",
    "processed",
    "duplicate",
    "rejected",
    "failed",
})


def normalize_source_platform(raw_platform: Optional[str]) -> str:
    """Map a source label (e.g. 'BongThom.com', 'LinkedIn') to the DB platform value."""
    val = (raw_platform or "").strip().lower()
    if val in ALLOWED_PLATFORMS:
        return val
    for name in (
        "telegram",
        "bongthom",
        "linkedin",
        "jobnet",
        "khmer24",
        "cambojob",
        "camhr",
        "jobify",
        "reliefweb",
        "aseanworks",
    ):
        if name in val:
            return name
    if "asean" in val:
        return "aseanworks"
    return "web"


def compute_raw_content_hash(
    source_platform: str,
    external_id: Optional[str],
    source_url: Optional[str],
    raw_text: str,
) -> str:
    """Deterministic SHA-256 fingerprint for idempotent raw rows."""
    platform = normalize_source_platform(source_platform)
    identity = (external_id or "").strip() or (source_url or "").strip()
    body = (raw_text or "").strip()
    material = f"{platform}|{identity}|{body}"
    return hashlib.sha256(material.encode("utf-8")).hexdigest()
