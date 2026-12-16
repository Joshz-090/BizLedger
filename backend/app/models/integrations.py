"""Phase 7 models: SMS Transaction Intelligence & Smart Integrations."""

from datetime import datetime
from decimal import Decimal
import json
import uuid

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    Numeric,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, TimestampMixin, UUIDPrimaryKeyMixin, utc_now


class SmsProcessingSource(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Per-business consent, privacy retention, and allowed SMS input channel configuration."""

    __tablename__ = "sms_processing_sources"
    __table_args__ = (
        UniqueConstraint(
            "business_id", "source_type", name="uq_sms_source_biz_type"
        ),
        UniqueConstraint("business_id", "id", name="uq_sms_source_biz_id"),
        CheckConstraint(
            "source_type IN ('manual_paste', 'share_sheet', 'csv_import', 'provider_webhook', 'android_sms_limited')",
            name="sms_source_type_valid",
        ),
        CheckConstraint(
            "retention_days >= 1 AND retention_days <= 3650",
            name="sms_retention_days_valid",
        ),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    source_type: Mapped[str] = mapped_column(String(40), nullable=False)
    is_enabled: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    consent_granted: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False
    )
    consent_granted_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    consent_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
    retention_days: Mapped[int] = mapped_column(Integer, nullable=False, default=90)
    filter_otp: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    auto_detect_duplicates: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True
    )
    selected_providers_json: Mapped[str | None] = mapped_column(
        Text, nullable=True, default='["telebirr","cbe"]'
    )

    @property
    def selected_providers(self) -> list[str]:
        if not self.selected_providers_json:
            return ["telebirr", "cbe"]
        try:
            data = json.loads(self.selected_providers_json)
            if isinstance(data, list):
                return [str(x).strip().lower() for x in data if str(x).strip()]
        except (ValueError, TypeError):
            pass
        return ["telebirr", "cbe"]


class TransactionMessageCandidate(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Privacy-minimized user-submitted message candidate awaiting classification and confirmation."""

    __tablename__ = "transaction_message_candidates"
    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_tx_candidate_biz_id"),
        ForeignKeyConstraint(
            ["business_id", "source_id"],
            ["sms_processing_sources.business_id", "sms_processing_sources.id"],
            name="fk_tx_cand_source_tenant",
            ondelete="SET NULL",
        ),
        CheckConstraint(
            "status IN ('pending', 'confirmed', 'rejected', 'duplicate', 'ignored_otp')",
            name="tx_cand_status_valid",
        ),
        Index("ix_tx_cand_biz_status_created", "business_id", "status", "created_at"),
        Index("ix_tx_cand_biz_hash", "business_id", "message_hash"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    source_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )
    submitted_by_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    input_method: Mapped[str] = mapped_column(String(40), nullable=False)
    message_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    sanitized_preview: Mapped[str] = mapped_column(String(400), nullable=False)
    sender_label: Mapped[str | None] = mapped_column(String(120), nullable=True)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="pending")
    is_otp_filtered: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False
    )
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    expires_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )

    detection: Mapped["TransactionDetectionResult | None"] = relationship(
        back_populates="candidate",
        uselist=False,
        cascade="all, delete-orphan",
    )
    suggestions: Mapped[list["TransactionMatchSuggestion"]] = relationship(
        back_populates="candidate",
        cascade="all, delete-orphan",
        order_by="TransactionMatchSuggestion.confidence_score.desc()",
    )


