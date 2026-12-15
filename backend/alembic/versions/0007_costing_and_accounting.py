"""Phase 3 Stages 1-2: Inventory WAC costing, Chart of Accounts, Journal Entries, and Financial Periods.

Revision ID: 0007_costing_and_accounting
Revises: 0006_purchases
Create Date: 2026-06-05 00:00:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.orm import Session

from app.database.seed import seed_roles_and_permissions

revision: str = "0007_costing_and_accounting"
down_revision: Union[str, Sequence[str], None] = "0006_purchases"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "products",
        sa.Column(
            "weighted_avg_cost",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
    )
    op.execute("UPDATE products SET weighted_avg_cost = purchase_cost")

    op.add_column(
        "sale_items",
        sa.Column(
            "unit_cost_snapshot",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
    )
    op.add_column(
        "sale_items",
        sa.Column(
            "cogs_amount",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
    )

    op.create_table(
        "chart_of_accounts",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("code", sa.String(length=20), nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column("account_type", sa.String(length=20), nullable=False),
        sa.Column("normal_balance", sa.String(length=10), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("is_system", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "account_type IN ('asset', 'liability', 'equity', 'revenue', 'cogs', 'expense')",
            name="coa_account_type_valid",
        ),
        sa.CheckConstraint(
            "normal_balance IN ('debit', 'credit')",
            name="coa_normal_balance_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_chart_of_accounts_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_chart_of_accounts"),
        sa.UniqueConstraint("business_id", "id", name="uq_coa_business_id_id"),
        sa.UniqueConstraint("business_id", "code", name="uq_coa_business_code"),
    )
    op.create_index(
        "ix_chart_of_accounts_business_id",
        "chart_of_accounts",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_coa_business_type_active",
        "chart_of_accounts",
        ["business_id", "account_type", "is_active"],
        unique=False,
    )

    op.create_table(
        "financial_periods",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=80), nullable=False),
        sa.Column(
            "period_type", sa.String(length=20), nullable=False, server_default="monthly"
        ),
        sa.Column("start_date", sa.Date(), nullable=False),
        sa.Column("end_date", sa.Date(), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="open"),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("closed_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("closed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "period_type IN ('monthly', 'yearly')", name="period_type_valid"
        ),
        sa.CheckConstraint(
            "status IN ('open', 'closed', 'locked')", name="period_status_valid"
        ),
        sa.CheckConstraint("end_date >= start_date", name="period_dates_valid"),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_financial_periods_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["closed_by_user_id"],
            ["users.id"],
            name="fk_financial_periods_closed_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_financial_periods"),
        sa.UniqueConstraint(
            "business_id", "id", name="uq_financial_periods_business_id_id"
        ),
        sa.UniqueConstraint(
            "business_id",
            "period_type",
            "start_date",
            "end_date",
            name="uq_financial_periods_range",
        ),
    )
    op.create_index(
        "ix_financial_periods_business_id",
        "financial_periods",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_financial_periods_business_dates",
        "financial_periods",
        ["business_id", "start_date", "end_date"],
        unique=False,
    )

    op.create_table(
        "journal_entries",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("entry_number", sa.String(length=40), nullable=False),
        sa.Column("entry_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("description", sa.String(length=300), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="draft"),
        sa.Column("source_type", sa.String(length=50), nullable=True),
        sa.Column("source_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("source_event", sa.String(length=60), nullable=True),
        sa.Column("reversed_entry_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("financial_period_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("idempotency_key", sa.String(length=120), nullable=True),
        sa.Column(
            "total_debit", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column(
            "total_credit", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("posted_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("posted_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('draft', 'posted', 'reversed')", name="journal_status_valid"
        ),
        sa.CheckConstraint("total_debit >= 0", name="journal_debit_non_negative"),
        sa.CheckConstraint("total_credit >= 0", name="journal_credit_non_negative"),
        sa.CheckConstraint(
            "status = 'draft' OR total_debit = total_credit",
            name="posted_journal_balanced",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_journal_entries_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "reversed_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            name="fk_journal_entries_same_business_reversal",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "financial_period_id"],
            ["financial_periods.business_id", "financial_periods.id"],
            name="fk_journal_entries_same_business_period",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_journal_entries_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["posted_by_user_id"],
            ["users.id"],
            name="fk_journal_entries_posted_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_journal_entries"),
        sa.UniqueConstraint(
            "business_id", "id", name="uq_journal_entries_business_id_id"
        ),
        sa.UniqueConstraint(
            "business_id", "entry_number", name="uq_journal_entries_business_number"
        ),
    )
    op.create_index(
        "ix_journal_entries_business_id", "journal_entries", ["business_id"], unique=False
    )
    op.create_index(
        "ix_journal_entries_business_date",
        "journal_entries",
        ["business_id", "entry_date"],
        unique=False,
    )
    op.create_index(
        "ix_journal_entries_source",
        "journal_entries",
        ["business_id", "source_type", "source_id"],
        unique=False,
    )
    op.create_index(
        "uq_journal_entries_business_idempotency",
        "journal_entries",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )
    op.create_index(
        "uq_journal_entries_source_event",
        "journal_entries",
        ["business_id", "source_type", "source_id", "source_event"],
        unique=True,
        postgresql_where=sa.text(
            "source_type IS NOT NULL AND source_id IS NOT NULL AND source_event IS NOT NULL"
        ),
        sqlite_where=sa.text(
            "source_type IS NOT NULL AND source_id IS NOT NULL AND source_event IS NOT NULL"
        ),
    )

    op.create_table(
        "journal_entry_lines",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("journal_entry_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("account_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("description", sa.String(length=250), nullable=True),
        sa.Column(
            "debit_amount", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column(
            "credit_amount", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column("partner_type", sa.String(length=20), nullable=True),
        sa.Column("partner_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "(debit_amount > 0 AND credit_amount = 0) OR (credit_amount > 0 AND debit_amount = 0)",
            name="journal_line_single_side_positive",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_journal_entry_lines_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            name="fk_journal_lines_same_business_entry",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "account_id"],
            ["chart_of_accounts.business_id", "chart_of_accounts.id"],
            name="fk_journal_lines_same_business_account",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_journal_entry_lines"),
    )
    op.create_index(
        "ix_journal_entry_lines_business_id",
        "journal_entry_lines",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_journal_lines_entry_id",
        "journal_entry_lines",
        ["journal_entry_id"],
        unique=False,
    )
    op.create_index(
        "ix_journal_lines_account_id",
        "journal_entry_lines",
        ["business_id", "account_id"],
        unique=False,
    )

    bind = op.get_bind()
    session = Session(bind=bind)
    try:
        seed_roles_and_permissions(session)
        session.commit()
    except Exception:
        session.rollback()
        raise

    if bind.dialect.name == "postgresql":
        op.execute(
            """
            DO $$
            BEGIN
                IF to_regprocedure('auth.uid()') IS NOT NULL THEN
                    ALTER TABLE public.chart_of_accounts ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.financial_periods ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.journal_entries ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.journal_entry_lines ENABLE ROW LEVEL SECURITY;

                    CREATE POLICY coa_member_all ON public.chart_of_accounts
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY periods_member_all ON public.financial_periods
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY journal_entries_member_all ON public.journal_entries
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY journal_lines_member_all ON public.journal_entry_lines
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));
                END IF;
            END $$;
            """
        )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute(
            """
            DO $$
            BEGIN
                IF to_regprocedure('auth.uid()') IS NOT NULL THEN
                    DROP POLICY IF EXISTS journal_lines_member_all ON public.journal_entry_lines;
                    DROP POLICY IF EXISTS journal_entries_member_all ON public.journal_entries;
                    DROP POLICY IF EXISTS periods_member_all ON public.financial_periods;
                    DROP POLICY IF EXISTS coa_member_all ON public.chart_of_accounts;
                END IF;
            END $$;
            """
        )

    op.drop_index("ix_journal_lines_account_id", table_name="journal_entry_lines")
    op.drop_index("ix_journal_lines_entry_id", table_name="journal_entry_lines")
    op.drop_index(
        "ix_journal_entry_lines_business_id", table_name="journal_entry_lines"
    )
    op.drop_table("journal_entry_lines")

    op.drop_index("uq_journal_entries_source_event", table_name="journal_entries")
    op.drop_index("uq_journal_entries_business_idempotency", table_name="journal_entries")
    op.drop_index("ix_journal_entries_source", table_name="journal_entries")
    op.drop_index("ix_journal_entries_business_date", table_name="journal_entries")
    op.drop_index("ix_journal_entries_business_id", table_name="journal_entries")
    op.drop_table("journal_entries")

    op.drop_index(
        "ix_financial_periods_business_dates", table_name="financial_periods"
    )
    op.drop_index("ix_financial_periods_business_id", table_name="financial_periods")
    op.drop_table("financial_periods")

    op.drop_index("ix_coa_business_type_active", table_name="chart_of_accounts")
    op.drop_index("ix_chart_of_accounts_business_id", table_name="chart_of_accounts")
    op.drop_table("chart_of_accounts")

    with op.batch_alter_table("sale_items") as batch_op:
        batch_op.drop_column("cogs_amount")
        batch_op.drop_column("unit_cost_snapshot")

    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_column("weighted_avg_cost")
