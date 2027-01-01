"""add_aseanworks_platform

Revision ID: q7l8g9h0i1j2
Revises: p6k7f8g9h0i1
Create Date: 2027-01-01 14:55:00.000000

Extends `ck_raw_scraped_jobs_platform` to include `aseanworks` alongside the
existing 10 plug-in source platforms.
"""
from typing import Sequence, Union

from alembic import op

revision: str = "q7l8g9h0i1j2"
down_revision: Union[str, Sequence[str], None] = "p6k7f8g9h0i1"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.execute(
        "ALTER TABLE raw_scraped_jobs DROP CONSTRAINT IF EXISTS ck_raw_scraped_jobs_platform;"
    )
    op.execute(
        """
        ALTER TABLE raw_scraped_jobs
        ADD CONSTRAINT ck_raw_scraped_jobs_platform
        CHECK (source_platform IN (
            'telegram', 'bongthom', 'linkedin', 'jobnet', 'khmer24',
            'cambojob', 'camhr', 'jobify', 'reliefweb', 'aseanworks', 'web'
        ));
        """
    )


def downgrade() -> None:
    op.execute(
        "ALTER TABLE raw_scraped_jobs DROP CONSTRAINT IF EXISTS ck_raw_scraped_jobs_platform;"
    )
    op.execute(
        """
        ALTER TABLE raw_scraped_jobs
        ADD CONSTRAINT ck_raw_scraped_jobs_platform
        CHECK (source_platform IN (
            'telegram', 'bongthom', 'linkedin', 'jobnet', 'khmer24',
            'cambojob', 'camhr', 'jobify', 'reliefweb', 'web'
        ));
        """
    )
