"""polish_raw_scraped_jobs_drop_raw_html

Revision ID: k1f2a3b4c5d6
Revises: j0e1f2a3b4c5
Create Date: 2026-12-03 22:36:00.000000

Drops unused `raw_html` column from `raw_scraped_jobs` and backfills `raw_salary`
from linked `job_listings` records so every column in `raw_scraped_jobs` carries
real scraped data with zero dead columns.
"""
from typing import Sequence, Union
from alembic import op

revision: str = "k1f2a3b4c5d6"
down_revision: Union[str, Sequence[str], None] = "j0e1f2a3b4c5"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Drop unused raw_html and backfill raw_salary from linked job_listings."""
    op.execute("ALTER TABLE raw_scraped_jobs DROP COLUMN IF EXISTS raw_html;")
    op.execute(
        """
        UPDATE raw_scraped_jobs r
        SET raw_salary = CASE
            WHEN jl.salary_min IS NOT NULL AND jl.salary_max IS NOT NULL THEN
                (CASE WHEN jl.salary_currency = 'KHR' THEN 'KHR ' ELSE '$' END)
                || TRIM(TO_CHAR(jl.salary_min, 'FM999999990'))
                || ' - '
                || (CASE WHEN jl.salary_currency = 'KHR' THEN 'KHR ' ELSE '$' END)
                || TRIM(TO_CHAR(jl.salary_max, 'FM999999990'))
                || COALESCE(' / ' || NULLIF(jl.salary_period, ''), '')
            WHEN jl.salary_min IS NOT NULL THEN
                (CASE WHEN jl.salary_currency = 'KHR' THEN 'KHR ' ELSE '$' END)
                || TRIM(TO_CHAR(jl.salary_min, 'FM999999990'))
                || COALESCE(' / ' || NULLIF(jl.salary_period, ''), '')
            WHEN jl.salary_max IS NOT NULL THEN
                'Up to '
                || (CASE WHEN jl.salary_currency = 'KHR' THEN 'KHR ' ELSE '$' END)
                || TRIM(TO_CHAR(jl.salary_max, 'FM999999990'))
                || COALESCE(' / ' || NULLIF(jl.salary_period, ''), '')
            WHEN jl.is_negotiable = true THEN 'Negotiable'
            ELSE NULL
        END
        FROM job_listings jl
        WHERE r.processed_job_id = jl.id
          AND r.raw_salary IS NULL
          AND (jl.salary_min IS NOT NULL OR jl.salary_max IS NOT NULL OR jl.is_negotiable = true);
        """
    )


def downgrade() -> None:
    """Restore raw_html column."""
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_html TEXT;")
