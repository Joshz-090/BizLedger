"""Pydantic schemas for Chart of Accounts, Journal Entries, and Financial Periods."""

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


CoAAccountType = Literal["asset", "liability", "equity", "revenue", "cogs", "expense"]


class ChartOfAccountCreateRequest(BaseModel):
    code: str = Field(min_length=2, max_length=20)
    name: str = Field(min_length=2, max_length=120)
    account_type: CoAAccountType
    description: str | None = Field(default=None, max_length=500)

    @field_validator("code", "name")
    @classmethod
    def clean_req(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Field cannot be blank")
        return cleaned

    @field_validator("description")
    @classmethod
    def clean_opt(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class ChartOfAccountUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=120)
    description: str | None = Field(default=None, max_length=500)
    is_active: bool | None = None

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Account name cannot be blank")
        return cleaned

    @field_validator("description")
    @classmethod
    def clean_opt(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class ChartOfAccountResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    code: str
    name: str
    account_type: str
    normal_balance: str
    description: str | None
    is_system: bool
    is_active: bool
    balance: Decimal = Decimal("0.00")
    created_at: datetime
    updated_at: datetime


class JournalLineInput(BaseModel):
    account_id: uuid.UUID
    debit_amount: Decimal = Field(default=Decimal("0.00"), ge=Decimal("0"))
    credit_amount: Decimal = Field(default=Decimal("0.00"), ge=Decimal("0"))
    description: str | None = Field(default=None, max_length=250)

    @field_validator("description")
    @classmethod
    def clean_opt(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class JournalEntryCreateRequest(BaseModel):
    entry_date: datetime | None = None
    description: str = Field(min_length=2, max_length=300)
    status: Literal["draft", "posted"] = "posted"
    idempotency_key: str | None = Field(default=None, max_length=120)
    lines: list[JournalLineInput] = Field(min_length=2, max_length=100)

    @field_validator("description")
    @classmethod
    def clean_desc(cls, value: str) -> str:
        cleaned = value.strip()
        if len(cleaned) < 2:
            raise ValueError("Description is required")
        return cleaned

    @field_validator("idempotency_key")
    @classmethod
    def clean_opt(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class JournalEntryReverseRequest(BaseModel):
    reason: str = Field(min_length=2, max_length=300)

    @field_validator("reason")
    @classmethod
    def clean_reason(cls, value: str) -> str:
        cleaned = value.strip()
        if len(cleaned) < 2:
            raise ValueError("Reversal reason is required")
        return cleaned


class JournalLineResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    account_id: uuid.UUID
    account_code: str | None = None
    account_name: str | None = None
    description: str | None
    debit_amount: Decimal
    credit_amount: Decimal
    partner_type: str | None = None
    partner_id: uuid.UUID | None = None


class JournalEntryResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    entry_number: str
    entry_date: datetime
    description: str
    status: str
    source_type: str | None
    source_id: uuid.UUID | None
    source_event: str | None
    reversed_entry_id: uuid.UUID | None
    financial_period_id: uuid.UUID | None
    total_debit: Decimal
    total_credit: Decimal
    created_by_user_id: uuid.UUID
    posted_at: datetime | None
    lines: list[JournalLineResponse] = Field(default_factory=list)
    created_at: datetime


class FinancialPeriodCreateRequest(BaseModel):
    name: str = Field(min_length=2, max_length=80)
    period_type: Literal["monthly", "yearly"] = "monthly"
    start_date: date
    end_date: date
    notes: str | None = Field(default=None, max_length=500)


class FinancialPeriodStatusRequest(BaseModel):
    status: Literal["open", "closed", "locked"]
    notes: str | None = Field(default=None, max_length=500)


class FinancialPeriodResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    name: str
    period_type: str
    start_date: date
    end_date: date
    status: str
    notes: str | None
    closed_at: datetime | None
    created_at: datetime
    updated_at: datetime


class TrialBalanceRowResponse(BaseModel):
    account_id: uuid.UUID
    code: str
    name: str
    account_type: str
    normal_balance: str
    total_debit: Decimal
    total_credit: Decimal
    net_balance: Decimal


class TrialBalanceResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    total_debit: Decimal
    total_credit: Decimal
    is_balanced: bool
    rows: list[TrialBalanceRowResponse]
