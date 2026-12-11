"""
backend/app/pipeline/sources/web/parse.py
=========================================
Stage 2 (Parse) for generic web job pages: JSON-LD first, CSS selectors second,
via the shared `tools/job_page.py` reader.
"""

from __future__ import annotations

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import ParsedPost
from app.pipeline.tools.job_page import parse_job_page


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from a web `RawScrapedJob`, or raise `NotAJob`."""
    return parse_job_page(raw)
