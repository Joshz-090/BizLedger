"""Shared API response envelopes and health schemas."""

from datetime import datetime
from typing import Generic, TypeVar

from pydantic import BaseModel, Field

T = TypeVar("T")


class ApiResponse(BaseModel, Generic[T]):
    """Consistent success envelope for API endpoints."""

    success: bool = True
    data: T
    message: str | None = None


class PaginatedMeta(BaseModel):
    """Pagination metadata for list endpoints."""

    total: int
    limit: int
    offset: int


class PaginatedResponse(BaseModel, Generic[T]):
    """Consistent paginated list response envelope."""

    success: bool = True
    data: list[T]
    meta: PaginatedMeta


class HealthResponse(BaseModel):
    """Service liveness and readiness status."""

    status: str
    environment: str
    database: str | None = None
    timestamp: datetime = Field(...)
