"""sync_missing_model_columns

Revision ID: n4i5d6e7f8g9
Revises: m3h4c5d6e7f8
Create Date: 2026-12-08 23:38:00.000000

Brings databases initialized from `000000000001_initial_base_schema.py` into full
parity with `app/models/models.py`:
  - profiles:       education, preferred_role, expected_salary, avatar_url, created_at
  - skills:         created_at, updated_at
  - profile_skills: id (PK), created_at, updated_at
  - job_skills:     id (PK), created_at, updated_at
  - saved_jobs:     id (PK), created_at, updated_at
  - email_otps:     code (and nullable otp_code if present)
Also resets any `failed` rows in `raw_scraped_jobs` back to `pending` so jobs
that failed due to missing columns are reprocessed on the next worker cycle.
"""
from typing import Sequence, Union

from alembic import op

revision: str = "n4i5d6e7f8g9"
down_revision: Union[str, Sequence[str], None] = "m3h4c5d6e7f8"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Idempotently add all missing model columns for fresh Alembic-built DBs."""
    op.execute("""
        -- 1. profiles
        ALTER TABLE profiles ADD COLUMN IF NOT EXISTS education VARCHAR(150);
        ALTER TABLE profiles ADD COLUMN IF NOT EXISTS preferred_role VARCHAR(100) NOT NULL DEFAULT '';
        ALTER TABLE profiles ADD COLUMN IF NOT EXISTS expected_salary NUMERIC(10, 2);
        ALTER TABLE profiles ADD COLUMN IF NOT EXISTS avatar_url TEXT;
        ALTER TABLE profiles ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

        -- 2. skills
        ALTER TABLE skills ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
        ALTER TABLE skills ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

        -- 3. profile_skills (ensure surrogate id PK + timestamps)
        DO $$
        BEGIN
            IF NOT EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_schema = current_schema()
                  AND table_name = 'profile_skills'
                  AND column_name = 'id'
            ) THEN
                ALTER TABLE profile_skills DROP CONSTRAINT IF EXISTS profile_skills_pkey;
                ALTER TABLE profile_skills ADD COLUMN id SERIAL PRIMARY KEY;
            END IF;
        END $$;
        ALTER TABLE profile_skills ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
        ALTER TABLE profile_skills ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
        CREATE INDEX IF NOT EXISTS ix_profile_skills_id ON profile_skills(id);
        CREATE INDEX IF NOT EXISTS ix_profile_skills_profile_id ON profile_skills(profile_id);
        CREATE INDEX IF NOT EXISTS ix_profile_skills_skill_id ON profile_skills(skill_id);

        -- 4. job_skills (ensure surrogate id PK + timestamps)
        DO $$
        BEGIN
            IF NOT EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_schema = current_schema()
                  AND table_name = 'job_skills'
                  AND column_name = 'id'
            ) THEN
                ALTER TABLE job_skills DROP CONSTRAINT IF EXISTS job_skills_pkey;
                ALTER TABLE job_skills ADD COLUMN id SERIAL PRIMARY KEY;
            END IF;
        END $$;
        ALTER TABLE job_skills ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
        ALTER TABLE job_skills ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
        CREATE INDEX IF NOT EXISTS ix_job_skills_id ON job_skills(id);
        CREATE INDEX IF NOT EXISTS ix_job_skills_job_id ON job_skills(job_id);
        CREATE INDEX IF NOT EXISTS ix_job_skills_skill_id ON job_skills(skill_id);

        -- 5. saved_jobs (ensure surrogate id PK + timestamps)
        DO $$
        BEGIN
            IF NOT EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_schema = current_schema()
                  AND table_name = 'saved_jobs'
                  AND column_name = 'id'
            ) THEN
                ALTER TABLE saved_jobs DROP CONSTRAINT IF EXISTS saved_jobs_pkey;
                ALTER TABLE saved_jobs ADD COLUMN id SERIAL PRIMARY KEY;
            END IF;
        END $$;
        ALTER TABLE saved_jobs ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
        ALTER TABLE saved_jobs ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
        CREATE INDEX IF NOT EXISTS ix_saved_jobs_id ON saved_jobs(id);
        CREATE INDEX IF NOT EXISTS ix_saved_jobs_user_id ON saved_jobs(user_id);
        CREATE INDEX IF NOT EXISTS ix_saved_jobs_job_id ON saved_jobs(job_id);

        -- 6. email_otps (align column name `code` with SQLAlchemy model)
        ALTER TABLE email_otps ADD COLUMN IF NOT EXISTS code VARCHAR(6);
        DO $$
        BEGIN
            IF EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_schema = current_schema()
                  AND table_name = 'email_otps'
                  AND column_name = 'otp_code'
            ) THEN
                ALTER TABLE email_otps ALTER COLUMN otp_code DROP NOT NULL;
                UPDATE email_otps SET code = LEFT(otp_code, 6) WHERE code IS NULL AND otp_code IS NOT NULL;
            END IF;
        END $$;
        UPDATE email_otps SET code = '000000' WHERE code IS NULL;
        ALTER TABLE email_otps ALTER COLUMN code SET NOT NULL;

        -- 7. Re-queue any raw_scraped_jobs that failed before schema parity
        UPDATE raw_scraped_jobs
        SET processing_status = 'pending',
            rejection_reason = NULL
        WHERE processing_status = 'failed';
    """)


def downgrade() -> None:
    """No-op downgrade to avoid destructive column drops in production."""
    pass
