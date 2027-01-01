"""Pydantic schemas for Purchases, Purchase Items, and Purchase Payments."""

from datetime import datetime
from decimal import Decimal
from typing import Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.schemas.sales import InitialPaymentInput


def _clean_optional(value: str | None) -> str | None:
    if value is None:
        return None
    cleaned = value.strip()
    return cleaned or None


class PurchaseItemInput(BaseModel):
    """Line item supplied when creating or editing a purchase."""

    product_id: uuid.UUID
    quantity: Decimal = Field(gt=Decimal("0"))
    unit_cost: Decimal | None = Field(default=None, ge=Decimal("0"))
    discount_amount: Decimal = Field(default=Decimal("0.00"), ge=Decimal("0"))
    tax_rate: Decimal = Field(default=Decimal("0.0000"), ge=Decimal("0"), le=Decimal("100"))


class PurchaseCreateRequest(BaseModel):
    """Create a supplier purchase (optional supplier_id supports one-time guest suppliers)."""

    supplier_id: uuid.UUID | None = None
    purchase_date: datetime | None = None
    due_date: datetime | None = None
    status: Literal["draft", "ordered", "received"] = "received"
    discount_amount: Decimal = Field(default=Decimal("0.00"), ge=Decimal("0"))
    tax_rate: Decimal = Field(default=Decimal("0.0000"), ge=Decimal("0"), le=Decimal("100"))
    notes: str | None = Field(default=None, max_length=1000)
    idempotency_key: str | None = Field(default=None, max_length=100)
    items: list[PurchaseItemInput] = Field(min_length=1, max_length=200)
    initial_payment: InitialPaymentInput | None = None

    @field_validator("notes", "idempotency_key")
    @classmethod
    def clean_opts(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class PurchaseStatusUpdateRequest(BaseModel):
    """Transition purchase status cleanly along allowed lifecycle paths."""

    status: Literal["ordered", "received"]
    initial_payment: InitialPaymentInput | None = None


class PurchaseCancelRequest(BaseModel):
    """Cancel a purchase with mandatory audit reason."""

    reason: str = Field(min_length=2, max_length=300)

    @field_validator("reason")
    @classmethod
    def clean_reason(cls, value: str) -> str:
        cleaned = value.strip()
        if len(cleaned) < 2:
            raise ValueError("Cancellation reason is required")
        return cleaned


class PurchasePaymentCreateRequest(BaseModel):
    """Record a payment against an active/received supplier purchase."""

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


class PurchaseItemResponse(BaseModel):
    """Serialized purchase line item."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    product_id: uuid.UUID
    product_name_snapshot: str
    sku_snapshot: str
    unit_snapshot: str
    quantity: Decimal
    unit_cost: Decimal
    discount_amount: Decimal
    tax_rate: Decimal
    tax_amount: Decimal
    line_subtotal: Decimal
    line_total: Decimal


class PurchasePaymentResponse(BaseModel):
    """Serialized purchase payment record."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    purchase_id: uuid.UUID
    financial_account_id: uuid.UUID | None = None
    reference_number_doc: str | None = None
    supplier_name: str | None = None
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


class PurchaseResponse(BaseModel):
    """Serialized purchase header with items and payments."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    reference_number: str
    supplier_id: uuid.UUID | None = None
    supplier_name: str | None = None
    purchase_date: datetime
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
    ordered_at: datetime | None = None
    received_at: datetime | None = None
    cancelled_at: datetime | None = None
    cancellation_reason: str | None = None
    items: list[PurchaseItemResponse] = Field(default_factory=list)
    payments: list[PurchasePaymentResponse] = Field(default_factory=list)
    created_at: datetime
    updated_at: datetime


class PurchasesSummaryResponse(BaseModel):
    """Purchase dashboard summary metrics for an active business."""

    business_id: uuid.UUID
    currency: str
    total_purchases_count: int
    received_purchases_count: int
    ordered_purchases_count: int
    draft_purchases_count: int
    total_purchased_value: Decimal
    total_paid: Decimal
    total_outstanding: Decimal
    recent_purchases: list[PurchaseResponse]
