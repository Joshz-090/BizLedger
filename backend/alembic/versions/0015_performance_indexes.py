"""Add additional composite query performance indexes for income, categories, and SMS balances.

Revision ID: 0015_performance_indexes
Revises: 0014_cleanup_android_sms_candidates
Create Date: 2026-12-17 09:20:00.000000
"""

from typing import Sequence, Union

from alembic import op

revision: str = "0015_performance_indexes"
down_revision: Union[str, Sequence[str], None] = "0014_cleanup_android_sms_candidates"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_index(
        "ix_incomes_biz_status_date",
        "income_records",
        ["business_id", "status", "income_date"],
    )
    op.create_index(
        "ix_categories_biz_arch",
        "product_categories",
        ["business_id", "is_archived"],
    )


def downgrade() -> None:
    op.drop_index("ix_categories_biz_arch", table_name="product_categories")
    op.drop_index("ix_incomes_biz_status_date", table_name="income_records")
