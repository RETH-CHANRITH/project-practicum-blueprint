"""consolidate_raw_scraped_jobs_drop_legacy

Revision ID: j0e1f2a3b4c5
Revises: i9d0e1f2a3b4
Create Date: 2026-12-03 22:18:00.000000

Expands `raw_scraped_jobs` with the full set of raw scraped fields across all
platforms (Telegram, BongThom, LinkedIn, JobNet, Khmer24, Web), migrates any
remaining raw metadata from legacy `telegram_jobs` and `web_jobs`, and drops
those two redundant per-source tables so PostgreSQL has ONE unified raw staging
table (`raw_scraped_jobs`) feeding ONE clean table (`job_listings`).
"""
from typing import Sequence, Union
from alembic import op

revision: str = "j0e1f2a3b4c5"
down_revision: Union[str, Sequence[str], None] = "i9d0e1f2a3b4"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Add full raw fields to raw_scraped_jobs, backfill from legacy tables, and drop legacy tables."""
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_company_url TEXT;")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_company_logo_url TEXT;")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_application_url TEXT;")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_email VARCHAR(255);")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_phone VARCHAR(100);")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_telegram VARCHAR(100);")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_job_type VARCHAR(80);")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_work_arrangement VARCHAR(80);")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_experience_level VARCHAR(80);")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_openings VARCHAR(40);")
    op.execute("ALTER TABLE raw_scraped_jobs ADD COLUMN IF NOT EXISTS raw_language VARCHAR(30);")
    op.execute(
        "ALTER TABLE raw_scraped_jobs "
        "ADD COLUMN IF NOT EXISTS last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now();"
    )

    # Backfill full fields from legacy telegram_jobs before dropping
    op.execute(
        """
        DO $$
        BEGIN
            IF EXISTS (
                SELECT 1 FROM information_schema.tables
                WHERE table_schema = 'public' AND table_name = 'telegram_jobs'
            ) THEN
                UPDATE raw_scraped_jobs r
                SET
                    raw_application_url = COALESCE(r.raw_application_url, t.application_url),
                    raw_email = COALESCE(r.raw_email, t.apply_email),
                    raw_phone = COALESCE(r.raw_phone, t.apply_phone),
                    raw_telegram = COALESCE(r.raw_telegram, t.apply_telegram),
                    raw_job_type = COALESCE(r.raw_job_type, t.job_type),
                    raw_work_arrangement = COALESCE(r.raw_work_arrangement, t.work_arrangement),
                    raw_experience_level = COALESCE(r.raw_experience_level, t.experience_level),
                    raw_language = COALESCE(r.raw_language, t.language),
                    last_seen_at = COALESCE(t.last_seen_at, r.scraped_at, now())
                FROM telegram_jobs t
                WHERE r.raw_payload->>'origin_table' = 'telegram_jobs'
                  AND (r.raw_payload->>'origin_id')::int = t.id;
            END IF;
        END $$;
        """
    )

    # Backfill full fields from legacy web_jobs before dropping
    op.execute(
        """
        DO $$
        BEGIN
            IF EXISTS (
                SELECT 1 FROM information_schema.tables
                WHERE table_schema = 'public' AND table_name = 'web_jobs'
            ) THEN
                UPDATE raw_scraped_jobs r
                SET
                    raw_company_url = COALESCE(r.raw_company_url, w.company_url),
                    raw_company_logo_url = COALESCE(r.raw_company_logo_url, w.company_logo_url),
                    raw_application_url = COALESCE(r.raw_application_url, w.application_url),
                    raw_job_type = COALESCE(r.raw_job_type, w.job_type),
                    raw_work_arrangement = COALESCE(r.raw_work_arrangement, w.work_arrangement),
                    raw_experience_level = COALESCE(r.raw_experience_level, w.experience_level),
                    raw_openings = COALESCE(r.raw_openings, w.openings::text),
                    last_seen_at = COALESCE(w.last_seen_at, r.scraped_at, now())
                FROM web_jobs w
                WHERE r.raw_payload->>'origin_table' = 'web_jobs'
                  AND (r.raw_payload->>'origin_id')::int = w.id;
            END IF;
        END $$;
        """
    )

    # Drop legacy per-source raw tables so only ONE unified raw_scraped_jobs table exists
    op.execute("DROP TABLE IF EXISTS telegram_jobs;")
    op.execute("DROP TABLE IF EXISTS web_jobs;")


def downgrade() -> None:
    """Remove the extra raw columns added in consolidation."""
    for col in (
        "last_seen_at",
        "raw_language",
        "raw_openings",
        "raw_experience_level",
        "raw_work_arrangement",
        "raw_job_type",
        "raw_telegram",
        "raw_phone",
        "raw_email",
        "raw_application_url",
        "raw_company_logo_url",
        "raw_company_url",
    ):
        op.execute(f"ALTER TABLE raw_scraped_jobs DROP COLUMN IF EXISTS {col};")
