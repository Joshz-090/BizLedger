"""Financial management ORM models: Accounts, Transfers, Income, Expenses, and Adjustments."""

from datetime import date, datetime
from decimal import Decimal
import uuid

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    Uuid,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, TimestampMixin, UUIDPrimaryKeyMixin, utc_now
from app.permissions.constants import (
    VALID_FIN_ACCOUNT_TYPES,
    VALID_PAYMENT_METHODS,
    VALID_PAYMENT_RECORD_STATUSES,
    VALID_PAYMENT_STATUSES,
)

_FIN_ACC_TYPE_SQL = ", ".join(f"'{t}'" for t in VALID_FIN_ACCOUNT_TYPES)
_PAYMENT_METHOD_SQL = ", ".join(f"'{m}'" for m in VALID_PAYMENT_METHODS)
_PAYMENT_STATUS_SQL = ", ".join(f"'{s}'" for s in VALID_PAYMENT_STATUSES)
_PAYMENT_REC_STATUS_SQL = ", ".join(f"'{s}'" for s in VALID_PAYMENT_RECORD_STATUSES)


class FinancialAccount(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Business cash, bank, or mobile money account linked to a CoA asset account."""

    __tablename__ = "financial_accounts"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    coa_account_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), nullable=False
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    account_type: Mapped[str] = mapped_column(String(30), nullable=False)
    currency: Mapped[str] = mapped_column(String(3), nullable=False, default="ETB")
    opening_balance: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    current_balance: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    is_default: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True,
    )

    coa_account = relationship(
        "ChartOfAccount",
        foreign_keys=[coa_account_id],
        primaryjoin="FinancialAccount.coa_account_id == ChartOfAccount.id",
    )

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_fin_accounts_business_id_id"),
        ForeignKeyConstraint(
            ["business_id", "coa_account_id"],
            ["chart_of_accounts.business_id", "chart_of_accounts.id"],
            ondelete="RESTRICT",
            name="fk_fin_accounts_same_business_coa",
        ),
        CheckConstraint(
            f"account_type IN ({_FIN_ACC_TYPE_SQL})", name="fin_account_type_valid"
        ),
        Index(
            "uq_active_fin_account_name",
            business_id,
            func.lower(name),
            unique=True,
            postgresql_where=text("is_active = true"),
            sqlite_where=text("is_active = 1"),
        ),
        Index("ix_fin_accounts_business_type", "business_id", "account_type", "is_active"),
    )


class AccountTransfer(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Internal fund transfer between two financial accounts (not revenue or expense)."""

    __tablename__ = "account_transfers"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    transfer_number: Mapped[str] = mapped_column(String(40), nullable=False)
    from_account_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), nullable=False
    )
    to_account_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    currency: Mapped[str] = mapped_column(String(3), nullable=False, default="ETB")
    transfer_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    reference_number: Mapped[str | None] = mapped_column(String(100), nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="posted")
    idempotency_key: Mapped[str | None] = mapped_column(String(100), nullable=True)
    journal_entry_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )

    from_account = relationship(
        "FinancialAccount",
        foreign_keys=[from_account_id],
        primaryjoin="AccountTransfer.from_account_id == FinancialAccount.id",
    )
    to_account = relationship(
        "FinancialAccount",
        foreign_keys=[to_account_id],
        primaryjoin="AccountTransfer.to_account_id == FinancialAccount.id",
    )
    created_by = relationship("User", foreign_keys=[created_by_user_id])

    __table_args__ = (
        UniqueConstraint(
            "business_id", "transfer_number", name="uq_transfers_business_number"
        ),
        ForeignKeyConstraint(
            ["business_id", "from_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_transfers_same_business_from_acc",
        ),
        ForeignKeyConstraint(
            ["business_id", "to_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_transfers_same_business_to_acc",
        ),
        ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            ondelete="RESTRICT",
            name="fk_transfers_same_business_je",
        ),
        CheckConstraint("from_account_id <> to_account_id", name="transfer_distinct_accounts"),
        CheckConstraint("amount > 0", name="transfer_amount_positive"),
        CheckConstraint("status IN ('posted', 'reversed')", name="transfer_status_valid"),
        Index(
            "uq_transfers_business_idempotency",
            business_id,
            idempotency_key,
            unique=True,
            postgresql_where=text("idempotency_key IS NOT NULL"),
            sqlite_where=text("idempotency_key IS NOT NULL"),
        ),
        Index("ix_transfers_business_date", "business_id", "transfer_date"),
    )


class IncomeCategory(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Non-sale income category mapped to a revenue CoA account."""

    __tablename__ = "income_categories"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    coa_account_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), nullable=False
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_inc_categories_business_id_id"),
        ForeignKeyConstraint(
            ["business_id", "coa_account_id"],
            ["chart_of_accounts.business_id", "chart_of_accounts.id"],
            ondelete="RESTRICT",
            name="fk_inc_categories_same_business_coa",
        ),
        Index(
            "uq_active_inc_category_name",
            business_id,
            func.lower(name),
            unique=True,
            postgresql_where=text("is_active = true"),
            sqlite_where=text("is_active = 1"),
        ),
    )


class IncomeRecord(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Non-sale income record (never duplicates sales revenue)."""

    __tablename__ = "income_records"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    reference_number: Mapped[str] = mapped_column(String(40), nullable=False)
    category_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    financial_account_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    description: Mapped[str] = mapped_column(String(300), nullable=False)
    amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    currency: Mapped[str] = mapped_column(String(3), nullable=False, default="ETB")
    income_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    payment_method: Mapped[str] = mapped_column(String(30), nullable=False, default="cash")
    external_reference: Mapped[str | None] = mapped_column(String(100), nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    attachment_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="posted")
    idempotency_key: Mapped[str | None] = mapped_column(String(100), nullable=True)
    journal_entry_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )

    category = relationship(
        "IncomeCategory",
        foreign_keys=[category_id],
        primaryjoin="IncomeRecord.category_id == IncomeCategory.id",
    )
    financial_account = relationship(
        "FinancialAccount",
        foreign_keys=[financial_account_id],
        primaryjoin="IncomeRecord.financial_account_id == FinancialAccount.id",
    )
    created_by = relationship("User", foreign_keys=[created_by_user_id])

    __table_args__ = (
        UniqueConstraint(
            "business_id", "reference_number", name="uq_income_records_business_ref"
        ),
        ForeignKeyConstraint(
            ["business_id", "category_id"],
            ["income_categories.business_id", "income_categories.id"],
            ondelete="RESTRICT",
            name="fk_income_same_business_cat",
        ),
        ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_income_same_business_acc",
        ),
        ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            ondelete="RESTRICT",
            name="fk_income_same_business_je",
        ),
        CheckConstraint("amount > 0", name="income_amount_positive"),
        CheckConstraint(
            f"payment_method IN ({_PAYMENT_METHOD_SQL})", name="income_method_valid"
        ),
        CheckConstraint(
            "status IN ('draft', 'posted', 'cancelled')", name="income_status_valid"
        ),
        Index(
            "uq_income_records_business_idempotency",
            business_id,
            idempotency_key,
            unique=True,
            postgresql_where=text("idempotency_key IS NOT NULL"),
            sqlite_where=text("idempotency_key IS NOT NULL"),
        ),
        Index("ix_income_records_business_date", "business_id", "income_date"),
    )


