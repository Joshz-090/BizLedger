"""Clean unconfirmed android_sms_limited candidates so updated CBE/Telebirr parser re-syncs cleanly.

Revision ID: 0014_cleanup_android_sms_candidates
Revises: 0013_sms_balances_and_providers
Create Date: 2026-12-16 20:40:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0014_cleanup_android_sms_candidates"
down_revision: Union[str, Sequence[str], None] = "0013_sms_balances_and_providers"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.execute(
        sa.text(
            "DELETE FROM transaction_message_candidates "
            "WHERE input_method = 'android_sms_limited' AND status != 'confirmed'"
        )
    )


def downgrade() -> None:
    # Cleanup of stale unconfirmed SMS candidates is non-reversible.
    pass
