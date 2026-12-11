"""
backend/app/pipeline/sources/linkedin/__init__.py
=================================================
LinkedIn plug-in. Uses ONLY an approved LinkedIn Partner API or an explicitly
authorized JSON job feed (see `LINKEDIN_*` settings). It does not scrape
LinkedIn web pages: LinkedIn's User Agreement and robots.txt prohibit that.
"""

from app.pipeline.sources.linkedin.fetch import fetch
from app.pipeline.sources.linkedin.parse import parse

NAME = "linkedin"
DISPLAY_NAME = "LinkedIn"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
