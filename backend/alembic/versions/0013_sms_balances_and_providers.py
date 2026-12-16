"""Add reported balance tracking and selected SMS providers configuration.

Revision ID: 0013_sms_balances_and_providers
Revises: 0012_ai_action_proposals
Create Date: 2026-12-16 19:05:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0013_sms_balances_and_providers"
down_revision: Union[str, Sequence[str], None] = "0012_ai_action_proposals"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "sms_processing_sources",
        sa.Column(
            "selected_providers_json",
            sa.Text(),
            nullable=True,
            server_default='["telebirr","cbe"]',
        ),
    )
    op.add_column(
        "transaction_detection_results",
        sa.Column(
            "reported_balance",
            sa.Numeric(precision=14, scale=2),
            nullable=True,
        ),
    )


def downgrade() -> None:
    op.drop_column("transaction_detection_results", "reported_balance")
    op.drop_column("sms_processing_sources", "selected_providers_json")
