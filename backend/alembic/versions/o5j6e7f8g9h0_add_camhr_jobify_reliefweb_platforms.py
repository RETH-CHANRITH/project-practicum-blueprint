"""add_camhr_jobify_reliefweb_platforms

Revision ID: o5j6e7f8g9h0
Revises: n4i5d6e7f8g9
Create Date: 2026-12-12 14:15:00.000000

Extends `ck_raw_scraped_jobs_platform` to include the `camhr`, `jobify`, and
`reliefweb` plug-in source platforms alongside the existing 7 platforms.
"""
from typing import Sequence, Union

from alembic import op

revision: str = "o5j6e7f8g9h0"
down_revision: Union[str, Sequence[str], None] = "n4i5d6e7f8g9"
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
            'cambojob', 'camhr', 'jobify', 'reliefweb', 'web'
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
            'telegram', 'bongthom', 'linkedin', 'jobnet', 'khmer24', 'cambojob', 'web'
        ));
        """
    )
