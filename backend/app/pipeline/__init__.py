"""
backend/app/pipeline/__init__.py
================================
Shared 4-stage re-runnable job ingestion pipeline:
  1. Connect           (per source: app/sources/<name>/fetch.py)
  2. Parse             (per source: app/sources/<name>/parse.py -> ParsedPost)
  3. Normalize & link  (shared, in-memory only -> NormalizedJob)
  4. Dedup & save      (shared, single atomic transaction -> job_listings + raw_scraped_jobs)
"""
