"""
backend/app/pipeline/sources/jobnet/__init__.py
===============================================
JobNet Cambodia plug-in source (`fetch` + `parse`).
"""

from app.pipeline.sources.jobnet.fetch import fetch
from app.pipeline.sources.jobnet.parse import parse

NAME = "jobnet"
DISPLAY_NAME = "JobNet"

__all__ = ["NAME", "DISPLAY_NAME", "fetch", "parse"]
