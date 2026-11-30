"""add_user_phone_number

Revision ID: g7b8c9d0e1f2
Revises: f6a7b8c9d0e1
Create Date: 2026-11-29 23:47:00.000000

Adds nullable unique phone_number column to users table for phone registration & login.
"""
from typing import Sequence, Union
from alembic import op

# revision identifiers, used by Alembic.
revision: str = 'g7b8c9d0e1f2'
down_revision: Union[str, Sequence[str], None] = 'f6a7b8c9d0e1'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Add users.phone_number column with partial unique index."""
    op.execute("ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_number VARCHAR(30);")
    op.execute(
        "CREATE UNIQUE INDEX IF NOT EXISTS ix_users_phone_number "
        "ON users (phone_number) WHERE phone_number IS NOT NULL;"
    )


def downgrade() -> None:
    """Remove users.phone_number index and column."""
    op.execute("DROP INDEX IF EXISTS ix_users_phone_number;")
    op.execute("ALTER TABLE users DROP COLUMN IF EXISTS phone_number;")