class ExpenseCategory(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Operating expense category mapped to an expense CoA account."""

    __tablename__ = "expense_categories"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    coa_account_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), nullable=False
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_exp_categories_business_id_id"),
        ForeignKeyConstraint(
            ["business_id", "coa_account_id"],
            ["chart_of_accounts.business_id", "chart_of_accounts.id"],
            ondelete="RESTRICT",
            name="fk_exp_categories_same_business_coa",
        ),
        Index(
            "uq_active_exp_category_name",
            business_id,
            func.lower(name),
            unique=True,
            postgresql_where=text("is_active = true"),
            sqlite_where=text("is_active = 1"),
        ),
    )


class ExpenseRecord(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Operating expense record supporting draft, paid, partial, and unpaid bills."""

    __tablename__ = "expense_records"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    reference_number: Mapped[str] = mapped_column(String(40), nullable=False)
    category_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    financial_account_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    supplier_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    payee_name: Mapped[str | None] = mapped_column(String(150), nullable=True)
    description: Mapped[str] = mapped_column(String(300), nullable=False)
    amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    amount_paid: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    outstanding_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    currency: Mapped[str] = mapped_column(String(3), nullable=False, default="ETB")
    expense_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    due_date: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    payment_method: Mapped[str] = mapped_column(String(30), nullable=False, default="cash")
    payment_status: Mapped[str] = mapped_column(
        String(20), nullable=False, default="unpaid"
    )
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="posted")
    external_reference: Mapped[str | None] = mapped_column(String(100), nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    attachment_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    idempotency_key: Mapped[str | None] = mapped_column(String(100), nullable=True)
    journal_entry_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )

    category = relationship(
        "ExpenseCategory",
        foreign_keys=[category_id],
        primaryjoin="ExpenseRecord.category_id == ExpenseCategory.id",
    )
    financial_account = relationship(
        "FinancialAccount",
        foreign_keys=[financial_account_id],
        primaryjoin="ExpenseRecord.financial_account_id == FinancialAccount.id",
    )
    supplier = relationship(
        "Supplier",
        foreign_keys=[supplier_id],
        primaryjoin="ExpenseRecord.supplier_id == Supplier.id",
    )
    created_by = relationship("User", foreign_keys=[created_by_user_id])
    payments = relationship(
        "ExpensePayment",
        back_populates="expense",
        foreign_keys="ExpensePayment.expense_id",
        order_by="ExpensePayment.payment_date.desc()",
    )

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_expense_records_business_id_id"),
        UniqueConstraint(
            "business_id", "reference_number", name="uq_expense_records_business_ref"
        ),
        ForeignKeyConstraint(
            ["business_id", "category_id"],
            ["expense_categories.business_id", "expense_categories.id"],
            ondelete="RESTRICT",
            name="fk_expense_same_business_cat",
        ),
        ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_expense_same_business_acc",
        ),
        ForeignKeyConstraint(
            ["business_id", "supplier_id"],
            ["suppliers.business_id", "suppliers.id"],
            ondelete="RESTRICT",
            name="fk_expense_same_business_supplier",
        ),
        ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            ondelete="RESTRICT",
            name="fk_expense_same_business_je",
        ),
        CheckConstraint("amount > 0", name="expense_amount_positive"),
        CheckConstraint("amount_paid >= 0", name="expense_paid_non_negative"),
        CheckConstraint(
            "outstanding_amount >= 0", name="expense_outstanding_non_negative"
        ),
        CheckConstraint(
            f"payment_method IN ({_PAYMENT_METHOD_SQL})", name="expense_method_valid"
        ),
        CheckConstraint(
            f"payment_status IN ({_PAYMENT_STATUS_SQL})",
            name="expense_pay_status_valid",
        ),
        CheckConstraint(
            "status IN ('draft', 'posted', 'cancelled')", name="expense_status_valid"
        ),
        Index(
            "uq_expense_records_business_idempotency",
            business_id,
            idempotency_key,
            unique=True,
            postgresql_where=text("idempotency_key IS NOT NULL"),
            sqlite_where=text("idempotency_key IS NOT NULL"),
        ),
        Index("ix_expense_records_business_date", "business_id", "expense_date"),
    )


