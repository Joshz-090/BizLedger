"""Add customer credit limits and end-of-day cash_closings table.

Revision ID: 0017_credit_cash_closing
Revises: 0016_guest_purchases_units
Create Date: 2027-01-01 22:00:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0017_credit_cash_closing"
down_revision: Union[str, Sequence[str], None] = "0016_guest_purchases_units"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    op.add_column(
        "customers",
        sa.Column("credit_limit", sa.Numeric(14, 2), nullable=True),
    )
    if bind.dialect.name != "sqlite":
        op.create_check_constraint(
            "customer_credit_limit_non_negative",
            "customers",
            "credit_limit IS NULL OR credit_limit >= 0",
        )

    op.create_table(
        "cash_closings",
        sa.Column("id", sa.Uuid(as_uuid=True), primary_key=True, nullable=False),
        sa.Column(
            "business_id",
            sa.Uuid(as_uuid=True),
            sa.ForeignKey("businesses.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column("reference_number", sa.String(40), nullable=False),
        sa.Column("financial_account_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("closing_date", sa.Date(), nullable=False),
        sa.Column(
            "opening_balance",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column(
            "cash_inflows_today",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column(
            "cash_outflows_today",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column(
            "expected_balance",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column(
            "counted_balance",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column(
            "variance_amount",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column(
            "status",
            sa.String(20),
            nullable=False,
            server_default="completed",
        ),
        sa.Column("idempotency_key", sa.String(100), nullable=True),
        sa.Column("journal_entry_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column(
            "closed_by_user_id",
            sa.Uuid(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="RESTRICT"),
            nullable=False,
        ),
        sa.Column("closed_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint(
            "business_id", "reference_number", name="uq_cash_closings_business_ref"
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_cash_closings_same_business_acc",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            ondelete="RESTRICT",
            name="fk_cash_closings_same_business_je",
        ),
        sa.CheckConstraint(
            "counted_balance >= 0", name="cash_closing_counted_non_neg"
        ),
        sa.CheckConstraint(
            "status IN ('completed')", name="cash_closing_status_valid"
        ),
    )
    op.create_index("ix_cash_closings_business_id", "cash_closings", ["business_id"])
    op.create_index(
        "ix_cash_closings_business_date",
        "cash_closings",
        ["business_id", "closing_date", "closed_at"],
    )
    op.create_index(
        "uq_cash_closings_business_idempotency",
        "cash_closings",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )


def downgrade() -> None:
    bind = op.get_bind()
    op.drop_index("uq_cash_closings_business_idempotency", table_name="cash_closings")
    op.drop_index("ix_cash_closings_business_date", table_name="cash_closings")
    op.drop_index("ix_cash_closings_business_id", table_name="cash_closings")
    op.drop_table("cash_closings")

    if bind.dialect.name != "sqlite":
        op.drop_constraint(
            "customer_credit_limit_non_negative",
            "customers",
            type_="check",
        )
    op.drop_column("customers", "credit_limit")
