"""Phase 3 Stages 3-7: Financial Accounts, Transfers, Income, Expenses, Adjustments, and Partner Due Dates.

Revision ID: 0008_finance_operations
Revises: 0007_costing_and_accounting
Create Date: 2026-06-05 00:05:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0008_finance_operations"
down_revision: Union[str, Sequence[str], None] = "0007_costing_and_accounting"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "financial_accounts",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("coa_account_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column("account_type", sa.String(length=30), nullable=False),
        sa.Column("currency", sa.String(length=3), nullable=False, server_default="ETB"),
        sa.Column(
            "opening_balance", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column(
            "current_balance", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column("is_default", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "account_type IN ('cash', 'bank', 'mobile_money', 'other')",
            name="fin_account_type_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_financial_accounts_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "coa_account_id"],
            ["chart_of_accounts.business_id", "chart_of_accounts.id"],
            name="fk_fin_accounts_same_business_coa",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_financial_accounts_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_financial_accounts"),
        sa.UniqueConstraint(
            "business_id", "id", name="uq_fin_accounts_business_id_id"
        ),
    )
    op.create_index(
        "ix_financial_accounts_business_id",
        "financial_accounts",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_fin_accounts_business_type",
        "financial_accounts",
        ["business_id", "account_type", "is_active"],
        unique=False,
    )
    op.create_index(
        "uq_active_fin_account_name",
        "financial_accounts",
        ["business_id", sa.text("lower(name)")],
        unique=True,
        postgresql_where=sa.text("is_active = true"),
        sqlite_where=sa.text("is_active = 1"),
    )

    op.create_table(
        "account_transfers",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("transfer_number", sa.String(length=40), nullable=False),
        sa.Column("from_account_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("to_account_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("amount", sa.Numeric(14, 2), nullable=False),
        sa.Column("currency", sa.String(length=3), nullable=False, server_default="ETB"),
        sa.Column("transfer_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("reference_number", sa.String(length=100), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column(
            "status", sa.String(length=20), nullable=False, server_default="posted"
        ),
        sa.Column("idempotency_key", sa.String(length=100), nullable=True),
        sa.Column("journal_entry_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "from_account_id <> to_account_id", name="transfer_distinct_accounts"
        ),
        sa.CheckConstraint("amount > 0", name="transfer_amount_positive"),
        sa.CheckConstraint(
            "status IN ('posted', 'reversed')", name="transfer_status_valid"
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_account_transfers_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "from_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            name="fk_transfers_same_business_from_acc",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "to_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            name="fk_transfers_same_business_to_acc",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            name="fk_transfers_same_business_je",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_account_transfers_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_account_transfers"),
        sa.UniqueConstraint(
            "business_id", "transfer_number", name="uq_transfers_business_number"
        ),
    )
    op.create_index(
        "ix_account_transfers_business_id",
        "account_transfers",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_transfers_business_date",
        "account_transfers",
        ["business_id", "transfer_date"],
        unique=False,
    )
    op.create_index(
        "uq_transfers_business_idempotency",
        "account_transfers",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )

    op.create_table(
        "income_categories",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("coa_account_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_income_categories_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "coa_account_id"],
            ["chart_of_accounts.business_id", "chart_of_accounts.id"],
            name="fk_inc_categories_same_business_coa",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_income_categories"),
        sa.UniqueConstraint(
            "business_id", "id", name="uq_inc_categories_business_id_id"
        ),
    )
    op.create_index(
        "ix_income_categories_business_id",
        "income_categories",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "uq_active_inc_category_name",
        "income_categories",
        ["business_id", sa.text("lower(name)")],
        unique=True,
        postgresql_where=sa.text("is_active = true"),
        sqlite_where=sa.text("is_active = 1"),
    )

    op.create_table(
        "income_records",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("reference_number", sa.String(length=40), nullable=False),
        sa.Column("category_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("financial_account_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("description", sa.String(length=300), nullable=False),
        sa.Column("amount", sa.Numeric(14, 2), nullable=False),
        sa.Column("currency", sa.String(length=3), nullable=False, server_default="ETB"),
        sa.Column("income_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column(
            "payment_method", sa.String(length=30), nullable=False, server_default="cash"
        ),
        sa.Column("external_reference", sa.String(length=100), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("attachment_url", sa.String(length=500), nullable=True),
        sa.Column(
            "status", sa.String(length=20), nullable=False, server_default="posted"
        ),
        sa.Column("idempotency_key", sa.String(length=100), nullable=True),
        sa.Column("journal_entry_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("amount > 0", name="income_amount_positive"),
        sa.CheckConstraint(
            "payment_method IN ('cash', 'bank_transfer', 'mobile_money', 'other')",
            name="income_method_valid",
        ),
        sa.CheckConstraint(
            "status IN ('draft', 'posted', 'cancelled')", name="income_status_valid"
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_income_records_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "category_id"],
            ["income_categories.business_id", "income_categories.id"],
            name="fk_income_same_business_cat",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            name="fk_income_same_business_acc",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            name="fk_income_same_business_je",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_income_records_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_income_records"),
        sa.UniqueConstraint(
            "business_id", "reference_number", name="uq_income_records_business_ref"
        ),
    )
    op.create_index(
        "ix_income_records_business_id", "income_records", ["business_id"], unique=False
    )
    op.create_index(
        "ix_income_records_business_date",
        "income_records",
        ["business_id", "income_date"],
        unique=False,
    )
    op.create_index(
        "uq_income_records_business_idempotency",
        "income_records",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )

    op.create_table(
        "expense_categories",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("coa_account_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_expense_categories_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "coa_account_id"],
            ["chart_of_accounts.business_id", "chart_of_accounts.id"],
            name="fk_exp_categories_same_business_coa",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_expense_categories"),
        sa.UniqueConstraint(
            "business_id", "id", name="uq_exp_categories_business_id_id"
        ),
    )
    op.create_index(
        "ix_expense_categories_business_id",
        "expense_categories",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "uq_active_exp_category_name",
        "expense_categories",
        ["business_id", sa.text("lower(name)")],
        unique=True,
        postgresql_where=sa.text("is_active = true"),
        sqlite_where=sa.text("is_active = 1"),
    )

    op.create_table(
        "expense_records",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("reference_number", sa.String(length=40), nullable=False),
        sa.Column("category_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("financial_account_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("supplier_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("payee_name", sa.String(length=150), nullable=True),
        sa.Column("description", sa.String(length=300), nullable=False),
        sa.Column("amount", sa.Numeric(14, 2), nullable=False),
        sa.Column(
            "amount_paid", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column(
            "outstanding_amount",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column("currency", sa.String(length=3), nullable=False, server_default="ETB"),
        sa.Column("expense_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("due_date", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "payment_method", sa.String(length=30), nullable=False, server_default="cash"
        ),
        sa.Column(
            "payment_status", sa.String(length=20), nullable=False, server_default="unpaid"
        ),
        sa.Column(
            "status", sa.String(length=20), nullable=False, server_default="posted"
        ),
        sa.Column("external_reference", sa.String(length=100), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("attachment_url", sa.String(length=500), nullable=True),
        sa.Column("idempotency_key", sa.String(length=100), nullable=True),
        sa.Column("journal_entry_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("amount > 0", name="expense_amount_positive"),
        sa.CheckConstraint("amount_paid >= 0", name="expense_paid_non_negative"),
        sa.CheckConstraint(
            "outstanding_amount >= 0", name="expense_outstanding_non_negative"
        ),
        sa.CheckConstraint(
            "payment_method IN ('cash', 'bank_transfer', 'mobile_money', 'other')",
            name="expense_method_valid",
        ),
        sa.CheckConstraint(
            "payment_status IN ('unpaid', 'partial', 'paid', 'void')",
            name="expense_pay_status_valid",
        ),
        sa.CheckConstraint(
            "status IN ('draft', 'posted', 'cancelled')", name="expense_status_valid"
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_expense_records_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "category_id"],
            ["expense_categories.business_id", "expense_categories.id"],
            name="fk_expense_same_business_cat",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            name="fk_expense_same_business_acc",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "supplier_id"],
            ["suppliers.business_id", "suppliers.id"],
            name="fk_expense_same_business_supplier",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            name="fk_expense_same_business_je",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_expense_records_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_expense_records"),
        sa.UniqueConstraint(
            "business_id", "id", name="uq_expense_records_business_id_id"
        ),
        sa.UniqueConstraint(
            "business_id", "reference_number", name="uq_expense_records_business_ref"
        ),
    )
    op.create_index(
        "ix_expense_records_business_id",
        "expense_records",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_expense_records_business_date",
        "expense_records",
        ["business_id", "expense_date"],
        unique=False,
    )
    op.create_index(
        "uq_expense_records_business_idempotency",
        "expense_records",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )

    op.create_table(
        "expense_payments",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("expense_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("financial_account_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("amount", sa.Numeric(14, 2), nullable=False),
        sa.Column(
            "payment_method", sa.String(length=30), nullable=False, server_default="cash"
        ),
        sa.Column("payment_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("reference_number", sa.String(length=100), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column(
            "status", sa.String(length=20), nullable=False, server_default="posted"
        ),
        sa.Column("idempotency_key", sa.String(length=100), nullable=True),
        sa.Column("recorded_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("amount > 0", name="exp_payment_amount_positive"),
        sa.CheckConstraint(
            "payment_method IN ('cash', 'bank_transfer', 'mobile_money', 'other')",
            name="exp_pay_method_valid",
        ),
        sa.CheckConstraint(
            "status IN ('posted', 'reversed')", name="exp_pay_rec_status_valid"
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_expense_payments_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "expense_id"],
            ["expense_records.business_id", "expense_records.id"],
            name="fk_exp_payments_same_business_exp",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            name="fk_exp_payments_same_business_acc",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["recorded_by_user_id"],
            ["users.id"],
            name="fk_expense_payments_recorded_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_expense_payments"),
    )
    op.create_index(
        "ix_expense_payments_business_id",
        "expense_payments",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_exp_payments_expense_id", "expense_payments", ["expense_id"], unique=False
    )
    op.create_index(
        "uq_exp_payments_business_idempotency",
        "expense_payments",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )

    op.create_table(
        "financial_adjustments",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("reference_number", sa.String(length=40), nullable=False),
        sa.Column("adjustment_type", sa.String(length=40), nullable=False),
        sa.Column("customer_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("supplier_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("financial_account_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("amount", sa.Numeric(14, 2), nullable=False),
        sa.Column("adjustment_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("reason", sa.String(length=300), nullable=False),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("journal_entry_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("amount > 0", name="fin_adj_amount_positive"),
        sa.CheckConstraint(
            "adjustment_type IN ('customer_credit', 'customer_debit', 'supplier_credit', 'supplier_debit', 'account_reconciliation_in', 'account_reconciliation_out')",
            name="fin_adj_type_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_financial_adjustments_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "customer_id"],
            ["customers.business_id", "customers.id"],
            name="fk_fin_adj_same_business_cust",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "supplier_id"],
            ["suppliers.business_id", "suppliers.id"],
            name="fk_fin_adj_same_business_sup",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            name="fk_fin_adj_same_business_acc",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            name="fk_fin_adj_same_business_je",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_financial_adjustments_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_financial_adjustments"),
        sa.UniqueConstraint(
            "business_id", "reference_number", name="uq_fin_adj_business_ref"
        ),
    )
    op.create_index(
        "ix_financial_adjustments_business_id",
        "financial_adjustments",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_fin_adj_business_date",
        "financial_adjustments",
        ["business_id", "adjustment_date"],
        unique=False,
    )

    op.add_column("sales", sa.Column("due_date", sa.DateTime(timezone=True), nullable=True))
    op.add_column(
        "purchases", sa.Column("due_date", sa.DateTime(timezone=True), nullable=True)
    )

    with op.batch_alter_table("sale_payments") as batch_op:
        batch_op.add_column(
            sa.Column("financial_account_id", sa.Uuid(as_uuid=True), nullable=True)
        )
        batch_op.create_index(
            "ix_sale_payments_financial_account_id",
            ["financial_account_id"],
            unique=False,
        )
        batch_op.create_foreign_key(
            "fk_sale_payments_same_business_acc",
            "financial_accounts",
            ["business_id", "financial_account_id"],
            ["business_id", "id"],
            ondelete="RESTRICT",
        )

    with op.batch_alter_table("purchase_payments") as batch_op:
        batch_op.add_column(
            sa.Column("financial_account_id", sa.Uuid(as_uuid=True), nullable=True)
        )
        batch_op.create_index(
            "ix_purchase_payments_financial_account_id",
            ["financial_account_id"],
            unique=False,
        )
        batch_op.create_foreign_key(
            "fk_purchase_payments_same_business_acc",
            "financial_accounts",
            ["business_id", "financial_account_id"],
            ["business_id", "id"],
            ondelete="RESTRICT",
        )

    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute(
            """
            DO $$
            BEGIN
                IF to_regprocedure('auth.uid()') IS NOT NULL THEN
                    ALTER TABLE public.financial_accounts ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.account_transfers ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.income_categories ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.income_records ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.expense_records ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.expense_payments ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.financial_adjustments ENABLE ROW LEVEL SECURITY;

                    CREATE POLICY fin_accounts_member_all ON public.financial_accounts
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY transfers_member_all ON public.account_transfers
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY inc_cats_member_all ON public.income_categories
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY inc_recs_member_all ON public.income_records
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY exp_cats_member_all ON public.expense_categories
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY exp_recs_member_all ON public.expense_records
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY exp_pays_member_all ON public.expense_payments
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY fin_adj_member_all ON public.financial_adjustments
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
                    DROP POLICY IF EXISTS fin_adj_member_all ON public.financial_adjustments;
                    DROP POLICY IF EXISTS exp_pays_member_all ON public.expense_payments;
                    DROP POLICY IF EXISTS exp_recs_member_all ON public.expense_records;
                    DROP POLICY IF EXISTS exp_cats_member_all ON public.expense_categories;
                    DROP POLICY IF EXISTS inc_recs_member_all ON public.income_records;
                    DROP POLICY IF EXISTS inc_cats_member_all ON public.income_categories;
                    DROP POLICY IF EXISTS transfers_member_all ON public.account_transfers;
                    DROP POLICY IF EXISTS fin_accounts_member_all ON public.financial_accounts;
                END IF;
            END $$;
            """
        )

    with op.batch_alter_table("purchase_payments") as batch_op:
        batch_op.drop_constraint(
            "fk_purchase_payments_same_business_acc", type_="foreignkey"
        )
        batch_op.drop_index("ix_purchase_payments_financial_account_id")
        batch_op.drop_column("financial_account_id")

    with op.batch_alter_table("sale_payments") as batch_op:
        batch_op.drop_constraint(
            "fk_sale_payments_same_business_acc", type_="foreignkey"
        )
        batch_op.drop_index("ix_sale_payments_financial_account_id")
        batch_op.drop_column("financial_account_id")

    with op.batch_alter_table("purchases") as batch_op:
        batch_op.drop_column("due_date")

    with op.batch_alter_table("sales") as batch_op:
        batch_op.drop_column("due_date")

    op.drop_index("ix_fin_adj_business_date", table_name="financial_adjustments")
    op.drop_index(
        "ix_financial_adjustments_business_id", table_name="financial_adjustments"
    )
    op.drop_table("financial_adjustments")

    op.drop_index(
        "uq_exp_payments_business_idempotency", table_name="expense_payments"
    )
    op.drop_index("ix_exp_payments_expense_id", table_name="expense_payments")
    op.drop_index("ix_expense_payments_business_id", table_name="expense_payments")
    op.drop_table("expense_payments")

    op.drop_index(
        "uq_expense_records_business_idempotency", table_name="expense_records"
    )
    op.drop_index("ix_expense_records_business_date", table_name="expense_records")
    op.drop_index("ix_expense_records_business_id", table_name="expense_records")
    op.drop_table("expense_records")

    op.drop_index("uq_active_exp_category_name", table_name="expense_categories")
    op.drop_index(
        "ix_expense_categories_business_id", table_name="expense_categories"
    )
    op.drop_table("expense_categories")

    op.drop_index("uq_income_records_business_idempotency", table_name="income_records")
    op.drop_index("ix_income_records_business_date", table_name="income_records")
    op.drop_index("ix_income_records_business_id", table_name="income_records")
    op.drop_table("income_records")

    op.drop_index("uq_active_inc_category_name", table_name="income_categories")
    op.drop_index("ix_income_categories_business_id", table_name="income_categories")
    op.drop_table("income_categories")

    op.drop_index("uq_transfers_business_idempotency", table_name="account_transfers")
    op.drop_index("ix_transfers_business_date", table_name="account_transfers")
    op.drop_index("ix_account_transfers_business_id", table_name="account_transfers")
    op.drop_table("account_transfers")

    op.drop_index("uq_active_fin_account_name", table_name="financial_accounts")
    op.drop_index("ix_fin_accounts_business_type", table_name="financial_accounts")
    op.drop_index(
        "ix_financial_accounts_business_id", table_name="financial_accounts"
    )
    op.drop_table("financial_accounts")
