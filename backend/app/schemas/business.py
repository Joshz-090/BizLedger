"""Schemas for businesses, memberships, and roles."""

from datetime import datetime
from typing import Literal
import uuid

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator


class BusinessCreateRequest(BaseModel):
    """Payload to register a new business."""

    name: str = Field(..., min_length=2, max_length=180)
    business_type: str = Field(..., min_length=2, max_length=100)
    description: str | None = Field(default=None, max_length=1000)
    phone: str | None = Field(default=None, max_length=40)
    email: EmailStr | None = None
    address: str | None = Field(default=None, max_length=500)
    city: str | None = Field(default=None, max_length=100)
    country: str = Field(default="Ethiopia", min_length=2, max_length=100)
    default_currency: str = Field(default="ETB", min_length=3, max_length=3)
    timezone: str = Field(default="Africa/Addis_Ababa", min_length=2, max_length=64)
    allow_negative_stock: bool = False

    @field_validator("name", "business_type", "country", "timezone")
    @classmethod
    def strip_required_text(cls, value: str) -> str:
        stripped = value.strip()
        if len(stripped) < 2:
            raise ValueError("Value must be at least 2 characters")
        return stripped

    @field_validator("default_currency")
    @classmethod
    def normalize_currency(cls, value: str) -> str:
        normalized = value.strip().upper()
        if len(normalized) != 3 or not normalized.isalpha():
            raise ValueError("Currency must be a 3-letter ISO code (e.g. ETB)")
        return normalized

    @field_validator("description", "phone", "address", "city")
    @classmethod
    def strip_optional_text(cls, value: str | None) -> str | None:
        if value is None:
            return None
        stripped = value.strip()
        return stripped or None


class BusinessUpdateRequest(BaseModel):
    """Payload to update business metadata or stock policy."""

    name: str | None = Field(default=None, min_length=2, max_length=180)
    business_type: str | None = Field(default=None, min_length=2, max_length=100)
    description: str | None = Field(default=None, max_length=1000)
    phone: str | None = Field(default=None, max_length=40)
    email: EmailStr | None = None
    address: str | None = Field(default=None, max_length=500)
    city: str | None = Field(default=None, max_length=100)
    country: str | None = Field(default=None, min_length=2, max_length=100)
    default_currency: str | None = Field(default=None, min_length=3, max_length=3)
    timezone: str | None = Field(default=None, min_length=2, max_length=64)
    allow_negative_stock: bool | None = None

    @field_validator("name", "business_type", "country", "timezone")
    @classmethod
    def strip_required_if_present(cls, value: str | None) -> str | None:
        if value is None:
            return None
        stripped = value.strip()
        if len(stripped) < 2:
            raise ValueError("Value must be at least 2 characters")
        return stripped

    @field_validator("default_currency")
    @classmethod
    def normalize_currency_if_present(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip().upper()
        if len(normalized) != 3 or not normalized.isalpha():
            raise ValueError("Currency must be a 3-letter ISO code (e.g. ETB)")
        return normalized

    @field_validator("description", "phone", "address", "city")
    @classmethod
    def strip_optional_text(cls, value: str | None) -> str | None:
        if value is None:
            return None
        stripped = value.strip()
        return stripped or None


class BusinessResponse(BaseModel):
    """Business representation including the caller's role and permissions."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    business_type: str
    description: str | None
    phone: str | None
    email: str | None
    address: str | None
    city: str | None
    country: str
    default_currency: str
    timezone: str
    allow_negative_stock: bool
    owner_user_id: uuid.UUID
    is_active: bool
    role_code: str
    permissions: list[str]
    created_at: datetime
    updated_at: datetime


class MembershipResponse(BaseModel):
    """Business membership entry with user and role details."""

    id: uuid.UUID
    business_id: uuid.UUID
    user_id: uuid.UUID
    user_email: str
    user_full_name: str
    role_code: str
    role_name: str
    status: str
    joined_at: datetime | None
    created_at: datetime
    updated_at: datetime


class MembershipUpdateRequest(BaseModel):
    """Update a non-owner member's role or status."""

    role_code: Literal["manager", "cashier", "inventory_manager"] | None = None
    status: Literal["active", "suspended"] | None = None


class OwnershipTransferRequest(BaseModel):
    """Explicit owner-only request to transfer business ownership to an active member."""

    target_membership_id: uuid.UUID


class InvitationCreateRequest(BaseModel):
    """Invite an employee email to join a business with a specified role."""

    email: EmailStr
    role_code: Literal["manager", "cashier", "inventory_manager"]
    expires_in_days: int = Field(default=7, ge=1, le=30)

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: EmailStr) -> str:
        return str(value).strip().lower()


class InvitationResponse(BaseModel):
    """Business invitation details (never exposes stored token_hash)."""

    id: uuid.UUID
    business_id: uuid.UUID
    business_name: str
    email: str
    role_code: str
    role_name: str
    status: str
    invited_by_user_id: uuid.UUID
    invited_by_name: str
    expires_at: datetime
    accepted_at: datetime | None
    created_at: datetime


class InvitationCreateResponse(BaseModel):
    """Returned once upon invitation creation including the one-time invite token."""

    invitation: InvitationResponse
    invite_token: str


class AcceptInvitationTokenRequest(BaseModel):
    """Accept an invitation using its one-time token."""

    invite_token: str = Field(..., min_length=8, max_length=256)


class AuditLogResponse(BaseModel):
    """Audit trail entry for business role, invitation, and ownership changes."""

    id: uuid.UUID
    business_id: uuid.UUID
    actor_user_id: uuid.UUID
    actor_name: str
    action: str
    target_type: str
    target_id: uuid.UUID
    details_json: str | None
    created_at: datetime
