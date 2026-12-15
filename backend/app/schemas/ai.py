"""Pydantic schemas for Phase 5 AI Business Assistant APIs."""

from datetime import datetime
from decimal import Decimal
from typing import Any, Literal
import uuid

from pydantic import BaseModel, ConfigDict, Field, field_validator


class AIConversationCreateRequest(BaseModel):
    business_id: uuid.UUID | None = None
    title: str | None = Field(default=None, max_length=160)

    @field_validator("title")
    @classmethod
    def clean_title(cls, val: str | None) -> str | None:
        if val is None:
            return None
        c = val.strip()
        return c or None


class AIConversationUpdateRequest(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=160)
    status: Literal["active", "archived"] | None = None

    @field_validator("title")
    @classmethod
    def clean_title(cls, val: str | None) -> str | None:
        if val is None:
            return None
        c = val.strip()
        if not c:
            raise ValueError("Title cannot be empty")
        return c


class AIMessageCreateRequest(BaseModel):
    content: str = Field(min_length=1, max_length=4000)


class AIMessageResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    conversation_id: uuid.UUID
    role: str
    content: str
    message_type: str
    provider: str | None = None
    model: str | None = None
    referenced_tools: list[str] = Field(default_factory=list)
    structured_data: dict[str, Any] | None = None
    prompt_tokens: int = 0
    completion_tokens: int = 0
    total_tokens: int = 0
    latency_ms: int = 0
    created_at: datetime


class AIConversationResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    business_id: uuid.UUID
    user_id: uuid.UUID
    title: str
    status: str
    summary: str | None = None
    last_message_at: datetime
    created_at: datetime
    updated_at: datetime


class AIConversationDetailResponse(AIConversationResponse):
    messages: list[AIMessageResponse] = Field(default_factory=list)


class AIChatTurnResponse(BaseModel):
    conversation: AIConversationResponse
    user_message: AIMessageResponse
    assistant_message: AIMessageResponse


class AISuggestionItem(BaseModel):
    title: str
    prompt: str
    category: str


class AIBusinessInsightItem(BaseModel):
    category: str
    severity: Literal["info", "warning", "critical"] = "info"
    title: str
    finding: str
    supporting_data: str
    why_it_matters: str
    next_step: str
    limitation: str | None = None


class AIInsightsResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    generated_at: datetime
    insights: list[AIBusinessInsightItem] = Field(default_factory=list)


class AIUsageSummaryResponse(BaseModel):
    business_id: uuid.UUID
    provider: str
    model: str
    is_configured: bool
    requests_today: int
    tokens_used_today: int
    daily_token_limit: int
    tokens_remaining_today: int
    rate_limit_per_minute: int
    estimated_cost_usd_today: Decimal
    total_tokens_all_time: int


AIProposalActionType = Literal["stock_adjustment", "expense_draft", "purchase_draft"]
AIProposalRiskLevel = Literal["low", "medium", "high"]
AIProposalStatus = Literal["pending", "approved", "rejected", "executed", "failed"]


class AIActionProposalCreateRequest(BaseModel):
    action_type: AIProposalActionType
    title: str | None = Field(default=None, max_length=180)
    rationale: str = Field(min_length=3, max_length=2000)
    risk_level: AIProposalRiskLevel = "medium"
    conversation_id: uuid.UUID | None = None
    idempotency_key: str | None = Field(default=None, max_length=120)
    payload: dict[str, Any]


class AIActionProposalRejectRequest(BaseModel):
    reason: str | None = Field(default=None, max_length=500)


class AIExecutionHistoryResponse(BaseModel):
    id: uuid.UUID
    proposal_id: uuid.UUID
    executed_by_user_id: uuid.UUID
    action_type: str
    status: str
    request_snapshot: dict[str, Any] = Field(default_factory=dict)
    result_data: dict[str, Any] | None = None
    error_message: str | None = None
    created_at: datetime


class AIActionProposalResponse(BaseModel):
    id: uuid.UUID
    business_id: uuid.UUID
    conversation_id: uuid.UUID | None = None
    requested_by_user_id: uuid.UUID
    approved_by_user_id: uuid.UUID | None = None
    action_type: str
    title: str
    rationale: str
    risk_level: str
    payload: dict[str, Any] = Field(default_factory=dict)
    preview: dict[str, Any] = Field(default_factory=dict)
    status: str
    rejection_reason: str | None = None
    result_summary: str | None = None
    result_reference_type: str | None = None
    result_reference_id: str | None = None
    approved_at: datetime | None = None
    executed_at: datetime | None = None
    created_at: datetime
    updated_at: datetime
    executions: list[AIExecutionHistoryResponse] = Field(default_factory=list)
