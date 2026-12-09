"""Schemas for inventory movements, adjustments, and stock summaries."""

from datetime import datetime
from decimal import Decimal, ROUND_HALF_UP
from typing import Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.schemas.catalog import MoneyDecimal, ProductResponse, QuantityDecimal


class StockAdjustmentRequest(BaseModel):
    """Payload to record a stock-in, stock-out, or manual stock adjustment."""

    product_id: uuid.UUID
    direction: Literal["in", "out"] = "in"
    movement_type: Literal["adjustment_in", "adjustment_out", "stock_in", "stock_out"] | None = None
    quantity: Decimal = Field(..., gt=0)
    reason: str = Field(..., min_length=3, max_length=500)
    notes: str | None = Field(default=None, max_length=1000)
    unit_cost: Decimal | None = Field(default=None, ge=0)
    idempotency_key: str | None = Field(default=None, max_length=120)

    @model_validator(mode="after")
    def validate_direction_and_type(self) -> "StockAdjustmentRequest":
        if self.movement_type is not None:
            is_in_type = self.movement_type in ("adjustment_in", "stock_in")
            if "direction" in self.model_fields_set:
                if is_in_type and self.direction != "in":
                    raise ValueError(
                        f"movement_type '{self.movement_type}' contradicts direction '{self.direction}'"
                    )
                if not is_in_type and self.direction != "out":
                    raise ValueError(
                        f"movement_type '{self.movement_type}' contradicts direction '{self.direction}'"
                    )
            self.direction = "in" if is_in_type else "out"
        return self

    @field_validator("quantity")
    @classmethod
    def quantize_quantity(cls, value: Decimal) -> Decimal:
        q = value.quantize(Decimal("0.001"), rounding=ROUND_HALF_UP)
        if q <= 0:
            raise ValueError("Adjustment quantity must be greater than zero")
        return q

    @field_validator("unit_cost")
    @classmethod
    def quantize_unit_cost(cls, value: Decimal | None) -> Decimal | None:
        if value is None:
            return None
        return value.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)

    @field_validator("reason")
    @classmethod
    def strip_reason(cls, value: str) -> str:
        stripped = value.strip()
        if len(stripped) < 3:
            raise ValueError("Adjustment reason must be at least 3 characters")
        return stripped

    @field_validator("notes", "idempotency_key")
    @classmethod
    def strip_optional_text(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None


class InventoryMovementResponse(BaseModel):
    """Immutable inventory movement ledger entry."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    product_id: uuid.UUID
    product_name: str
    product_sku: str
    product_unit: str
    movement_type: str
    quantity_delta: QuantityDecimal
    quantity_before: QuantityDecimal
    quantity_after: QuantityDecimal
    unit_cost: MoneyDecimal | None
    reason: str
    notes: str | None
    reference_type: str | None
    reference_id: uuid.UUID | None
    idempotency_key: str | None
    performed_by_user_id: uuid.UUID
    performed_by_name: str
    created_at: datetime


class InventorySummaryResponse(BaseModel):
    """Real inventory overview metrics for a business (Phase 1)."""

    business_id: uuid.UUID
    currency: str
    total_products: int
    total_categories: int
    archived_products: int
    low_stock_count: int
    out_of_stock_count: int
    total_stock_quantity: QuantityDecimal
    total_inventory_cost_value: MoneyDecimal
    low_stock_products: list[ProductResponse]
    recent_movements: list[InventoryMovementResponse]
