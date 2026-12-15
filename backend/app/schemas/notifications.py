"""Pydantic schemas for Phase 8 Notifications, Preferences & Alert Scanning."""

from datetime import datetime
from typing import Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field

NotificationCategory = Literal[
    "low_stock",
    "payment_received",
    "customer_debt",
    "supplier_payable",
    "sales_summary",
    "agent_task",
    "approval_request",
    "sync_failure",
    "system_alert",
]


class NotificationResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    user_id: uuid.UUID | None = None
    category: str
    severity: str
    title: str
    message: str
    target_type: str | None = None
    target_id: str | None = None
    is_read: bool
    read_at: datetime | None = None
    created_at: datetime


class NotificationPreferenceResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    category: str
    in_app_enabled: bool
    email_enabled: bool
    push_enabled: bool


class NotificationPreferenceUpdateRequest(BaseModel):
    in_app_enabled: bool | None = None
    email_enabled: bool | None = None
    push_enabled: bool | None = None


class NotificationScanResponse(BaseModel):
    created_count: int
    total_unread: int


class SyncFailureReportRequest(BaseModel):
    operation_summary: str = Field(min_length=2, max_length=250)
    error_reason: str = Field(min_length=2, max_length=300)
