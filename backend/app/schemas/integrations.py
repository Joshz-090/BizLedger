"""Pydantic schemas for Phase 7 SMS Intelligence and Smart Integrations."""

from datetime import datetime
from decimal import Decimal
from typing import Any, Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field, field_validator


def _clean_opt(val: str | None) -> str | None:
    if val is None:
        return None
    c = val.strip()
    return c or None


SmsInputMethod = Literal[
    "manual_paste",
    "share_sheet",
    "csv_import",
    "provider_webhook",
    "android_sms_limited",
]


class SmsSourceConfigUpdateRequest(BaseModel):
    is_enabled: bool | None = None
    consent_granted: bool | None = None
    retention_days: int | None = Field(default=None, ge=1, le=3650)
    filter_otp: bool | None = None
    auto_detect_duplicates: bool | None = None
    selected_providers: list[str] | None = None

    @field_validator("selected_providers")
    @classmethod
    def clean_providers(cls, v: list[str] | None) -> list[str] | None:
        if v is None:
            return None
        seen: list[str] = []
        for item in v:
            code = item.strip().lower()
            if code and code not in seen:
                seen.append(code)
        return seen


class SmsSourceConfigResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    source_type: str
    is_enabled: bool
    consent_granted: bool
    consent_granted_at: datetime | None
    retention_days: int
    filter_otp: bool
    auto_detect_duplicates: bool
    selected_providers: list[str] = Field(
        default_factory=lambda: ["telebirr", "cbe"]
    )


class SmsSubmitMessageRequest(BaseModel):
    message_text: str = Field(min_length=3, max_length=2000)
    input_method: SmsInputMethod = "manual_paste"
    sender_label: str | None = Field(default=None, max_length=120)
    received_at: datetime | None = None

    @field_validator("message_text")
    @classmethod
    def clean_msg(cls, v: str) -> str:
        c = v.strip()
        if len(c) < 3:
            raise ValueError("Message text cannot be blank")
        return c

    @field_validator("sender_label")
    @classmethod
    def clean_sender(cls, v: str | None) -> str | None:
        return _clean_opt(v)


class TransactionMatchSuggestionResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    match_type: str
    target_id: uuid.UUID
    target_label: str
    outstanding_amount: Decimal | None = None
    confidence_score: Decimal
    reason: str


class TransactionDetectionResultResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    is_financial_transaction: bool
    transaction_category: str
    direction: str
    amount: Decimal | None = None
    fee_amount: Decimal | None = None
    reported_balance: Decimal | None = None
    currency: str | None = None
    counterparty_name: str | None = None
    account_hint: str | None = None
    provider_name: str | None = None
    transaction_reference: str | None = None
    transaction_date: datetime | None = None
    description: str | None = None
    confidence_score: Decimal
    parser_method: str
    duplicate_warning: str | None = None
    duplicate_of_candidate_id: uuid.UUID | None = None
    duplicate_of_record_type: str | None = None
    duplicate_of_record_id: uuid.UUID | None = None
    confirmed_action_type: str | None = None
    confirmed_record_id: uuid.UUID | None = None
    confirmed_at: datetime | None = None
    rejection_reason: str | None = None


class TransactionCandidateResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    input_method: str
    sanitized_preview: str
    sender_label: str | None = None
    status: str
    is_otp_filtered: bool
    received_at: datetime
    expires_at: datetime | None = None
    created_at: datetime
    detection: TransactionDetectionResultResponse | None = None
    suggestions: list[TransactionMatchSuggestionResponse] = Field(
        default_factory=list
    )


class ConfirmSmsCandidateRequest(BaseModel):
    action_type: Literal[
        "sale_payment",
        "purchase_payment",
        "bank_transfer",
        "expense",
        "income",
    ]
    amount: Decimal | None = Field(default=None, gt=Decimal("0"))
    payment_method: Literal["cash", "bank_transfer", "mobile_money", "other"] = (
        "mobile_money"
    )
    financial_account_id: uuid.UUID | None = None
    sale_id: uuid.UUID | None = None
    purchase_id: uuid.UUID | None = None
    from_account_id: uuid.UUID | None = None
    to_account_id: uuid.UUID | None = None
    category_id: uuid.UUID | None = None
    description: str | None = Field(default=None, max_length=300)
    reference_number: str | None = Field(default=None, max_length=120)
    notes: str | None = Field(default=None, max_length=500)
    record_fee_separately: bool = False
    fee_category_id: uuid.UUID | None = None


