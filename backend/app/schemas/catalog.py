"""Schemas for product categories and products."""

from datetime import datetime
from decimal import Decimal, ROUND_HALF_UP
from typing import Annotated, Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field, PlainSerializer, field_validator

ProductUnit = Literal[
    "piece",
    "kg",
    "g",
    "l",
    "ml",
    "box",
    "packet",
    "carton",
    "number",
    "unitless",
]

MoneyDecimal = Annotated[
    Decimal,
    PlainSerializer(lambda v: f"{Decimal(v):.2f}", return_type=str, when_used="json"),
]
QuantityDecimal = Annotated[
    Decimal,
    PlainSerializer(lambda v: f"{Decimal(v):.3f}", return_type=str, when_used="json"),
]


def _quantize_money(value: Decimal) -> Decimal:
    return value.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def _quantize_qty(value: Decimal) -> Decimal:
    return value.quantize(Decimal("0.001"), rounding=ROUND_HALF_UP)


class CategoryCreateRequest(BaseModel):
    """Payload to create a product category."""

    name: str = Field(..., min_length=1, max_length=120)
    description: str | None = Field(default=None, max_length=500)
    parent_category_id: uuid.UUID | None = None

    @field_validator("name")
    @classmethod
    def strip_name(cls, value: str) -> str:
        stripped = value.strip()
        if not stripped:
            raise ValueError("Category name cannot be empty")
        return stripped

    @field_validator("description")
    @classmethod
    def strip_description(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None


class CategoryUpdateRequest(BaseModel):
    """Payload to update or archive a product category."""

    name: str | None = Field(default=None, min_length=1, max_length=120)
    description: str | None = Field(default=None, max_length=500)
    parent_category_id: uuid.UUID | None = None
    is_archived: bool | None = None

    @field_validator("name")
    @classmethod
    def strip_name(cls, value: str | None) -> str | None:
        if value is None:
            return None
        stripped = value.strip()
        if not stripped:
            raise ValueError("Category name cannot be empty")
        return stripped

    @field_validator("description")
    @classmethod
    def strip_description(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None


class CategoryResponse(BaseModel):
    """Product category representation."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    parent_category_id: uuid.UUID | None
    name: str
    description: str | None
    is_archived: bool
    created_at: datetime
    updated_at: datetime


class ProductCreateRequest(BaseModel):
    """Payload to create a product and optionally record opening stock."""

    name: str = Field(..., min_length=1, max_length=180)
    description: str | None = Field(default=None, max_length=1000)
    sku: str = Field(..., min_length=1, max_length=80)
    barcode: str | None = Field(default=None, max_length=120)
    category_id: uuid.UUID | None = None
    unit: ProductUnit = "piece"
    purchase_cost: Decimal = Field(default=Decimal("0.00"), ge=0)
    selling_price: Decimal = Field(default=Decimal("0.00"), ge=0)
    min_stock_threshold: Decimal = Field(default=Decimal("0.000"), ge=0)
    opening_stock: Decimal = Field(default=Decimal("0.000"), ge=0)
    opening_stock_reason: str | None = Field(default=None, max_length=255)
    image_url: str | None = Field(default=None, max_length=500)
    idempotency_key: str | None = Field(default=None, max_length=120)

    @field_validator("name", "sku")
    @classmethod
    def strip_required(cls, value: str) -> str:
        stripped = value.strip()
        if not stripped:
            raise ValueError("Field cannot be empty")
        return stripped

    @field_validator("description", "barcode", "opening_stock_reason", "image_url", "idempotency_key")
    @classmethod
    def strip_optional(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None

    @field_validator("purchase_cost", "selling_price")
    @classmethod
    def normalize_money(cls, value: Decimal) -> Decimal:
        return _quantize_money(value)

    @field_validator("min_stock_threshold", "opening_stock")
    @classmethod
    def normalize_qty(cls, value: Decimal) -> Decimal:
        return _quantize_qty(value)


class ProductUpdateRequest(BaseModel):
    """Payload to update product attributes (stock must change via inventory movements)."""

    name: str | None = Field(default=None, min_length=1, max_length=180)
    description: str | None = Field(default=None, max_length=1000)
    sku: str | None = Field(default=None, min_length=1, max_length=80)
    barcode: str | None = Field(default=None, max_length=120)
    category_id: uuid.UUID | None = None
    unit: ProductUnit | None = None
    purchase_cost: Decimal | None = Field(default=None, ge=0)
    selling_price: Decimal | None = Field(default=None, ge=0)
    min_stock_threshold: Decimal | None = Field(default=None, ge=0)
    image_url: str | None = Field(default=None, max_length=500)
    is_archived: bool | None = None

    @field_validator("name", "sku")
    @classmethod
    def strip_required_if_present(cls, value: str | None) -> str | None:
        if value is None:
            return None
        stripped = value.strip()
        if not stripped:
            raise ValueError("Field cannot be empty")
        return stripped

    @field_validator("description", "barcode", "image_url")
    @classmethod
    def strip_optional(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None

    @field_validator("purchase_cost", "selling_price")
    @classmethod
    def normalize_money_if_present(cls, value: Decimal | None) -> Decimal | None:
        return _quantize_money(value) if value is not None else None

    @field_validator("min_stock_threshold")
    @classmethod
    def normalize_qty_if_present(cls, value: Decimal | None) -> Decimal | None:
        return _quantize_qty(value) if value is not None else None


class ProductResponse(BaseModel):
    """Product detail response with computed low-stock flag."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    category_id: uuid.UUID | None
    category_name: str | None
    name: str
    description: str | None
    sku: str
    barcode: str | None
    unit: str
    purchase_cost: MoneyDecimal
    weighted_avg_cost: MoneyDecimal
    selling_price: MoneyDecimal
    min_stock_threshold: QuantityDecimal
    current_stock: QuantityDecimal
    is_low_stock: bool
    image_url: str | None
    is_archived: bool
    created_at: datetime
    updated_at: datetime
