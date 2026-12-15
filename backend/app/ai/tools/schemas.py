"""Strict Pydantic input schemas for Phase 5 read-only Business Intelligence tools."""

from datetime import date
from decimal import Decimal
from typing import Any, Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field, model_validator

PresetType = Literal[
    "today",
    "yesterday",
    "this_week",
    "last_week",
    "this_month",
    "last_month",
    "this_year",
    "custom",
]


class PeriodToolInput(BaseModel):
    model_config = ConfigDict(extra="ignore")

    preset: PresetType = "this_month"
    start_date: date | None = None
    end_date: date | None = None

    @model_validator(mode="after")
    def validate_dates(self) -> "PeriodToolInput":
        if self.preset == "custom" and (not self.start_date or not self.end_date):
            raise ValueError("custom preset requires start_date and end_date")
        if self.start_date and self.end_date and self.end_date < self.start_date:
            raise ValueError("end_date cannot precede start_date")
        return self


class RankedPeriodToolInput(PeriodToolInput):
    limit: int = Field(default=5, ge=1, le=20)


class ProductHistoryToolInput(BaseModel):
    model_config = ConfigDict(extra="ignore")

    product_id: uuid.UUID
    limit: int = Field(default=10, ge=1, le=20)


class CustomerDebtToolInput(BaseModel):
    model_config = ConfigDict(extra="ignore")

    customer_id: uuid.UUID | None = None
    limit: int = Field(default=10, ge=1, le=20)


class SupplierDebtToolInput(BaseModel):
    model_config = ConfigDict(extra="ignore")

    supplier_id: uuid.UUID | None = None
    limit: int = Field(default=10, ge=1, le=20)


class EmptyFilterInput(BaseModel):
    model_config = ConfigDict(extra="ignore")

    limit: int = Field(default=15, ge=1, le=20)


class ProposeBusinessActionToolInput(BaseModel):
    model_config = ConfigDict(extra="ignore")

    action_type: Literal["stock_adjustment", "expense_draft", "purchase_draft"]
    title: str | None = Field(default=None, max_length=180)
    rationale: str = Field(min_length=3, max_length=2000)
    risk_level: Literal["low", "medium", "high"] = "medium"
    payload: dict[str, Any]
    idempotency_key: str | None = Field(default=None, max_length=120)