class RejectSmsCandidateRequest(BaseModel):
    reason: str = Field(default="Not a valid business transaction", min_length=2, max_length=300)


class SmsPurgeResponse(BaseModel):
    deleted_count: int


class SmsBatchItemRequest(BaseModel):
    message_text: str = Field(min_length=3, max_length=2000)
    sender_label: str | None = Field(default=None, max_length=120)
    received_at: datetime | None = None

    @field_validator("message_text")
    @classmethod
    def clean_msg(cls, v: str) -> str:
        c = v.strip()
        if len(c) < 3:
            raise ValueError("Message text cannot be blank")
        return c

    @field_validator("sender_label")
    @classmethod
    def clean_sender(cls, v: str | None) -> str | None:
        return _clean_opt(v)


class SmsBatchSyncRequest(BaseModel):
    input_method: SmsInputMethod = "android_sms_limited"
    messages: list[SmsBatchItemRequest] = Field(default_factory=list, max_length=100)


class SmsAccountBalanceResponse(BaseModel):
    provider_code: str
    provider_name: str
    account_hint: str | None = None
    balance: Decimal
    currency: str = "ETB"
    last_message_at: datetime
    last_transaction_reference: str | None = None
    last_direction: str | None = None
    last_amount: Decimal | None = None


class SmsProviderBalanceSummaryResponse(BaseModel):
    currency: str = "ETB"
    total_balance: Decimal = Decimal("0.00")
    recent_inflow_total: Decimal = Decimal("0.00")
    recent_outflow_total: Decimal = Decimal("0.00")
    selected_providers: list[str] = Field(default_factory=list)
    accounts: list[SmsAccountBalanceResponse] = Field(default_factory=list)


class SmsBatchSyncResponse(BaseModel):
    ingested_count: int
    skipped_duplicates: int
    otp_filtered_count: int
    ignored_unselected_provider_count: int
    candidates: list[TransactionCandidateResponse] = Field(default_factory=list)
    balance_summary: SmsProviderBalanceSummaryResponse


# ---------------------------------------------------------------------------
# Smart Integrations Schemas
# ---------------------------------------------------------------------------


class IntegrationProviderResponse(BaseModel):
    code: str
    name: str
    category: str
    is_sandbox_supported: bool
    is_live_supported: bool
    capabilities: list[str]
    limitations_note: str


class BusinessIntegrationConfigureRequest(BaseModel):
    display_name: str | None = Field(default=None, max_length=120)
    environment: Literal["sandbox", "production"] = "sandbox"
    status: Literal["inactive", "active"] = "active"
    config: dict[str, str] = Field(default_factory=dict)
    webhook_secret: str | None = Field(default=None, max_length=200)


class BusinessIntegrationResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    provider_code: str
    display_name: str
    environment: str
    status: str
    masked_config_summary: str | None = None
    has_webhook_secret: bool = False
    last_synced_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class IntegrationTestResultResponse(BaseModel):
    provider_code: str
    ok: bool
    environment: str
    message: str
    capabilities: list[str] = Field(default_factory=list)


class IntegrationCsvImportRequest(BaseModel):
    csv_content: str = Field(min_length=5, max_length=1_500_000)
    provider_hint: str | None = Field(default="csv_import", max_length=80)


class IntegrationCsvImportResponse(BaseModel):
    rows_imported: int
    rows_skipped: int
    candidates_created: list[uuid.UUID]


class IntegrationSyncLogResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    provider_code: str | None = None
    direction: str
    status: str
    records_processed: int
    records_failed: int
    message: str
    created_at: datetime


class IntegrationWebhookPayload(BaseModel):
    event_id: str = Field(min_length=2, max_length=120)
    event_type: str = Field(min_length=2, max_length=80)
    amount: Decimal | None = None
    currency: str | None = Field(default="ETB", max_length=3)
    reference: str | None = Field(default=None, max_length=120)
    counterparty: str | None = Field(default=None, max_length=160)
    description: str | None = Field(default=None, max_length=300)
    raw: dict[str, Any] = Field(default_factory=dict)
