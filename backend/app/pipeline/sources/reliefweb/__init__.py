"""
backend/app/pipeline/sources/reliefweb/__init__.py
==================================================
Stage 1 + Stage 2 plug-in for ReliefWeb Cambodia Jobs (official UN OCHA RSS).
Supports optional per-source proxy via `settings.is_proxy_enabled_for("reliefweb")`
(direct HTTP by default).
"""

from app.pipeline.sources.reliefweb.fetch import fetch
from app.pipeline.sources.reliefweb.parse import parse

NAME = "reliefweb"
DISPLAY_NAME = "ReliefWeb"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