class ExpensePayment(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Payment recorded against a posted unpaid/partial operating expense."""

    __tablename__ = "expense_payments"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    expense_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    financial_account_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), nullable=False
    )
    amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    payment_method: Mapped[str] = mapped_column(String(30), nullable=False, default="cash")
    payment_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    reference_number: Mapped[str | None] = mapped_column(String(100), nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="posted")
    idempotency_key: Mapped[str | None] = mapped_column(String(100), nullable=True)
    recorded_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )

    expense = relationship(
        "ExpenseRecord",
        back_populates="payments",
        foreign_keys=[expense_id],
    )
    financial_account = relationship(
        "FinancialAccount",
        foreign_keys=[financial_account_id],
        primaryjoin="ExpensePayment.financial_account_id == FinancialAccount.id",
    )
    recorded_by = relationship("User", foreign_keys=[recorded_by_user_id])

    __table_args__ = (
        ForeignKeyConstraint(
            ["business_id", "expense_id"],
            ["expense_records.business_id", "expense_records.id"],
            ondelete="RESTRICT",
            name="fk_exp_payments_same_business_exp",
        ),
        ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_exp_payments_same_business_acc",
        ),
        CheckConstraint("amount > 0", name="exp_payment_amount_positive"),
        CheckConstraint(
            f"payment_method IN ({_PAYMENT_METHOD_SQL})", name="exp_pay_method_valid"
        ),
        CheckConstraint(
            f"status IN ({_PAYMENT_REC_STATUS_SQL})", name="exp_pay_rec_status_valid"
        ),
        Index(
            "uq_exp_payments_business_idempotency",
            business_id,
            idempotency_key,
            unique=True,
            postgresql_where=text("idempotency_key IS NOT NULL"),
            sqlite_where=text("idempotency_key IS NOT NULL"),
        ),
        Index("ix_exp_payments_expense_id", "expense_id"),
    )


class FinancialAdjustment(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Audited debt credit/debit note or financial account reconciliation."""

    __tablename__ = "financial_adjustments"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    reference_number: Mapped[str] = mapped_column(String(40), nullable=False)
    adjustment_type: Mapped[str] = mapped_column(String(40), nullable=False)
    customer_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    supplier_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    financial_account_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    adjustment_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    reason: Mapped[str] = mapped_column(String(300), nullable=False)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    journal_entry_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )

    created_by = relationship("User", foreign_keys=[created_by_user_id])

    __table_args__ = (
        UniqueConstraint(
            "business_id", "reference_number", name="uq_fin_adj_business_ref"
        ),
        ForeignKeyConstraint(
            ["business_id", "customer_id"],
            ["customers.business_id", "customers.id"],
            ondelete="RESTRICT",
            name="fk_fin_adj_same_business_cust",
        ),
        ForeignKeyConstraint(
            ["business_id", "supplier_id"],
            ["suppliers.business_id", "suppliers.id"],
            ondelete="RESTRICT",
            name="fk_fin_adj_same_business_sup",
        ),
        ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_fin_adj_same_business_acc",
        ),
        ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            ondelete="RESTRICT",
            name="fk_fin_adj_same_business_je",
        ),
        CheckConstraint("amount > 0", name="fin_adj_amount_positive"),
        CheckConstraint(
            "adjustment_type IN ('customer_credit', 'customer_debit', 'supplier_credit', 'supplier_debit', 'account_reconciliation_in', 'account_reconciliation_out')",
            name="fin_adj_type_valid",
        ),
        Index("ix_fin_adj_business_date", "business_id", "adjustment_date"),
    )


