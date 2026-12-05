"""Enforce canonical spelling CHECK rules on job_listings and remove legacy duplicate rows.

Revision ID: m3h4c5d6e7f8
Revises: l2g3b4c5d6e7
Create Date: 2026-12-05
"""

from typing import Sequence, Union
from alembic import op

revision: str = "m3h4c5d6e7f8"
down_revision: Union[str, Sequence[str], None] = "l2g3b4c5d6e7"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # 1. Normalize legacy mixed spellings to one canonical spelling per value
    op.execute(
        """
        UPDATE job_listings
        SET work_arrangement = CASE
            WHEN lower(trim(work_arrangement)) IN ('on-site', 'onsite', 'on site') THEN 'on-site'
            WHEN lower(trim(work_arrangement)) = 'hybrid' THEN 'hybrid'
            WHEN lower(trim(work_arrangement)) = 'remote' THEN 'remote'
            ELSE NULL
        END
        WHERE work_arrangement IS NOT NULL;
        """
    )
    op.execute(
        """
        UPDATE job_listings
        SET job_type = CASE
            WHEN lower(trim(job_type)) IN ('full-time', 'full_time', 'full time') THEN 'full_time'
            WHEN lower(trim(job_type)) IN ('part-time', 'part_time', 'part time') THEN 'part_time'
            WHEN lower(trim(job_type)) = 'internship' THEN 'internship'
            WHEN lower(trim(job_type)) = 'contract' THEN 'contract'
            WHEN lower(trim(job_type)) = 'freelance' THEN 'freelance'
            ELSE 'full_time'
        END;
        """
    )
    op.execute(
        """
        UPDATE job_listings
        SET experience_level = CASE
            WHEN lower(trim(experience_level)) IN ('internship', 'entry', 'junior', 'mid', 'senior', 'lead', 'manager', 'executive')
                THEN lower(trim(experience_level))
            ELSE 'entry'
        END;
        """
    )
    op.execute(
        """
        UPDATE job_listings
        SET status = CASE
            WHEN lower(trim(status)) IN ('active', 'expired', 'closed') THEN lower(trim(status))
            ELSE 'active'
        END;
        """
    )

    # 2. Repoint raw_scraped_jobs rows linked to legacy duplicate job_listings rows to their canonical parent
    op.execute(
        """
        UPDATE raw_scraped_jobs r
        SET processed_job_id = j.duplicate_of,
            processing_status = 'duplicate',
            match_reason = COALESCE(r.match_reason, 'legacy_duplicate_migrated')
        FROM job_listings j
        WHERE r.processed_job_id = j.id
          AND j.duplicate_of IS NOT NULL;
        """
    )

    # 3. Remove legacy duplicate rows from job_listings (one row per real vacancy!)
    op.execute("DELETE FROM job_listings WHERE duplicate_of IS NOT NULL;")

    # 4. Enforce canonical spellings and zero-duplicate-row invariant via CHECK constraints
    op.create_check_constraint(
        "ck_job_listings_experience_level",
        "job_listings",
        "experience_level IN ('internship', 'entry', 'junior', 'mid', 'senior', 'lead', 'manager', 'executive')",
    )
    op.create_check_constraint(
        "ck_job_listings_job_type",
        "job_listings",
        "job_type IN ('full_time', 'part_time', 'internship', 'contract', 'freelance')",
    )
    op.create_check_constraint(
        "ck_job_listings_work_arrangement",
        "job_listings",
        "work_arrangement IS NULL OR work_arrangement IN ('on-site', 'hybrid', 'remote')",
    )
    op.create_check_constraint(
        "ck_job_listings_status",
        "job_listings",
        "status IN ('active', 'expired', 'closed')",
    )
    op.create_check_constraint(
        "ck_job_listings_no_duplicate_rows",
        "job_listings",
        "duplicate_of IS NULL",
    )


def downgrade() -> None:
    op.drop_constraint("ck_job_listings_no_duplicate_rows", "job_listings", type_="check")
    op.drop_constraint("ck_job_listings_status", "job_listings", type_="check")
    op.drop_constraint("ck_job_listings_work_arrangement", "job_listings", type_="check")
    op.drop_constraint("ck_job_listings_job_type", "job_listings", type_="check")
    op.drop_constraint("ck_job_listings_experience_level", "job_listings", type_="check")
