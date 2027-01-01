"""Pydantic schemas for Financial Accounts, Transfers, Income, Expenses, Debt & Adjustments."""

from datetime import date, datetime
from decimal import Decimal
from typing import Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field, field_validator


def _clean_optional(value: str | None) -> str | None:
    if value is None:
        return None
    cleaned = value.strip()
    return cleaned or None


FinAccountType = Literal["cash", "bank", "mobile_money", "other"]
PayMethodType = Literal["cash", "bank_transfer", "mobile_money", "other"]


class FinancialAccountCreateRequest(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    account_type: FinAccountType
    opening_balance: Decimal = Field(default=Decimal("0.00"), ge=Decimal("0"))
    is_default: bool = False
    notes: str | None = Field(default=None, max_length=500)
    idempotency_key: str | None = Field(default=None, max_length=100)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        cleaned = value.strip()
        if len(cleaned) < 2:
            raise ValueError("Account name is required")
        return cleaned

    @field_validator("notes", "idempotency_key")
    @classmethod
    def clean_opt(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class FinancialAccountUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=120)
    is_default: bool | None = None
    is_active: bool | None = None
    notes: str | None = Field(default=None, max_length=500)


class FinancialAccountResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    coa_account_id: uuid.UUID
    name: str
    account_type: str
    currency: str
    opening_balance: Decimal
    current_balance: Decimal
    is_default: bool
    is_active: bool
    notes: str | None
    created_at: datetime
    updated_at: datetime


class AccountLedgerEntryResponse(BaseModel):
    journal_entry_id: uuid.UUID
    entry_number: str
    entry_date: datetime
    description: str
    source_type: str | None
    debit_amount: Decimal
    credit_amount: Decimal
    net_effect: Decimal


class AccountTransferCreateRequest(BaseModel):
    from_account_id: uuid.UUID
    to_account_id: uuid.UUID
    amount: Decimal = Field(gt=Decimal("0"))
    transfer_date: datetime | None = None
    reference_number: str | None = Field(default=None, max_length=100)
    notes: str | None = Field(default=None, max_length=500)
    idempotency_key: str | None = Field(default=None, max_length=100)


class AccountTransferResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    transfer_number: str
    from_account_id: uuid.UUID
    from_account_name: str | None = None
    to_account_id: uuid.UUID
    to_account_name: str | None = None
    amount: Decimal
    currency: str
    transfer_date: datetime
    reference_number: str | None
    notes: str | None
    status: str
    journal_entry_id: uuid.UUID | None
    created_at: datetime


class IncomeCategoryCreateRequest(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    description: str | None = Field(default=None, max_length=500)
    coa_account_id: uuid.UUID | None = None


class IncomeCategoryResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    coa_account_id: uuid.UUID
    name: str
    description: str | None
    is_active: bool
    created_at: datetime


class IncomeCreateRequest(BaseModel):
    category_id: uuid.UUID
    financial_account_id: uuid.UUID | None = None
    description: str = Field(min_length=2, max_length=300)
    amount: Decimal = Field(gt=Decimal("0"))
    income_date: datetime | None = None
    payment_method: PayMethodType = "cash"
    external_reference: str | None = Field(default=None, max_length=100)
    notes: str | None = Field(default=None, max_length=1000)
    attachment_url: str | None = Field(default=None, max_length=500)
    status: Literal["draft", "posted"] = "posted"
    idempotency_key: str | None = Field(default=None, max_length=100)


class IncomeUpdateRequest(BaseModel):
    category_id: uuid.UUID | None = None
    financial_account_id: uuid.UUID | None = None
    description: str | None = Field(default=None, min_length=2, max_length=300)
    amount: Decimal | None = Field(default=None, gt=Decimal("0"))
    income_date: datetime | None = None
    payment_method: PayMethodType | None = None
    external_reference: str | None = Field(default=None, max_length=100)
    notes: str | None = Field(default=None, max_length=1000)
    status: Literal["draft", "posted", "cancelled"] | None = None


class IncomeResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    reference_number: str
    category_id: uuid.UUID
    category_name: str | None = None
    financial_account_id: uuid.UUID | None
    financial_account_name: str | None = None
    description: str
    amount: Decimal
    currency: str
    income_date: datetime
    payment_method: str
    external_reference: str | None
    notes: str | None
    attachment_url: str | None
    status: str
    journal_entry_id: uuid.UUID | None
    created_at: datetime


class ExpenseCategoryCreateRequest(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    description: str | None = Field(default=None, max_length=500)
    coa_account_id: uuid.UUID | None = None


class ExpenseCategoryResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    coa_account_id: uuid.UUID
    name: str
    description: str | None
    is_active: bool
    created_at: datetime


class ExpenseCreateRequest(BaseModel):
    category_id: uuid.UUID
    financial_account_id: uuid.UUID | None = None
    supplier_id: uuid.UUID | None = None
    payee_name: str | None = Field(default=None, max_length=150)
    description: str = Field(min_length=2, max_length=300)
    amount: Decimal = Field(gt=Decimal("0"))
    expense_date: datetime | None = None
    due_date: datetime | None = None
    payment_method: PayMethodType = "cash"
    is_paid: bool = True
    paid_amount: Decimal | None = Field(default=None, ge=Decimal("0"))
    external_reference: str | None = Field(default=None, max_length=100)
    notes: str | None = Field(default=None, max_length=1000)
    attachment_url: str | None = Field(default=None, max_length=500)
    status: Literal["draft", "posted"] = "posted"
    idempotency_key: str | None = Field(default=None, max_length=100)


class ExpenseUpdateRequest(BaseModel):
    category_id: uuid.UUID | None = None
    financial_account_id: uuid.UUID | None = None
    payee_name: str | None = Field(default=None, max_length=150)
    description: str | None = Field(default=None, min_length=2, max_length=300)
    amount: Decimal | None = Field(default=None, gt=Decimal("0"))
    expense_date: datetime | None = None
    due_date: datetime | None = None
    payment_method: PayMethodType | None = None
    notes: str | None = Field(default=None, max_length=1000)
    status: Literal["draft", "posted", "cancelled"] | None = None


class ExpensePaymentCreateRequest(BaseModel):
    amount: Decimal = Field(gt=Decimal("0"))
    financial_account_id: uuid.UUID | None = None
    payment_method: PayMethodType = "cash"
    payment_date: datetime | None = None
    reference_number: str | None = Field(default=None, max_length=100)
    notes: str | None = Field(default=None, max_length=500)
    idempotency_key: str | None = Field(default=None, max_length=100)


class ExpensePaymentResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    expense_id: uuid.UUID
    financial_account_id: uuid.UUID
    amount: Decimal
    payment_method: str
    payment_date: datetime
    reference_number: str | None
    notes: str | None
    status: str
    created_at: datetime


class ExpenseResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    reference_number: str
    category_id: uuid.UUID
    category_name: str | None = None
    financial_account_id: uuid.UUID | None
    financial_account_name: str | None = None
    supplier_id: uuid.UUID | None
    payee_name: str | None
    description: str
    amount: Decimal
    amount_paid: Decimal
    outstanding_amount: Decimal
    currency: str
    expense_date: datetime
    due_date: datetime | None
    payment_method: str
    payment_status: str
    status: str
    external_reference: str | None
    notes: str | None
    attachment_url: str | None
    journal_entry_id: uuid.UUID | None
    payments: list[ExpensePaymentResponse] = Field(default_factory=list)
    created_at: datetime


class FinancialAdjustmentCreateRequest(BaseModel):
    adjustment_type: Literal[
        "customer_credit",
        "customer_debit",
        "supplier_credit",
        "supplier_debit",
        "account_reconciliation_in",
        "account_reconciliation_out",
    ]
    customer_id: uuid.UUID | None = None
    supplier_id: uuid.UUID | None = None
    financial_account_id: uuid.UUID | None = None
    amount: Decimal = Field(gt=Decimal("0"))
    adjustment_date: datetime | None = None
    reason: str = Field(min_length=2, max_length=300)
    notes: str | None = Field(default=None, max_length=500)


class FinancialAdjustmentResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    reference_number: str
    adjustment_type: str
    customer_id: uuid.UUID | None
    supplier_id: uuid.UUID | None
    financial_account_id: uuid.UUID | None
    amount: Decimal
    adjustment_date: datetime
    reason: str
    notes: str | None
    journal_entry_id: uuid.UUID | None
    created_at: datetime


class PartnerDebtStatementLine(BaseModel):
    date: datetime
    entry_type: str
    reference: str
    description: str
    charge_amount: Decimal
    payment_credit_amount: Decimal
    running_balance: Decimal
    is_overdue: bool = False


class PartnerDebtStatementResponse(BaseModel):
    business_id: uuid.UUID
    partner_id: uuid.UUID
    partner_name: str
    partner_kind: Literal["customer", "supplier"]
    currency: str
    opening_balance: Decimal
    total_billed: Decimal
    total_paid_or_credited: Decimal
    closing_balance: Decimal
    overdue_balance: Decimal
    lines: list[PartnerDebtStatementLine]


class DebtAgingBucket(BaseModel):
    current: Decimal
    days_1_30: Decimal
    days_31_60: Decimal
    days_61_90: Decimal
    days_over_90: Decimal
    total: Decimal


class PartnerAgingRow(BaseModel):
    partner_id: uuid.UUID
    partner_name: str
    phone: str | None
    buckets: DebtAgingBucket


class DebtAgingReportResponse(BaseModel):
    business_id: uuid.UUID
    partner_kind: Literal["customer", "supplier"]
    currency: str
    as_of: datetime
    totals: DebtAgingBucket
    partners: list[PartnerAgingRow]


class FinanceSummaryResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    total_cash_and_bank: Decimal
    cash_balance: Decimal
    bank_balance: Decimal
    mobile_money_balance: Decimal
    total_receivables: Decimal
    total_payables: Decimal
    unpaid_expenses_total: Decimal
    total_other_income: Decimal
    total_operating_expenses: Decimal
    accounts: list[FinancialAccountResponse]


class CashClosingPreviewResponse(BaseModel):
    business_id: uuid.UUID
    financial_account_id: uuid.UUID
    financial_account_name: str
    account_type: str
    currency: str
    closing_date: date
    opening_balance: Decimal
    cash_inflows_today: Decimal
    cash_outflows_today: Decimal
    expected_balance: Decimal
    already_closed_today: bool = False
    last_closing_at: datetime | None = None


class CashClosingCreateRequest(BaseModel):
    financial_account_id: uuid.UUID | None = None
    closing_date: date | None = None
    counted_balance: Decimal = Field(ge=Decimal("0"))
    notes: str | None = Field(default=None, max_length=500)
    idempotency_key: str | None = Field(default=None, max_length=100)

    @field_validator("notes", "idempotency_key")
    @classmethod
    def clean_opt(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class CashClosingResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    reference_number: str
    financial_account_id: uuid.UUID
    financial_account_name: str | None = None
    closing_date: date
    opening_balance: Decimal
    cash_inflows_today: Decimal
    cash_outflows_today: Decimal
    expected_balance: Decimal
    counted_balance: Decimal
    variance_amount: Decimal
    currency: str = "ETB"
    notes: str | None
    status: str
    journal_entry_id: uuid.UUID | None
    closed_by_user_id: uuid.UUID
    closed_by_name: str | None = None
    closed_at: datetime
    created_at: datetime
