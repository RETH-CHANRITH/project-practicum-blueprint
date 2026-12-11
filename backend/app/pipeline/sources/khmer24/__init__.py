"""
backend/app/pipeline/sources/khmer24/__init__.py
================================================
Compliant Khmer24 Jobs plug-in (`https://www.khmer24.com/en/jobs`).
Respects `robots.txt` and Cloudflare/anti-bot gates; when blocked, logs the
reason and yields 0 rows while preserving the plug-in in `worker.SOURCES`.
"""

from app.pipeline.sources.khmer24.fetch import fetch
from app.pipeline.sources.khmer24.parse import parse

NAME = "khmer24"
DISPLAY_NAME = "Khmer24"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
