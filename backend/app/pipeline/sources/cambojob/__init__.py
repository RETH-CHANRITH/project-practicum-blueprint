"""
backend/app/pipeline/sources/cambojob/__init__.py
=================================================
Stage 1 + Stage 2 plug-in for CamboJob Cambodia (`https://www.cambojob.com`).
Respects `robots.txt` and polite rate limits, supports optional per-source proxy
via `settings.is_proxy_enabled_for("cambojob")` (direct HTTP by default).
"""

from app.pipeline.sources.cambojob.fetch import fetch
from app.pipeline.sources.cambojob.parse import parse

NAME = "cambojob"
DISPLAY_NAME = "CamboJob"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
