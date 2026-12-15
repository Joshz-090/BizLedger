"""User- and business-isolated AI conversation persistence service."""

import json
import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.exceptions import AuthorizationError, NotFoundError
from app.database.base import utc_now
from app.models.ai import AIConversation, AIMessage
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.ai import (
    AIConversationDetailResponse,
    AIConversationResponse,
    AIConversationUpdateRequest,
    AIMessageResponse,
)


def to_message_response(msg: AIMessage) -> AIMessageResponse:
    try:
        tools = (
            json.loads(msg.referenced_tools_json)
            if msg.referenced_tools_json
            else []
        )
        if not isinstance(tools, list):
            tools = []
    except ValueError:
        tools = []

    try:
        structured = (
            json.loads(msg.structured_data_json)
            if msg.structured_data_json
            else None
        )
        if structured is not None and not isinstance(structured, dict):
            structured = None
    except ValueError:
        structured = None

    return AIMessageResponse(
        id=msg.id,
        business_id=msg.business_id,
        conversation_id=msg.conversation_id,
        role=msg.role,
        content=msg.content,
        message_type=msg.message_type,
        provider=msg.provider,
        model=msg.model,
        referenced_tools=[str(t) for t in tools],
        structured_data=structured,
        prompt_tokens=msg.prompt_tokens,
        completion_tokens=msg.completion_tokens,
        total_tokens=msg.total_tokens,
        latency_ms=msg.latency_ms,
        created_at=msg.created_at,
    )


def to_conversation_response(conv: AIConversation) -> AIConversationResponse:
    return AIConversationResponse.model_validate(conv)


class AIConversationService:
    """Manages private user-owned AI conversations scoped to an active business."""

    @staticmethod
    def get_owned_conversation(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        conversation_id: uuid.UUID,
    ) -> AIConversation:
        conv = db.scalar(
            select(AIConversation).where(AIConversation.id == conversation_id)
        )
        if conv is None:
            raise NotFoundError("Conversation not found")
        if conv.business_id != context.business.id:
            raise AuthorizationError("Conversation does not belong to this business")
        if conv.user_id != actor.id:
            raise AuthorizationError("You can only access your own conversations")
        return conv

    @staticmethod
    def create_conversation(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        title: str | None = None,
    ) -> AIConversation:
        now = utc_now()
        conv = AIConversation(
            business_id=context.business.id,
            user_id=actor.id,
            title=title or "New Business Chat",
            status="active",
            last_message_at=now,
        )
        db.add(conv)
        db.commit()
        db.refresh(conv)
        return conv

    @staticmethod
    def list_conversations(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        limit: int = 30,
        offset: int = 0,
    ) -> list[AIConversation]:
        return list(
            db.scalars(
                select(AIConversation)
                .where(
                    AIConversation.business_id == context.business.id,
                    AIConversation.user_id == actor.id,
                    AIConversation.status == "active",
                )
                .order_by(AIConversation.last_message_at.desc())
                .limit(limit)
                .offset(offset)
            ).all()
        )

    @staticmethod
    def get_conversation_detail(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        conversation_id: uuid.UUID,
    ) -> AIConversationDetailResponse:
        conv = AIConversationService.get_owned_conversation(
            db, context=context, actor=actor, conversation_id=conversation_id
        )
        msgs = list(
            db.scalars(
                select(AIMessage)
                .where(
                    AIMessage.business_id == context.business.id,
                    AIMessage.conversation_id == conv.id,
                )
                .order_by(AIMessage.created_at.asc())
            ).all()
        )
        return AIConversationDetailResponse(
            **to_conversation_response(conv).model_dump(),
            messages=[to_message_response(m) for m in msgs],
        )

    @staticmethod
    def update_conversation(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        conversation_id: uuid.UUID,
        payload: AIConversationUpdateRequest,
    ) -> AIConversation:
        conv = AIConversationService.get_owned_conversation(
            db, context=context, actor=actor, conversation_id=conversation_id
        )
        if payload.title is not None:
            conv.title = payload.title
        if payload.status is not None:
            conv.status = payload.status
        db.commit()
        db.refresh(conv)
        return conv

    @staticmethod
    def delete_conversation(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        conversation_id: uuid.UUID,
    ) -> None:
        conv = AIConversationService.get_owned_conversation(
            db, context=context, actor=actor, conversation_id=conversation_id
        )
        db.delete(conv)
        db.commit()

    @staticmethod
    def list_messages(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        conversation_id: uuid.UUID,
        limit: int = 50,
        offset: int = 0,
    ) -> list[AIMessage]:
        conv = AIConversationService.get_owned_conversation(
            db, context=context, actor=actor, conversation_id=conversation_id
        )
        return list(
            db.scalars(
                select(AIMessage)
                .where(
                    AIMessage.business_id == context.business.id,
                    AIMessage.conversation_id == conv.id,
                )
                .order_by(AIMessage.created_at.asc())
                .limit(limit)
                .offset(offset)
            ).all()
        )
