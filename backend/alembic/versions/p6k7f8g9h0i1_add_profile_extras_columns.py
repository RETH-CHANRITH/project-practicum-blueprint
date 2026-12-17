"""add_profile_extras_columns

Revision ID: p6k7f8g9h0i1
Revises: o5j6e7f8g9h0
Create Date: 2026-12-18 01:30:00.000000

Adds optional candidate personalisation columns to `profiles`:
- date_of_birth (DATE)
- gender (VARCHAR(20): 'male' | 'female' | NULL)
- bio (VARCHAR(300))
- banner_template (VARCHAR(50))
"""
from typing import Sequence, Union

from alembic import op

revision: str = "p6k7f8g9h0i1"
down_revision: Union[str, Sequence[str], None] = "o5j6e7f8g9h0"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.execute("ALTER TABLE profiles ADD COLUMN IF NOT EXISTS date_of_birth DATE;")
    op.execute("ALTER TABLE profiles ADD COLUMN IF NOT EXISTS gender VARCHAR(20);")
    op.execute("ALTER TABLE profiles ADD COLUMN IF NOT EXISTS bio VARCHAR(300);")
    op.execute("ALTER TABLE profiles ADD COLUMN IF NOT EXISTS banner_template VARCHAR(50);")
    op.execute("ALTER TABLE profiles ADD COLUMN IF NOT EXISTS banner_url TEXT;")


def downgrade() -> None:
    op.execute("ALTER TABLE profiles DROP COLUMN IF EXISTS banner_url;")
    op.execute("ALTER TABLE profiles DROP COLUMN IF EXISTS banner_template;")
    op.execute("ALTER TABLE profiles DROP COLUMN IF EXISTS bio;")
    op.execute("ALTER TABLE profiles DROP COLUMN IF EXISTS gender;")
    op.execute("ALTER TABLE profiles DROP COLUMN IF EXISTS date_of_birth;")
