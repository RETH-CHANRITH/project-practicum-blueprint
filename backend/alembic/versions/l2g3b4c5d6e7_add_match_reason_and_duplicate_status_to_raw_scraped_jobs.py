"""add_match_reason_and_duplicate_status_to_raw_scraped_jobs

Revision ID: l2g3b4c5d6e7
Revises: k1f2a3b4c5d6
Create Date: 2026-12-05 14:05:00.000000

Adds `match_reason` column to `raw_scraped_jobs` and expands
`processing_status` CHECK constraint to include `'duplicate'` so cross-source
duplicates stay recorded in `raw_scraped_jobs` pointing to the single canonical
`job_listings` row (no duplicate rows in `job_listings`).
"""
from typing import Sequence, Union

from alembic import op

revision: str = "l2g3b4c5d6e7"
down_revision: Union[str, Sequence[str], None] = "k1f2a3b4c5d6"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.execute("""
        ALTER TABLE raw_scraped_jobs
            ADD COLUMN IF NOT EXISTS match_reason VARCHAR(100);

        ALTER TABLE raw_scraped_jobs
            DROP CONSTRAINT IF EXISTS ck_raw_scraped_jobs_status;
        ALTER TABLE raw_scraped_jobs
            ADD CONSTRAINT ck_raw_scraped_jobs_status
            CHECK (processing_status IN ('pending', 'processed', 'duplicate', 'rejected', 'failed'));

        ALTER TABLE raw_scraped_jobs
            DROP CONSTRAINT IF EXISTS ck_raw_scraped_jobs_processed_lineage;
        ALTER TABLE raw_scraped_jobs
            ADD CONSTRAINT ck_raw_scraped_jobs_processed_lineage
            CHECK (processing_status NOT IN ('processed', 'duplicate') OR processed_job_id IS NOT NULL);
    """)


def downgrade() -> None:
    op.execute("""
        UPDATE raw_scraped_jobs
        SET processing_status = 'processed'
        WHERE processing_status = 'duplicate';

        ALTER TABLE raw_scraped_jobs
            DROP CONSTRAINT IF EXISTS ck_raw_scraped_jobs_processed_lineage;
        ALTER TABLE raw_scraped_jobs
            ADD CONSTRAINT ck_raw_scraped_jobs_processed_lineage
            CHECK (processing_status <> 'processed' OR processed_job_id IS NOT NULL);

        ALTER TABLE raw_scraped_jobs
            DROP CONSTRAINT IF EXISTS ck_raw_scraped_jobs_status;
        ALTER TABLE raw_scraped_jobs
            ADD CONSTRAINT ck_raw_scraped_jobs_status
            CHECK (processing_status IN ('pending', 'processed', 'rejected', 'failed'));

        ALTER TABLE raw_scraped_jobs
            DROP COLUMN IF EXISTS match_reason;
    """)