class CashClosing(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """End-of-day cash/account register reconciliation and variance record."""

    __tablename__ = "cash_closings"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    reference_number: Mapped[str] = mapped_column(String(40), nullable=False)
    financial_account_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), nullable=False
    )
    closing_date: Mapped[date] = mapped_column(Date, nullable=False)
    opening_balance: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    cash_inflows_today: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    cash_outflows_today: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    expected_balance: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    counted_balance: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    variance_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="completed")
    idempotency_key: Mapped[str | None] = mapped_column(String(100), nullable=True)
    journal_entry_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    closed_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    closed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )

    financial_account = relationship(
        "FinancialAccount",
        foreign_keys=[financial_account_id],
        primaryjoin="CashClosing.financial_account_id == FinancialAccount.id",
    )
    closed_by = relationship("User", foreign_keys=[closed_by_user_id])

    __table_args__ = (
        UniqueConstraint(
            "business_id", "reference_number", name="uq_cash_closings_business_ref"
        ),
        ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_cash_closings_same_business_acc",
        ),
        ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            ondelete="RESTRICT",
            name="fk_cash_closings_same_business_je",
        ),
        CheckConstraint("counted_balance >= 0", name="cash_closing_counted_non_neg"),
        CheckConstraint("status IN ('completed')", name="cash_closing_status_valid"),
        Index(
            "uq_cash_closings_business_idempotency",
            business_id,
            idempotency_key,
            unique=True,
            postgresql_where=text("idempotency_key IS NOT NULL"),
            sqlite_where=text("idempotency_key IS NOT NULL"),
        ),
        Index(
            "ix_cash_closings_business_date",
            "business_id",
            "closing_date",
            "closed_at",
        ),
    )
