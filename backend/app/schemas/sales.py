"""Pydantic schemas for Sales, Sale Items, and Sale Payments."""

from datetime import datetime
from decimal import Decimal
from typing import Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field, field_validator


def _clean_optional(value: str | None) -> str | None:
    if value is None:
        return None
    cleaned = value.strip()
    return cleaned or None


class SaleItemInput(BaseModel):
    """Line item supplied when creating or updating a draft sale."""

    product_id: uuid.UUID
    quantity: Decimal = Field(gt=Decimal("0"))
    unit_price: Decimal | None = Field(default=None, ge=Decimal("0"))
    discount_amount: Decimal = Field(default=Decimal("0.00"), ge=Decimal("0"))
    tax_rate: Decimal = Field(default=Decimal("0.0000"), ge=Decimal("0"), le=Decimal("100"))


class InitialPaymentInput(BaseModel):
    """Optional immediate payment submitted when creating/completing a sale."""

    amount: Decimal = Field(gt=Decimal("0"))
    payment_method: Literal["cash", "bank_transfer", "mobile_money", "other"] = "cash"
    financial_account_id: uuid.UUID | None = None
    reference_number: str | None = Field(default=None, max_length=100)
    notes: str | None = Field(default=None, max_length=500)
    payment_date: datetime | None = None
    idempotency_key: str | None = Field(default=None, max_length=100)

    @field_validator("reference_number", "notes", "idempotency_key")
    @classmethod
    def clean_opts(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class SaleCreateRequest(BaseModel):
    """Create a sale (either draft or completed immediately)."""

    customer_id: uuid.UUID | None = None
    sale_date: datetime | None = None
    due_date: datetime | None = None
    status: Literal["draft", "completed"] = "completed"
    discount_amount: Decimal = Field(default=Decimal("0.00"), ge=Decimal("0"))
    tax_rate: Decimal = Field(default=Decimal("0.0000"), ge=Decimal("0"), le=Decimal("100"))
    notes: str | None = Field(default=None, max_length=1000)
    idempotency_key: str | None = Field(default=None, max_length=100)
    items: list[SaleItemInput] = Field(min_length=1, max_length=200)
    initial_payment: InitialPaymentInput | None = None

    @field_validator("notes", "idempotency_key")
    @classmethod
    def clean_opts(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class SaleDraftUpdateRequest(BaseModel):
    """Update a draft sale's customer, items, discount, tax, or notes."""

    customer_id: uuid.UUID | None = None
    clear_customer: bool = False
    sale_date: datetime | None = None
    discount_amount: Decimal | None = Field(default=None, ge=Decimal("0"))
    tax_rate: Decimal | None = Field(default=None, ge=Decimal("0"), le=Decimal("100"))
    notes: str | None = Field(default=None, max_length=1000)
    items: list[SaleItemInput] | None = Field(default=None, min_length=1, max_length=200)

    @field_validator("notes")
    @classmethod
    def clean_notes(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class SaleCompleteRequest(BaseModel):
    """Complete a draft sale and optionally record an immediate payment."""

    initial_payment: InitialPaymentInput | None = None


class SaleCancelRequest(BaseModel):
    """Cancel a draft or completed sale with an audit reason."""

    reason: str = Field(min_length=2, max_length=300)

    @field_validator("reason")
    @classmethod
    def clean_reason(cls, value: str) -> str:
        cleaned = value.strip()
        if len(cleaned) < 2:
            raise ValueError("Cancellation reason is required")
        return cleaned


class SalePaymentCreateRequest(BaseModel):
    """Record a payment against a completed sale."""

    amount: Decimal = Field(gt=Decimal("0"))
    payment_method: Literal["cash", "bank_transfer", "mobile_money", "other"] = "cash"
    financial_account_id: uuid.UUID | None = None
    payment_date: datetime | None = None
    reference_number: str | None = Field(default=None, max_length=100)
    notes: str | None = Field(default=None, max_length=500)
    idempotency_key: str | None = Field(default=None, max_length=100)

    @field_validator("reference_number", "notes", "idempotency_key")
    @classmethod
    def clean_opts(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class SaleItemResponse(BaseModel):
    """Serialized sale line item."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    product_id: uuid.UUID
    product_name_snapshot: str
    sku_snapshot: str
    unit_snapshot: str
    quantity: Decimal
    unit_price: Decimal
    discount_amount: Decimal
    tax_rate: Decimal
    tax_amount: Decimal
    line_subtotal: Decimal
    line_total: Decimal
    unit_cost_snapshot: Decimal = Decimal("0.00")
    cogs_amount: Decimal = Decimal("0.00")


class SalePaymentResponse(BaseModel):
    """Serialized sale payment record."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    sale_id: uuid.UUID
    financial_account_id: uuid.UUID | None = None
    invoice_number: str | None = None
    customer_name: str | None = None
    amount: Decimal
    payment_method: str
    payment_date: datetime
    reference_number: str | None
    notes: str | None
    status: str
    idempotency_key: str | None
    recorded_by_user_id: uuid.UUID
    recorded_by_name: str | None = None
    reversed_at: datetime | None = None
    reversal_reason: str | None = None
    created_at: datetime


class SaleResponse(BaseModel):
    """Serialized sale header with summary fields and line items/payments."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    invoice_number: str
    customer_id: uuid.UUID | None
    customer_name: str | None = None
    sale_date: datetime
    due_date: datetime | None = None
    status: str
    currency: str
    subtotal: Decimal
    discount_amount: Decimal
    tax_rate: Decimal
    tax_amount: Decimal
    grand_total: Decimal
    amount_paid: Decimal
    outstanding_amount: Decimal
    payment_status: str
    notes: str | None
    created_by_user_id: uuid.UUID
    created_by_name: str | None = None
    completed_at: datetime | None = None
    cancelled_at: datetime | None = None
    cancellation_reason: str | None = None
    items: list[SaleItemResponse] = Field(default_factory=list)
    payments: list[SalePaymentResponse] = Field(default_factory=list)
    created_at: datetime
    updated_at: datetime


class SalesSummaryResponse(BaseModel):
    """Sales dashboard summary metrics for an active business."""

    business_id: uuid.UUID
    currency: str
    total_sales_count: int
    completed_sales_count: int
    draft_sales_count: int
    cancelled_sales_count: int
    total_revenue: Decimal
    total_collected: Decimal
    total_outstanding: Decimal
    recent_sales: list[SaleResponse]
