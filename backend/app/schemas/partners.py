"""Pydantic schemas for Customer and Supplier management."""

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


class CustomerCreateRequest(BaseModel):
    """Create customer payload."""

    name: str = Field(min_length=1, max_length=180)
    phone: str | None = Field(default=None, max_length=40)
    email: str | None = Field(default=None, max_length=320)
    address: str | None = Field(default=None, max_length=500)
    customer_type: Literal["individual", "organization"] = "individual"
    credit_limit: Decimal | None = Field(default=None, ge=Decimal("0"))
    notes: str | None = Field(default=None, max_length=1000)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Customer name is required")
        return cleaned

    @field_validator("phone", "email", "address", "notes")
    @classmethod
    def clean_optionals(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class CustomerUpdateRequest(BaseModel):
    """Partial update payload for a customer."""

    name: str | None = Field(default=None, min_length=1, max_length=180)
    phone: str | None = Field(default=None, max_length=40)
    email: str | None = Field(default=None, max_length=320)
    address: str | None = Field(default=None, max_length=500)
    customer_type: Literal["individual", "organization"] | None = None
    credit_limit: Decimal | None = Field(default=None, ge=Decimal("0"))
    notes: str | None = Field(default=None, max_length=1000)
    is_active: bool | None = None

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Customer name cannot be blank")
        return cleaned

    @field_validator("phone", "email", "address", "notes")
    @classmethod
    def clean_optionals(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class CustomerResponse(BaseModel):
    """Serialized customer representation including receivable summary."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    name: str
    phone: str | None
    email: str | None
    address: str | None
    customer_type: str
    credit_limit: Decimal | None = None
    notes: str | None
    is_active: bool
    outstanding_balance: Decimal = Decimal("0.00")
    total_sales_count: int = 0
    total_sales_amount: Decimal = Decimal("0.00")
    created_at: datetime
    updated_at: datetime


class SupplierCreateRequest(BaseModel):
    """Create supplier payload."""

    name: str = Field(min_length=1, max_length=180)
    contact_person: str | None = Field(default=None, max_length=150)
    phone: str | None = Field(default=None, max_length=40)
    email: str | None = Field(default=None, max_length=320)
    address: str | None = Field(default=None, max_length=500)
    tax_id: str | None = Field(default=None, max_length=80)
    notes: str | None = Field(default=None, max_length=1000)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Supplier name is required")
        return cleaned

    @field_validator("contact_person", "phone", "email", "address", "tax_id", "notes")
    @classmethod
    def clean_optionals(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class SupplierUpdateRequest(BaseModel):
    """Partial update payload for a supplier."""

    name: str | None = Field(default=None, min_length=1, max_length=180)
    contact_person: str | None = Field(default=None, max_length=150)
    phone: str | None = Field(default=None, max_length=40)
    email: str | None = Field(default=None, max_length=320)
    address: str | None = Field(default=None, max_length=500)
    tax_id: str | None = Field(default=None, max_length=80)
    notes: str | None = Field(default=None, max_length=1000)
    is_active: bool | None = None

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Supplier name cannot be blank")
        return cleaned

    @field_validator("contact_person", "phone", "email", "address", "tax_id", "notes")
    @classmethod
    def clean_optionals(cls, value: str | None) -> str | None:
        return _clean_optional(value)


class SupplierResponse(BaseModel):
    """Serialized supplier representation including payable summary."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    name: str
    contact_person: str | None
    phone: str | None
    email: str | None
    address: str | None
    tax_id: str | None
    notes: str | None
    is_active: bool
    outstanding_balance: Decimal = Decimal("0.00")
    total_purchases_count: int = 0
    total_purchases_amount: Decimal = Decimal("0.00")
    created_at: datetime
    updated_at: datetime