class TransactionDetectionResult(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Structured extraction, classification, duplicate flags, and posting outcome for a candidate."""

    __tablename__ = "transaction_detection_results"
    __table_args__ = (
        UniqueConstraint("candidate_id", name="uq_tx_detection_candidate"),
        ForeignKeyConstraint(
            ["business_id", "candidate_id"],
            [
                "transaction_message_candidates.business_id",
                "transaction_message_candidates.id",
            ],
            name="fk_tx_detect_cand_tenant",
            ondelete="CASCADE",
        ),
        CheckConstraint(
            "transaction_category IN ('customer_payment', 'supplier_payment', 'bank_transfer', 'mobile_money_transaction', 'bank_deposit', 'bank_withdrawal', 'transaction_fee', 'unknown')",
            name="tx_detect_category_valid",
        ),
        CheckConstraint(
            "direction IN ('inflow', 'outflow', 'transfer', 'fee', 'unknown')",
            name="tx_detect_direction_valid",
        ),
        Index("ix_tx_detect_biz_ref", "business_id", "transaction_reference"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    candidate_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    is_financial_transaction: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False
    )
    transaction_category: Mapped[str] = mapped_column(
        String(40), nullable=False, default="unknown"
    )
    direction: Mapped[str] = mapped_column(
        String(20), nullable=False, default="unknown"
    )
    amount: Mapped[Decimal | None] = mapped_column(Numeric(14, 2), nullable=True)
    fee_amount: Mapped[Decimal | None] = mapped_column(Numeric(14, 2), nullable=True)
    reported_balance: Mapped[Decimal | None] = mapped_column(Numeric(14, 2), nullable=True)
    currency: Mapped[str | None] = mapped_column(String(3), nullable=True)
    counterparty_name: Mapped[str | None] = mapped_column(String(160), nullable=True)
    account_hint: Mapped[str | None] = mapped_column(String(80), nullable=True)
    provider_name: Mapped[str | None] = mapped_column(String(80), nullable=True)
    transaction_reference: Mapped[str | None] = mapped_column(String(120), nullable=True)
    transaction_date: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    description: Mapped[str | None] = mapped_column(String(300), nullable=True)
    confidence_score: Mapped[Decimal] = mapped_column(
        Numeric(5, 2), nullable=False, default=Decimal("0.00")
    )
    parser_method: Mapped[str] = mapped_column(
        String(30), nullable=False, default="deterministic"
    )
    duplicate_warning: Mapped[str | None] = mapped_column(String(300), nullable=True)
    duplicate_of_candidate_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )
    duplicate_of_record_type: Mapped[str | None] = mapped_column(
        String(40), nullable=True
    )
    duplicate_of_record_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )
    confirmed_action_type: Mapped[str | None] = mapped_column(
        String(40), nullable=True
    )
    confirmed_record_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )
    confirmed_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
    confirmed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    rejection_reason: Mapped[str | None] = mapped_column(String(300), nullable=True)

    candidate: Mapped[TransactionMessageCandidate] = relationship(
        back_populates="detection"
    )


class TransactionMatchSuggestion(UUIDPrimaryKeyMixin, Base):
    """Ranked suggestion linking a message candidate to an existing sale, purchase, partner, or account."""

    __tablename__ = "transaction_match_suggestions"
    __table_args__ = (
        ForeignKeyConstraint(
            ["business_id", "candidate_id"],
            [
                "transaction_message_candidates.business_id",
                "transaction_message_candidates.id",
            ],
            name="fk_tx_match_cand_tenant",
            ondelete="CASCADE",
        ),
        Index("ix_tx_match_cand", "candidate_id"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    candidate_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    match_type: Mapped[str] = mapped_column(String(40), nullable=False)
    target_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    target_label: Mapped[str] = mapped_column(String(200), nullable=False)
    outstanding_amount: Mapped[Decimal | None] = mapped_column(
        Numeric(14, 2), nullable=True
    )
    confidence_score: Mapped[Decimal] = mapped_column(
        Numeric(5, 2), nullable=False, default=Decimal("0.00")
    )
    reason: Mapped[str] = mapped_column(String(250), nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )

    candidate: Mapped[TransactionMessageCandidate] = relationship(
        back_populates="suggestions"
    )


class IntegrationProvider(UUIDPrimaryKeyMixin, Base):
    """Global catalog of supported financial, file, and notification integrations."""

    __tablename__ = "integration_providers"
    __table_args__ = (UniqueConstraint("code", name="uq_integration_provider_code"),)

    code: Mapped[str] = mapped_column(String(50), nullable=False)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    category: Mapped[str] = mapped_column(String(40), nullable=False)
    is_sandbox_supported: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True
    )
    is_live_supported: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False
    )
    capabilities_json: Mapped[str] = mapped_column(Text, nullable=False, default="[]")
    limitations_note: Mapped[str] = mapped_column(Text, nullable=False, default="")
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )


class BusinessIntegration(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Per-business configured provider integration with encrypted secret storage."""

    __tablename__ = "business_integrations"
    __table_args__ = (
        UniqueConstraint(
            "business_id", "provider_code", name="uq_biz_integration_provider"
        ),
        UniqueConstraint("business_id", "id", name="uq_biz_integration_id"),
        CheckConstraint(
            "environment IN ('sandbox', 'production')",
            name="biz_int_env_valid",
        ),
        CheckConstraint(
            "status IN ('inactive', 'active', 'error')",
            name="biz_int_status_valid",
        ),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    provider_code: Mapped[str] = mapped_column(String(50), nullable=False)
    display_name: Mapped[str] = mapped_column(String(120), nullable=False)
    environment: Mapped[str] = mapped_column(
        String(20), nullable=False, default="sandbox"
    )
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="inactive")
    encrypted_config_json: Mapped[str | None] = mapped_column(Text, nullable=True)
    masked_config_summary: Mapped[str | None] = mapped_column(Text, nullable=True)
    webhook_secret_hash: Mapped[str | None] = mapped_column(
        String(128), nullable=True
    )
    last_synced_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    created_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )


class IntegrationEvent(UUIDPrimaryKeyMixin, Base):
    """Idempotent external webhook / event audit record."""

    __tablename__ = "integration_events"
    __table_args__ = (
        UniqueConstraint(
            "business_id",
            "provider_code",
            "external_event_id",
            name="uq_int_event_idemp",
        ),
        ForeignKeyConstraint(
            ["business_id", "integration_id"],
            ["business_integrations.business_id", "business_integrations.id"],
            name="fk_int_event_biz_tenant",
            ondelete="SET NULL",
        ),
        CheckConstraint(
            "status IN ('received', 'processed', 'duplicate', 'failed')",
            name="int_event_status_valid",
        ),
        Index("ix_int_events_biz_created", "business_id", "created_at"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    integration_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )
    provider_code: Mapped[str] = mapped_column(String(50), nullable=False)
    external_event_id: Mapped[str] = mapped_column(String(120), nullable=False)
    event_type: Mapped[str] = mapped_column(String(80), nullable=False)
    signature_verified: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False
    )
    payload_json: Mapped[str] = mapped_column(Text, nullable=False)
    status: Mapped[str] = mapped_column(
        String(20), nullable=False, default="received"
    )
    error_message: Mapped[str | None] = mapped_column(String(400), nullable=True)
    processed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )


class IntegrationSyncLog(UUIDPrimaryKeyMixin, Base):
    """Operational telemetry for CSV imports, exports, and integration sync runs."""

    __tablename__ = "integration_sync_logs"
    __table_args__ = (
        ForeignKeyConstraint(
            ["business_id", "integration_id"],
            ["business_integrations.business_id", "business_integrations.id"],
            name="fk_int_sync_biz_tenant",
            ondelete="SET NULL",
        ),
        CheckConstraint(
            "direction IN ('import', 'export', 'webhook', 'sync')",
            name="int_sync_dir_valid",
        ),
        CheckConstraint(
            "status IN ('success', 'partial', 'failed')",
            name="int_sync_status_valid",
        ),
        Index("ix_int_sync_biz_created", "business_id", "created_at"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    integration_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )
    direction: Mapped[str] = mapped_column(String(20), nullable=False)
    status: Mapped[str] = mapped_column(String(20), nullable=False)
    records_processed: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    records_failed: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    message: Mapped[str] = mapped_column(String(400), nullable=False)
    created_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
