"""add_raw_scraped_jobs_staging

Revision ID: i9d0e1f2a3b4
Revises: h8c9d0e1f2a3
Create Date: 2026-12-03 22:00:00.000000

Creates the strict Bronze/Raw staging table `raw_scraped_jobs` with database-level
CHECK invariants enforcing status enum, platform enum, non-empty raw_text,
processed lineage (processed_job_id NOT NULL when processed), and rejection audit
(rejection_reason NOT NULL when rejected or failed).
"""
from typing import Sequence, Union
from alembic import op

revision: str = "i9d0e1f2a3b4"
down_revision: Union[str, Sequence[str], None] = "h8c9d0e1f2a3"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Create strict raw_scraped_jobs staging table with CHECK invariants and indexes."""
    op.execute(
        """
        CREATE TABLE IF NOT EXISTS raw_scraped_jobs (
            id SERIAL PRIMARY KEY,
            source_id INTEGER REFERENCES sources(id) ON DELETE SET NULL,
            source_platform VARCHAR(50) NOT NULL,
            source_name VARCHAR(120) NOT NULL,
            external_id VARCHAR(120),
            source_url TEXT,
            raw_title TEXT,
            raw_company TEXT,
            raw_location TEXT,
            raw_salary TEXT,
            raw_posted_at TEXT,
            raw_deadline TEXT,
            raw_text TEXT NOT NULL,
            raw_html TEXT,
            raw_payload JSONB,
            content_hash VARCHAR(64) NOT NULL UNIQUE,
            processing_status VARCHAR(20) NOT NULL DEFAULT 'pending',
            processed_job_id INTEGER REFERENCES job_listings(id) ON DELETE SET NULL,
            rejection_reason TEXT,
            scraped_at TIMESTAMPTZ NOT NULL DEFAULT now(),
            processed_at TIMESTAMPTZ,
            created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
            updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
            CONSTRAINT ck_raw_scraped_jobs_status
                CHECK (processing_status IN ('pending', 'processed', 'duplicate', 'rejected', 'failed')),
            CONSTRAINT ck_raw_scraped_jobs_platform
                CHECK (source_platform IN ('telegram', 'bongthom', 'linkedin', 'jobnet', 'khmer24', 'cambojob', 'web')),
            CONSTRAINT ck_raw_scraped_jobs_nonempty_text
                CHECK (length(trim(raw_text)) > 0),
            CONSTRAINT ck_raw_scraped_jobs_processed_lineage
                CHECK (processing_status <> 'processed' OR processed_job_id IS NOT NULL),
            CONSTRAINT ck_raw_scraped_jobs_rejection_audit
                CHECK (processing_status NOT IN ('rejected', 'failed') OR rejection_reason IS NOT NULL)
        );
        """
    )
    op.execute("CREATE INDEX IF NOT EXISTS ix_raw_scraped_jobs_source_id ON raw_scraped_jobs (source_id);")
    op.execute("CREATE INDEX IF NOT EXISTS ix_raw_scraped_jobs_source_platform ON raw_scraped_jobs (source_platform);")
    op.execute("CREATE INDEX IF NOT EXISTS ix_raw_scraped_jobs_external_id ON raw_scraped_jobs (external_id);")
    op.execute("CREATE INDEX IF NOT EXISTS ix_raw_scraped_jobs_processing_status ON raw_scraped_jobs (processing_status);")
    op.execute("CREATE INDEX IF NOT EXISTS ix_raw_scraped_jobs_processed_job_id ON raw_scraped_jobs (processed_job_id);")


def downgrade() -> None:
    """Drop raw_scraped_jobs staging table."""
    op.execute("DROP TABLE IF EXISTS raw_scraped_jobs;")
