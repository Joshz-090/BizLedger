"""Phase 5 AI Business Assistant REST & SSE endpoints."""

import uuid

from fastapi import APIRouter, Depends, Header, Query, Response, status
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session

from app.ai.context_service import AIContextService
from app.ai.conversation_service import (
    AIConversationService,
    to_conversation_response,
    to_message_response,
)
from app.ai.orchestrator import AIOrchestrator
from app.ai.proposal_service import AIProposalService
from app.ai.usage_service import AIUsageService
from app.api.dependencies import get_current_user, require_permission
from app.core.config import Settings, get_settings
from app.core.exceptions import ValidationDomainError
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext, require_business_permission
from app.schemas.ai import (
    AIActionProposalCreateRequest,
    AIActionProposalRejectRequest,
    AIActionProposalResponse,
    AIChatTurnResponse,
    AIConversationCreateRequest,
    AIConversationDetailResponse,
    AIConversationResponse,
    AIConversationUpdateRequest,
    AIInsightsResponse,
    AIMessageCreateRequest,
    AIMessageResponse,
    AISuggestionItem,
    AIUsageSummaryResponse,
)
from app.schemas.common import ApiResponse

router = APIRouter(tags=["AI Business Assistant"])


def _resolve_business_context(
    *,
    db: Session,
    current_user: User,
    business_id_param: uuid.UUID | None,
    header_business_id: str | None,
    permission: str,
) -> BusinessContext:
    raw = business_id_param
    if raw is None and header_business_id:
        try:
            raw = uuid.UUID(header_business_id.strip())
        except ValueError as exc:
            raise ValidationDomainError("Invalid X-Business-Id header") from exc
    if raw is None:
        raise ValidationDomainError("business_id query parameter or X-Business-Id header is required")
    return require_business_permission(
        db,
        actor_user_id=current_user.id,
        business_id=raw,
        required_permission=permission,
    )


# ---------------------------------------------------------------------------
# Tenant-prefixed routes (/businesses/{business_id}/ai/...)
# ---------------------------------------------------------------------------


