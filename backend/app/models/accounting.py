"""Double-entry accounting foundation: Chart of Accounts, Journal Entries, and Financial Periods."""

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
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, TimestampMixin, UUIDPrimaryKeyMixin, utc_now
from app.permissions.constants import (
    VALID_COA_ACCOUNT_TYPES,
    VALID_JOURNAL_STATUSES,
    VALID_PERIOD_STATUSES,
)

_COA_TYPE_SQL = ", ".join(f"'{t}'" for t in VALID_COA_ACCOUNT_TYPES)
_JOURNAL_STATUS_SQL = ", ".join(f"'{s}'" for s in VALID_JOURNAL_STATUSES)
_PERIOD_STATUS_SQL = ", ".join(f"'{s}'" for s in VALID_PERIOD_STATUSES)


class ChartOfAccount(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Business-scoped general ledger account in the Chart of Accounts."""

    __tablename__ = "chart_of_accounts"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    code: Mapped[str] = mapped_column(String(20), nullable=False)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    account_type: Mapped[str] = mapped_column(String(20), nullable=False)
    normal_balance: Mapped[str] = mapped_column(String(10), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    is_system: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_coa_business_id_id"),
        UniqueConstraint("business_id", "code", name="uq_coa_business_code"),
        CheckConstraint(
            f"account_type IN ({_COA_TYPE_SQL})", name="coa_account_type_valid"
        ),
        CheckConstraint(
            "normal_balance IN ('debit', 'credit')",
            name="coa_normal_balance_valid",
        ),
        Index("ix_coa_business_type_active", "business_id", "account_type", "is_active"),
    )


class FinancialPeriod(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Accounting period (monthly or yearly) supporting open, closed, and locked states."""

    __tablename__ = "financial_periods"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    name: Mapped[str] = mapped_column(String(80), nullable=False)
    period_type: Mapped[str] = mapped_column(String(20), nullable=False, default="monthly")
    start_date: Mapped[date] = mapped_column(Date, nullable=False)
    end_date: Mapped[date] = mapped_column(Date, nullable=False)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="open")
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    closed_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True,
    )
    closed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )

    closed_by = relationship("User", foreign_keys=[closed_by_user_id])

    __table_args__ = (
        UniqueConstraint(
            "business_id", "id", name="uq_financial_periods_business_id_id"
        ),
        UniqueConstraint(
            "business_id",
            "period_type",
            "start_date",
            "end_date",
            name="uq_financial_periods_range",
        ),
        CheckConstraint(
            "period_type IN ('monthly', 'yearly')", name="period_type_valid"
        ),
        CheckConstraint(
            f"status IN ({_PERIOD_STATUS_SQL})", name="period_status_valid"
        ),
        CheckConstraint("end_date >= start_date", name="period_dates_valid"),
        Index("ix_financial_periods_business_dates", "business_id", "start_date", "end_date"),
    )


class JournalEntry(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Balanced double-entry journal header."""

    __tablename__ = "journal_entries"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    entry_number: Mapped[str] = mapped_column(String(40), nullable=False)
    entry_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    description: Mapped[str] = mapped_column(String(300), nullable=False)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="draft")
    source_type: Mapped[str | None] = mapped_column(String(50), nullable=True)
    source_id: Mapped[uuid.UUID | None] = mapped_column(Uuid(as_uuid=True), nullable=True)
    source_event: Mapped[str | None] = mapped_column(String(60), nullable=True)
    reversed_entry_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    financial_period_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True
    )
    idempotency_key: Mapped[str | None] = mapped_column(String(120), nullable=True)
    total_debit: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    total_credit: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    posted_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True,
    )
    posted_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )

    created_by = relationship("User", foreign_keys=[created_by_user_id])
    posted_by = relationship("User", foreign_keys=[posted_by_user_id])
    lines = relationship(
        "JournalEntryLine",
        back_populates="journal_entry",
        foreign_keys="JournalEntryLine.journal_entry_id",
        order_by="JournalEntryLine.created_at.asc()",
    )

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_journal_entries_business_id_id"),
        UniqueConstraint(
            "business_id", "entry_number", name="uq_journal_entries_business_number"
        ),
        ForeignKeyConstraint(
            ["business_id", "reversed_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            ondelete="RESTRICT",
            name="fk_journal_entries_same_business_reversal",
        ),
        ForeignKeyConstraint(
            ["business_id", "financial_period_id"],
            ["financial_periods.business_id", "financial_periods.id"],
            ondelete="RESTRICT",
            name="fk_journal_entries_same_business_period",
        ),
        CheckConstraint(
            f"status IN ({_JOURNAL_STATUS_SQL})", name="journal_status_valid"
        ),
        CheckConstraint("total_debit >= 0", name="journal_debit_non_negative"),
        CheckConstraint("total_credit >= 0", name="journal_credit_non_negative"),
        CheckConstraint(
            "status = 'draft' OR total_debit = total_credit",
            name="posted_journal_balanced",
        ),
        Index(
            "uq_journal_entries_business_idempotency",
            business_id,
            idempotency_key,
            unique=True,
            postgresql_where=text("idempotency_key IS NOT NULL"),
            sqlite_where=text("idempotency_key IS NOT NULL"),
        ),
        Index(
            "uq_journal_entries_source_event",
            business_id,
            source_type,
            source_id,
            source_event,
            unique=True,
            postgresql_where=text(
                "source_type IS NOT NULL AND source_id IS NOT NULL AND source_event IS NOT NULL"
            ),
            sqlite_where=text(
                "source_type IS NOT NULL AND source_id IS NOT NULL AND source_event IS NOT NULL"
            ),
        ),
        Index("ix_journal_entries_business_date", "business_id", "entry_date"),
        Index("ix_journal_entries_source", "business_id", "source_type", "source_id"),
    )


class JournalEntryLine(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Single debit or credit line within a JournalEntry."""

    __tablename__ = "journal_entry_lines"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    journal_entry_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True), nullable=False
    )
    account_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    description: Mapped[str | None] = mapped_column(String(250), nullable=True)
    debit_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    credit_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    partner_type: Mapped[str | None] = mapped_column(String(20), nullable=True)
    partner_id: Mapped[uuid.UUID | None] = mapped_column(Uuid(as_uuid=True), nullable=True)

    journal_entry = relationship(
        "JournalEntry",
        back_populates="lines",
        foreign_keys=[journal_entry_id],
    )
    account = relationship(
        "ChartOfAccount",
        foreign_keys=[account_id],
        primaryjoin="JournalEntryLine.account_id == ChartOfAccount.id",
    )

    __table_args__ = (
        ForeignKeyConstraint(
            ["business_id", "journal_entry_id"],
            ["journal_entries.business_id", "journal_entries.id"],
            ondelete="RESTRICT",
            name="fk_journal_lines_same_business_entry",
        ),
        ForeignKeyConstraint(
            ["business_id", "account_id"],
            ["chart_of_accounts.business_id", "chart_of_accounts.id"],
            ondelete="RESTRICT",
            name="fk_journal_lines_same_business_account",
        ),
        CheckConstraint(
            "(debit_amount > 0 AND credit_amount = 0) OR (credit_amount > 0 AND debit_amount = 0)",
            name="journal_line_single_side_positive",
        ),
        Index("ix_journal_lines_entry_id", "journal_entry_id"),
        Index("ix_journal_lines_account_id", "business_id", "account_id"),
    )
