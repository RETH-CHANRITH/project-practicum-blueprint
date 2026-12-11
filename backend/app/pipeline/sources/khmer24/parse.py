"""
backend/app/pipeline/sources/khmer24/parse.py
=============================================
Stage 2 (Parse) for Khmer24 raw posts: delegates to the shared HTML / JSON-LD
page reader (`tools/job_page.py`), returning an in-memory `ParsedPost` or
raising `NotAJob`.
"""

from __future__ import annotations

from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import ParsedPost
from app.pipeline.tools.job_page import parse_job_page


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Extract raw fields from a Khmer24 `RawScrapedJob`, or raise `NotAJob`."""
    return parse_job_page(raw)
