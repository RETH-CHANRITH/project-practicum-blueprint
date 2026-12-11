"""
backend/app/pipeline/sources/web/__init__.py
============================================
Generic public job-website plug-in. Any site whose job pages are standard HTML
(ideally with schema.org JSON-LD) can be added by listing its URLs in the
`WEB_SOURCE_URLS` setting or passing them from the admin scrape endpoint.
"""

from app.pipeline.sources.web.fetch import fetch
from app.pipeline.sources.web.parse import parse

NAME = "web"
DISPLAY_NAME = "Web"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
