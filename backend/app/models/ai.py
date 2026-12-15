"""Phase 5 AI Business Assistant conversation, message, and usage models."""

from datetime import datetime
from decimal import Decimal
import uuid

from sqlalchemy import (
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
    text,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, TimestampMixin, UUIDPrimaryKeyMixin, utc_now


class AIConversation(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """User-private AI assistant conversation scoped strictly to one business."""

    __tablename__ = "ai_conversations"
    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_ai_conversations_biz_id"),
        CheckConstraint("status IN ('active', 'archived')", name="ai_conv_status_valid"),
        Index(
            "ix_ai_conv_biz_user_updated",
            "business_id",
            "user_id",
            "updated_at",
        ),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    title: Mapped[str] = mapped_column(String(160), nullable=False, default="New Conversation")
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="active")
    summary: Mapped[str | None] = mapped_column(Text, nullable=True)
    last_message_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )

    messages: Mapped[list["AIMessage"]] = relationship(
        back_populates="conversation",
        cascade="all, delete-orphan",
        order_by="AIMessage.created_at.asc()",
    )


class AIMessage(UUIDPrimaryKeyMixin, Base):
    """Message stored inside an AI conversation (user prompt or assistant response)."""

    __tablename__ = "ai_messages"
    __table_args__ = (
        ForeignKeyConstraint(
            ["business_id", "conversation_id"],
            ["ai_conversations.business_id", "ai_conversations.id"],
            ondelete="CASCADE",
            name="fk_ai_msg_conv_tenant",
        ),
        CheckConstraint(
            "role IN ('user', 'assistant', 'system')",
            name="ai_msg_role_valid",
        ),
        CheckConstraint(
            "message_type IN ('text', 'insight', 'error')",
            name="ai_msg_type_valid",
        ),
        Index("ix_ai_msg_conv_created", "conversation_id", "created_at"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    conversation_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    role: Mapped[str] = mapped_column(String(20), nullable=False)
    content: Mapped[str] = mapped_column(Text, nullable=False)
    message_type: Mapped[str] = mapped_column(String(20), nullable=False, default="text")
    provider: Mapped[str | None] = mapped_column(String(40), nullable=True)
    model: Mapped[str | None] = mapped_column(String(80), nullable=True)
    referenced_tools_json: Mapped[str | None] = mapped_column(Text, nullable=True)
    structured_data_json: Mapped[str | None] = mapped_column(Text, nullable=True)
    prompt_tokens: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    completion_tokens: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    total_tokens: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    latency_ms: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )

    conversation: Mapped[AIConversation] = relationship(back_populates="messages")


class AIUsageLog(UUIDPrimaryKeyMixin, Base):
    """Audit & cost-control telemetry per AI request."""

    __tablename__ = "ai_usage_logs"
    __table_args__ = (
        CheckConstraint(
            "status IN ('success', 'rate_limited', 'provider_error', 'validation_error')",
            name="ai_usage_status_valid",
        ),
        Index("ix_ai_usage_biz_created", "business_id", "created_at"),
        Index("ix_ai_usage_user_created", "user_id", "created_at"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    conversation_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("ai_conversations.id", ondelete="SET NULL"),
        nullable=True,
    )
    provider: Mapped[str] = mapped_column(String(40), nullable=False)
    model: Mapped[str] = mapped_column(String(80), nullable=False)
    prompt_tokens: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    completion_tokens: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    total_tokens: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    estimated_cost_usd: Mapped[Decimal] = mapped_column(
        Numeric(12, 6), nullable=False, default=Decimal("0.000000")
    )
    tool_count: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    status: Mapped[str] = mapped_column(String(30), nullable=False)
    error_code: Mapped[str | None] = mapped_column(String(60), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )


class AIActionProposal(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Human-gated AI business action proposal requiring explicit authorization before execution."""

    __tablename__ = "ai_action_proposals"
    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_ai_prop_biz_id"),
        Index(
            "uq_ai_prop_biz_idem",
            "business_id",
            "idempotency_key",
            unique=True,
            sqlite_where=text("idempotency_key IS NOT NULL"),
            postgresql_where=text("idempotency_key IS NOT NULL"),
        ),
        CheckConstraint(
            "action_type IN ('stock_adjustment', 'expense_draft', 'purchase_draft')",
            name="ai_prop_action_type_valid",
        ),
        CheckConstraint(
            "risk_level IN ('low', 'medium', 'high')",
            name="ai_prop_risk_valid",
        ),
        CheckConstraint(
            "status IN ('pending', 'approved', 'rejected', 'executed', 'failed')",
            name="ai_prop_status_valid",
        ),
        ForeignKeyConstraint(
            ["business_id", "conversation_id"],
            ["ai_conversations.business_id", "ai_conversations.id"],
            ondelete="SET NULL",
            name="fk_ai_prop_conv_tenant",
        ),
        Index("ix_ai_prop_biz_status_created", "business_id", "status", "created_at"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    conversation_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True
    )
    requested_by_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    approved_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
    action_type: Mapped[str] = mapped_column(String(40), nullable=False)
    title: Mapped[str] = mapped_column(String(180), nullable=False)
    rationale: Mapped[str] = mapped_column(Text, nullable=False)
    risk_level: Mapped[str] = mapped_column(String(20), nullable=False, default="medium")
    payload_json: Mapped[str] = mapped_column(Text, nullable=False)
    preview_json: Mapped[str] = mapped_column(Text, nullable=False, default="{}")
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="pending")
    idempotency_key: Mapped[str | None] = mapped_column(String(120), nullable=True)
    rejection_reason: Mapped[str | None] = mapped_column(String(500), nullable=True)
    result_summary: Mapped[str | None] = mapped_column(String(500), nullable=True)
    result_reference_type: Mapped[str | None] = mapped_column(String(50), nullable=True)
    result_reference_id: Mapped[str | None] = mapped_column(String(80), nullable=True)
    approved_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    executed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )

    executions: Mapped[list["AIExecutionHistory"]] = relationship(
        back_populates="proposal",
        order_by="AIExecutionHistory.created_at.desc()",
    )


class AIExecutionHistory(UUIDPrimaryKeyMixin, Base):
    """Immutable audit trail of approved AI proposal execution attempts."""

    __tablename__ = "ai_execution_history"
    __table_args__ = (
        CheckConstraint(
            "status IN ('succeeded', 'failed')",
            name="ai_exec_status_valid",
        ),
        ForeignKeyConstraint(
            ["business_id", "proposal_id"],
            ["ai_action_proposals.business_id", "ai_action_proposals.id"],
            ondelete="RESTRICT",
            name="fk_ai_exec_prop_tenant",
        ),
        Index("ix_ai_exec_biz_created", "business_id", "created_at"),
    )

    business_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
    )
    proposal_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), nullable=False
    )
    executed_by_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    action_type: Mapped[str] = mapped_column(String(40), nullable=False)
    status: Mapped[str] = mapped_column(String(20), nullable=False)
    request_snapshot_json: Mapped[str] = mapped_column(Text, nullable=False)
    result_json: Mapped[str | None] = mapped_column(Text, nullable=True)
    error_message: Mapped[str | None] = mapped_column(String(500), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )

    proposal: Mapped[AIActionProposal] = relationship(back_populates="executions")