@router.post(
    "/businesses/{business_id}/ai/conversations",
    response_model=ApiResponse[AIConversationResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_business_conversation(
    payload: AIConversationCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[AIConversationResponse]:
    conv = AIConversationService.create_conversation(
        db, context=context, actor=current_user, title=payload.title
    )
    return ApiResponse(data=to_conversation_response(conv))


@router.get(
    "/businesses/{business_id}/ai/conversations",
    response_model=ApiResponse[list[AIConversationResponse]],
)
def list_business_conversations(
    limit: int = Query(default=30, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[list[AIConversationResponse]]:
    items = AIConversationService.list_conversations(
        db, context=context, actor=current_user, limit=limit, offset=offset
    )
    return ApiResponse(data=[to_conversation_response(c) for c in items])


@router.get(
    "/businesses/{business_id}/ai/conversations/{conversation_id}",
    response_model=ApiResponse[AIConversationDetailResponse],
)
def get_business_conversation(
    conversation_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[AIConversationDetailResponse]:
    detail = AIConversationService.get_conversation_detail(
        db, context=context, actor=current_user, conversation_id=conversation_id
    )
    return ApiResponse(data=detail)


@router.patch(
    "/businesses/{business_id}/ai/conversations/{conversation_id}",
    response_model=ApiResponse[AIConversationResponse],
)
def update_business_conversation(
    conversation_id: uuid.UUID,
    payload: AIConversationUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[AIConversationResponse]:
    conv = AIConversationService.update_conversation(
        db,
        context=context,
        actor=current_user,
        conversation_id=conversation_id,
        payload=payload,
    )
    return ApiResponse(data=to_conversation_response(conv))


@router.delete(
    "/businesses/{business_id}/ai/conversations/{conversation_id}",
    status_code=status.HTTP_204_NO_CONTENT,
)
def delete_business_conversation(
    conversation_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> Response:
    AIConversationService.delete_conversation(
        db, context=context, actor=current_user, conversation_id=conversation_id
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get(
    "/businesses/{business_id}/ai/conversations/{conversation_id}/messages",
    response_model=ApiResponse[list[AIMessageResponse]],
)
def list_business_messages(
    conversation_id: uuid.UUID,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[list[AIMessageResponse]]:
    msgs = AIConversationService.list_messages(
        db,
        context=context,
        actor=current_user,
        conversation_id=conversation_id,
        limit=limit,
        offset=offset,
    )
    return ApiResponse(data=[to_message_response(m) for m in msgs])


@router.post(
    "/businesses/{business_id}/ai/conversations/{conversation_id}/messages",
    response_model=ApiResponse[AIChatTurnResponse],
    status_code=status.HTTP_201_CREATED,
)
def send_business_message(
    conversation_id: uuid.UUID,
    payload: AIMessageCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:use")),
    settings: Settings = Depends(get_settings),
) -> ApiResponse[AIChatTurnResponse]:
    turn = AIOrchestrator.send_message(
        db,
        context=context,
        actor=current_user,
        conversation_id=conversation_id,
        raw_content=payload.content,
        settings=settings,
    )
    return ApiResponse(data=turn)


@router.post(
    "/businesses/{business_id}/ai/conversations/{conversation_id}/messages/stream"
)
def stream_business_message(
    conversation_id: uuid.UUID,
    payload: AIMessageCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:use")),
    settings: Settings = Depends(get_settings),
) -> StreamingResponse:
    gen = AIOrchestrator.stream_message_events(
        db,
        context=context,
        actor=current_user,
        conversation_id=conversation_id,
        raw_content=payload.content,
        settings=settings,
    )
    return StreamingResponse(gen, media_type="text/event-stream")


@router.get(
    "/businesses/{business_id}/ai/suggestions",
    response_model=ApiResponse[list[AISuggestionItem]],
)
def get_business_suggestions(
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[list[AISuggestionItem]]:
    return ApiResponse(data=AIContextService.get_suggestions(context))


@router.get(
    "/businesses/{business_id}/ai/insights",
    response_model=ApiResponse[AIInsightsResponse],
)
def get_business_insights(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[AIInsightsResponse]:
    return ApiResponse(data=AIContextService.get_business_insights(db, context))


@router.get(
    "/businesses/{business_id}/ai/usage",
    response_model=ApiResponse[AIUsageSummaryResponse],
)
def get_business_ai_usage(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("ai:read")),
    settings: Settings = Depends(get_settings),
) -> ApiResponse[AIUsageSummaryResponse]:
    return ApiResponse(
        data=AIUsageService.get_usage_summary(
            db, business=context.business, settings=settings
        )
    )


# ---------------------------------------------------------------------------
# Spec-compatible /ai/... aliases (require business_id query/body or X-Business-Id)
# ---------------------------------------------------------------------------


@router.post(
    "/ai/conversations",
    response_model=ApiResponse[AIConversationResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_ai_conversation_alias(
    payload: AIConversationCreateRequest,
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[AIConversationResponse]:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=payload.business_id or business_id,
        header_business_id=x_business_id,
        permission="ai:read",
    )
    conv = AIConversationService.create_conversation(
        db, context=ctx, actor=current_user, title=payload.title
    )
    return ApiResponse(data=to_conversation_response(conv))


@router.get("/ai/conversations", response_model=ApiResponse[list[AIConversationResponse]])
def list_ai_conversations_alias(
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[list[AIConversationResponse]]:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=business_id,
        header_business_id=x_business_id,
        permission="ai:read",
    )
    items = AIConversationService.list_conversations(
        db, context=ctx, actor=current_user
    )
    return ApiResponse(data=[to_conversation_response(c) for c in items])


@router.get(
    "/ai/conversations/{conversation_id}",
    response_model=ApiResponse[AIConversationDetailResponse],
)
def get_ai_conversation_alias(
    conversation_id: uuid.UUID,
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[AIConversationDetailResponse]:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=business_id,
        header_business_id=x_business_id,
        permission="ai:read",
    )
    return ApiResponse(
        data=AIConversationService.get_conversation_detail(
            db, context=ctx, actor=current_user, conversation_id=conversation_id
        )
    )


@router.patch(
    "/ai/conversations/{conversation_id}",
    response_model=ApiResponse[AIConversationResponse],
)
def update_ai_conversation_alias(
    conversation_id: uuid.UUID,
    payload: AIConversationUpdateRequest,
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[AIConversationResponse]:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=business_id,
        header_business_id=x_business_id,
        permission="ai:read",
    )
    conv = AIConversationService.update_conversation(
        db, context=ctx, actor=current_user, conversation_id=conversation_id, payload=payload
    )
    return ApiResponse(data=to_conversation_response(conv))


@router.delete(
    "/ai/conversations/{conversation_id}",
    status_code=status.HTTP_204_NO_CONTENT,
)
def delete_ai_conversation_alias(
    conversation_id: uuid.UUID,
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> Response:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=business_id,
        header_business_id=x_business_id,
        permission="ai:read",
    )
    AIConversationService.delete_conversation(
        db, context=ctx, actor=current_user, conversation_id=conversation_id
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/ai/conversations/{conversation_id}/messages",
    response_model=ApiResponse[AIChatTurnResponse],
    status_code=status.HTTP_201_CREATED,
)
def send_ai_message_alias(
    conversation_id: uuid.UUID,
    payload: AIMessageCreateRequest,
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    settings: Settings = Depends(get_settings),
) -> ApiResponse[AIChatTurnResponse]:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=business_id,
        header_business_id=x_business_id,
        permission="ai:use",
    )
    return ApiResponse(
        data=AIOrchestrator.send_message(
            db,
            context=ctx,
            actor=current_user,
            conversation_id=conversation_id,
            raw_content=payload.content,
            settings=settings,
        )
    )


@router.get(
    "/ai/conversations/{conversation_id}/messages",
    response_model=ApiResponse[list[AIMessageResponse]],
)
def list_ai_messages_alias(
    conversation_id: uuid.UUID,
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[list[AIMessageResponse]]:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=business_id,
        header_business_id=x_business_id,
        permission="ai:read",
    )
    msgs = AIConversationService.list_messages(
        db, context=ctx, actor=current_user, conversation_id=conversation_id
    )
    return ApiResponse(data=[to_message_response(m) for m in msgs])


@router.get("/ai/usage", response_model=ApiResponse[AIUsageSummaryResponse])
def get_ai_usage_alias(
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    settings: Settings = Depends(get_settings),
) -> ApiResponse[AIUsageSummaryResponse]:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=business_id,
        header_business_id=x_business_id,
        permission="ai:read",
    )
    return ApiResponse(
        data=AIUsageService.get_usage_summary(
            db, business=ctx.business, settings=settings
        )
    )


@router.get("/ai/suggestions", response_model=ApiResponse[list[AISuggestionItem]])
def get_ai_suggestions_alias(
    business_id: uuid.UUID | None = Query(default=None),
    x_business_id: str | None = Header(default=None, alias="X-Business-Id"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[list[AISuggestionItem]]:
    ctx = _resolve_business_context(
        db=db,
        current_user=current_user,
        business_id_param=business_id,
        header_business_id=x_business_id,
        permission="ai:read",
    )
    return ApiResponse(data=AIContextService.get_suggestions(ctx))


# ---------------------------------------------------------------------------
# Phase 6 Agentic AI Action Proposals & Execution History
# ---------------------------------------------------------------------------


@router.get(
    "/businesses/{business_id}/ai/proposals",
    response_model=ApiResponse[list[AIActionProposalResponse]],
)
def list_ai_proposals(
    status_filter: str | None = Query(default=None, alias="status"),
    limit: int = Query(default=50, ge=1, le=200),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[list[AIActionProposalResponse]]:
    return ApiResponse(
        data=AIProposalService.list_proposals(
            db, business_id=context.business.id, status_filter=status_filter, limit=limit
        )
    )


@router.post(
    "/businesses/{business_id}/ai/proposals",
    response_model=ApiResponse[AIActionProposalResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_ai_proposal(
    payload: AIActionProposalCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:propose")),
) -> ApiResponse[AIActionProposalResponse]:
    return ApiResponse(
        data=AIProposalService.create_proposal(
            db, context=context, actor=current_user, payload=payload
        )
    )


@router.get(
    "/businesses/{business_id}/ai/proposals/{proposal_id}",
    response_model=ApiResponse[AIActionProposalResponse],
)
def get_ai_proposal(
    proposal_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("ai:read")),
) -> ApiResponse[AIActionProposalResponse]:
    return ApiResponse(
        data=AIProposalService.get_proposal(
            db, business_id=context.business.id, proposal_id=proposal_id
        )
    )


@router.post(
    "/businesses/{business_id}/ai/proposals/{proposal_id}/approve",
    response_model=ApiResponse[AIActionProposalResponse],
)
def approve_ai_proposal(
    proposal_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:approve")),
) -> ApiResponse[AIActionProposalResponse]:
    return ApiResponse(
        data=AIProposalService.approve_and_execute(
            db, context=context, actor=current_user, proposal_id=proposal_id
        )
    )


@router.post(
    "/businesses/{business_id}/ai/proposals/{proposal_id}/reject",
    response_model=ApiResponse[AIActionProposalResponse],
)
def reject_ai_proposal(
    proposal_id: uuid.UUID,
    payload: AIActionProposalRejectRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("ai:approve")),
) -> ApiResponse[AIActionProposalResponse]:
    return ApiResponse(
        data=AIProposalService.reject_proposal(
            db,
            context=context,
            actor=current_user,
            proposal_id=proposal_id,
            reason=payload.reason,
        )
    )
