"""add_social_auth_columns

Revision ID: h8c9d0e1f2a3
Revises: g7b8c9d0e1f2
Create Date: 2026-11-30 01:51:00.000000

Adds social authentication columns (auth_provider, google_id, facebook_id,
telegram_id, telegram_username) and makes users.email / users.password_hash nullable
for OAuth-only candidates.
"""
from typing import Sequence, Union
from alembic import op

revision: str = "h8c9d0e1f2a3"
down_revision: Union[str, Sequence[str], None] = "g7b8c9d0e1f2"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Add social auth identifiers and relax NOT NULL on email and password_hash."""
    op.execute("ALTER TABLE users ALTER COLUMN email DROP NOT NULL;")
    op.execute("ALTER TABLE users ALTER COLUMN password_hash DROP NOT NULL;")
    op.execute(
        "ALTER TABLE users "
        "ADD COLUMN IF NOT EXISTS auth_provider VARCHAR(30) NOT NULL DEFAULT 'local';"
    )
    op.execute("ALTER TABLE users ADD COLUMN IF NOT EXISTS google_id VARCHAR(128);")
    op.execute("ALTER TABLE users ADD COLUMN IF NOT EXISTS facebook_id VARCHAR(128);")
    op.execute("ALTER TABLE users ADD COLUMN IF NOT EXISTS telegram_id VARCHAR(64);")
    op.execute("ALTER TABLE users ADD COLUMN IF NOT EXISTS telegram_username VARCHAR(100);")

    op.execute(
        "CREATE UNIQUE INDEX IF NOT EXISTS ix_users_google_id "
        "ON users (google_id) WHERE google_id IS NOT NULL;"
    )
    op.execute(
        "CREATE UNIQUE INDEX IF NOT EXISTS ix_users_facebook_id "
        "ON users (facebook_id) WHERE facebook_id IS NOT NULL;"
    )
    op.execute(
        "CREATE UNIQUE INDEX IF NOT EXISTS ix_users_telegram_id "
        "ON users (telegram_id) WHERE telegram_id IS NOT NULL;"
    )


def downgrade() -> None:
    """Drop social auth indexes and columns."""
    op.execute("DROP INDEX IF EXISTS ix_users_telegram_id;")
    op.execute("DROP INDEX IF EXISTS ix_users_facebook_id;")
    op.execute("DROP INDEX IF EXISTS ix_users_google_id;")
    op.execute("ALTER TABLE users DROP COLUMN IF EXISTS telegram_username;")
    op.execute("ALTER TABLE users DROP COLUMN IF EXISTS telegram_id;")
    op.execute("ALTER TABLE users DROP COLUMN IF EXISTS facebook_id;")
    op.execute("ALTER TABLE users DROP COLUMN IF EXISTS google_id;")
    op.execute("ALTER TABLE users DROP COLUMN IF EXISTS auth_provider;")
