"""initial_base_schema

Revision ID: 000000000001
Revises:
Create Date: 2026-10-18 00:00:00.000000

Baseline migration creating the core JobMatch Cambodia tables so that
`alembic upgrade head` can build a brand-new empty PostgreSQL database
from scratch without relying on `Base.metadata.create_all()`.
"""
from typing import Sequence, Union

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "000000000001"
down_revision: Union[str, Sequence[str], None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Create initial core tables idempotently (safe on empty or existing databases)."""
    op.execute("""
        CREATE TABLE IF NOT EXISTS users (
            id SERIAL PRIMARY KEY,
            email VARCHAR(255) UNIQUE,
            password_hash VARCHAR(255),
            role VARCHAR(20) NOT NULL DEFAULT 'user',
            created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
            updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        );
        CREATE INDEX IF NOT EXISTS ix_users_id ON users(id);
        CREATE INDEX IF NOT EXISTS ix_users_email ON users(email);

        CREATE TABLE IF NOT EXISTS profiles (
            id SERIAL PRIMARY KEY,
            user_id INTEGER NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
            full_name VARCHAR(150),
            major VARCHAR(150),
            university VARCHAR(150),
            graduation_year INTEGER,
            experience_level VARCHAR(50),
            preferred_location VARCHAR(100) DEFAULT 'Phnom Penh',
            bio TEXT,
            updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        );
        CREATE INDEX IF NOT EXISTS ix_profiles_id ON profiles(id);

        CREATE TABLE IF NOT EXISTS skills (
            id SERIAL PRIMARY KEY,
            name VARCHAR(100) NOT NULL UNIQUE,
            category VARCHAR(50) NOT NULL
        );
        CREATE INDEX IF NOT EXISTS ix_skills_id ON skills(id);
        CREATE INDEX IF NOT EXISTS ix_skills_name ON skills(name);

        CREATE TABLE IF NOT EXISTS profile_skills (
            profile_id INTEGER NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
            skill_id INTEGER NOT NULL REFERENCES skills(id) ON DELETE CASCADE,
            PRIMARY KEY (profile_id, skill_id)
        );

        CREATE TABLE IF NOT EXISTS job_listings (
            id SERIAL PRIMARY KEY,
            title VARCHAR(200) NOT NULL,
            raw_title VARCHAR(255),
            company VARCHAR(150) NOT NULL,
            company_url TEXT,
            company_logo_url TEXT,
            location VARCHAR(100) NOT NULL,
            normalized_location VARCHAR(100),
            experience_level VARCHAR(50) NOT NULL,
            job_type VARCHAR(50) NOT NULL DEFAULT 'full_time',
            work_arrangement VARCHAR(50) NOT NULL DEFAULT 'on-site',
            salary_min NUMERIC(10, 2),
            salary_max NUMERIC(10, 2),
            salary_currency VARCHAR(10) DEFAULT 'USD',
            salary_period VARCHAR(20) DEFAULT 'monthly',
            is_negotiable BOOLEAN NOT NULL DEFAULT FALSE,
            openings INTEGER NOT NULL DEFAULT 1,
            description TEXT NOT NULL,
            source VARCHAR(50) NOT NULL,
            source_url TEXT,
            source_post_id VARCHAR(100),
            application_url TEXT,
            apply_email VARCHAR(255),
            apply_phone VARCHAR(100),
            apply_telegram VARCHAR(100),
            status VARCHAR(20) NOT NULL DEFAULT 'active',
            dedup_hash VARCHAR(64),
            posted_at DATE,
            deadline DATE,
            scraped_at TIMESTAMPTZ,
            last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
            is_active BOOLEAN NOT NULL DEFAULT TRUE,
            created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
            updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        );
        CREATE INDEX IF NOT EXISTS ix_job_listings_id ON job_listings(id);
        CREATE INDEX IF NOT EXISTS ix_job_listings_title ON job_listings(title);
        CREATE INDEX IF NOT EXISTS ix_job_listings_company ON job_listings(company);
        CREATE INDEX IF NOT EXISTS ix_job_listings_location ON job_listings(location);
        CREATE INDEX IF NOT EXISTS ix_job_listings_experience_level ON job_listings(experience_level);
        CREATE INDEX IF NOT EXISTS ix_job_listings_job_type ON job_listings(job_type);
        CREATE INDEX IF NOT EXISTS ix_job_listings_dedup_hash ON job_listings(dedup_hash);

        CREATE TABLE IF NOT EXISTS job_skills (
            job_id INTEGER NOT NULL REFERENCES job_listings(id) ON DELETE CASCADE,
            skill_id INTEGER NOT NULL REFERENCES skills(id) ON DELETE CASCADE,
            PRIMARY KEY (job_id, skill_id)
        );

        CREATE TABLE IF NOT EXISTS saved_jobs (
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            job_id INTEGER NOT NULL REFERENCES job_listings(id) ON DELETE CASCADE,
            saved_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
            PRIMARY KEY (user_id, job_id)
        );

        CREATE TABLE IF NOT EXISTS email_otps (
            id SERIAL PRIMARY KEY,
            email VARCHAR(255) NOT NULL,
            otp_code VARCHAR(10) NOT NULL,
            purpose VARCHAR(50) NOT NULL DEFAULT 'login',
            expires_at TIMESTAMPTZ NOT NULL,
            is_used BOOLEAN NOT NULL DEFAULT FALSE,
            created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        );
        CREATE INDEX IF NOT EXISTS ix_email_otps_id ON email_otps(id);
        CREATE INDEX IF NOT EXISTS ix_email_otps_email ON email_otps(email);
    """)


def downgrade() -> None:
    """Drop baseline tables cleanly."""
    op.execute("""
        DROP TABLE IF EXISTS email_otps CASCADE;
        DROP TABLE IF EXISTS saved_jobs CASCADE;
        DROP TABLE IF EXISTS job_skills CASCADE;
        DROP TABLE IF EXISTS job_listings CASCADE;
        DROP TABLE IF EXISTS profile_skills CASCADE;
        DROP TABLE IF EXISTS skills CASCADE;
        DROP TABLE IF EXISTS profiles CASCADE;
        DROP TABLE IF EXISTS users CASCADE;
    """)
