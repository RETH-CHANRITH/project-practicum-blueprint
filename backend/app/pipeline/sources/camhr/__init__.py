"""
backend/app/pipeline/sources/camhr/__init__.py
==============================================
Stage 1 + Stage 2 plug-in for CamHR Cambodia (`https://www.camhr.com`).
Supports optional per-source proxy via `settings.is_proxy_enabled_for("camhr")`
(direct HTTP by default).
"""

from app.pipeline.sources.camhr.fetch import fetch
from app.pipeline.sources.camhr.parse import parse

NAME = "camhr"
DISPLAY_NAME = "CamHR"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
