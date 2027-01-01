"""
backend/app/pipeline/sources/aseanworks/__init__.py
===================================================
Asean-Works Cambodia job portal plug-in (`NAME = "aseanworks"`).
Supports optional per-source proxy via `settings.is_proxy_enabled_for("aseanworks")`
while defaulting to direct polite HTTP (`robots.txt` respected).
"""

from app.pipeline.sources.aseanworks.fetch import fetch
from app.pipeline.sources.aseanworks.parse import parse

NAME = "aseanworks"

__all__ = ["NAME", "fetch", "parse"]
