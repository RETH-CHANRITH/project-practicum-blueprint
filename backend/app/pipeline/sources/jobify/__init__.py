"""
backend/app/pipeline/sources/jobify/__init__.py
===============================================
Stage 1 + Stage 2 plug-in for Jobify Cambodia (`https://jobify.works`).
Supports optional per-source proxy via `settings.is_proxy_enabled_for("jobify")`
(direct HTTP by default).
"""

from app.pipeline.sources.jobify.fetch import fetch
from app.pipeline.sources.jobify.parse import parse

NAME = "jobify"
DISPLAY_NAME = "Jobify"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
