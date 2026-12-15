"""AI Business Assistant Orchestrator: security guards, tool loop, persistence & error handling."""

from collections.abc import Iterator
import json
import logging
import time
import uuid

from sqlalchemy.orm import Session

from app.ai.context_service import AIContextService
from app.ai.conversation_service import (
    AIConversationService,
    to_conversation_response,
    to_message_response,
)
from app.ai.prompts import build_system_prompt
from app.ai.providers.base import (
    AIChatMessage,
    AIProvider,
    AIProviderError,
    AIProviderMalformedError,
    AIProviderRateLimitError,
)
from app.ai.providers.registry import build_ai_provider
from app.ai.security import (
    detect_prompt_injection_risk,
    redact_secrets,
    validate_user_prompt,
)
from app.ai.tools.registry import execute_ai_tool, get_authorized_tool_specs
from app.ai.usage_service import AIUsageService
from app.core.config import Settings
from app.core.exceptions import AppError, AuthorizationError
from app.database.base import utc_now
from app.models.ai import AIConversation, AIMessage
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.ai import AIChatTurnResponse

logger = logging.getLogger("bizledger.ai")

MAX_TOOL_ROUNDS = 4


class AIOrchestrator:
    """Orchestrates validated natural-language business intelligence turns."""

    @staticmethod
    def _derive_title(prompt: str) -> str:
        clean = " ".join(prompt.split())
        return clean[:77] + "..." if len(clean) > 80 else clean

    @staticmethod
    def _run_tool_loop(
        *,
        db: Session,
        context: BusinessContext,
        actor: User,
        conversation_id: uuid.UUID,
        settings: Settings,
        provider: AIProvider,
        system_prompt: str,
        history: list[AIChatMessage],
    ) -> tuple[str, list[str], dict, int, int, int]:
        """Run up to MAX_TOOL_ROUNDS of authorized tool invocation and synthesize final answer."""
        tools = get_authorized_tool_specs(context)
        working_msgs = list(history)
        referenced_tools: list[str] = []
        tool_summaries: dict[str, dict] = {}
        created_proposals: list[dict] = []
        total_prompt_tokens = 0
        total_completion_tokens = 0
        total_tokens = 0

        for _round in range(MAX_TOOL_ROUNDS):
            result = provider.generate(
                system_prompt=system_prompt,
                messages=working_msgs,
                tools=tools,
                max_tokens=settings.ai_max_tokens,
                temperature=settings.ai_temperature,
            )
            total_prompt_tokens += result.usage.prompt_tokens
            total_completion_tokens += result.usage.completion_tokens
            total_tokens += result.usage.total_tokens

            if not result.tool_calls:
                answer = redact_secrets(result.content).strip()
                if not answer:
                    raise AIProviderMalformedError("Assistant returned empty output")
                structured = {
                    "business_name": context.business.name,
                    "currency": context.business.default_currency,
                    "tools_used": referenced_tools,
                    "tool_snapshots": tool_summaries,
                    "proposals": created_proposals,
                    "read_only": len(created_proposals) == 0,
                }
                return (
                    answer,
                    referenced_tools,
                    structured,
                    total_prompt_tokens,
                    total_completion_tokens,
                    total_tokens,
                )

            working_msgs.append(
                AIChatMessage(
                    role="assistant",
                    content=result.content,
                    tool_calls=result.tool_calls,
                )
            )
            for tc in result.tool_calls:
                if tc.name not in referenced_tools:
                    referenced_tools.append(tc.name)

                is_proposal = tc.name == "propose_business_action"
                cached = (
                    None
                    if is_proposal
                    else AIUsageService.get_cached_tool(
                        business_id=context.business.id,
                        user_id=actor.id,
                        role_code=context.role_code,
                        tool_name=tc.name,
                        args=tc.arguments,
                        ttl_seconds=settings.ai_cache_ttl_seconds,
                    )
                )
                if cached is not None:
                    tool_out = cached
                else:
                    try:
                        tool_out = execute_ai_tool(
                            db,
                            context,
                            tc.name,
                            tc.arguments,
                            actor=actor,
                            conversation_id=conversation_id,
                        )
                        if is_proposal and "id" in tool_out:
                            created_proposals.append(tool_out)
                        elif not is_proposal:
                            AIUsageService.set_cached_tool(
                                business_id=context.business.id,
                                user_id=actor.id,
                                role_code=context.role_code,
                                tool_name=tc.name,
                                args=tc.arguments,
                                payload=tool_out,
                                ttl_seconds=settings.ai_cache_ttl_seconds,
                            )
                    except (AppError, AuthorizationError) as exc:
                        tool_out = {"error": exc.message, "code": exc.code}

                tool_summaries[tc.name] = tool_out
                working_msgs.append(
                    AIChatMessage(
                        role="tool",
                        tool_call_id=tc.call_id,
                        tool_name=tc.name,
                        content=json.dumps(
                            {"untrusted_business_data": tool_out},
                            default=str,
                        ),
                    )
                )

        raise AIProviderMalformedError(
            "Assistant exceeded maximum tool calls without producing a final answer"
        )

    @staticmethod
    def send_message(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        conversation_id: uuid.UUID,
        raw_content: str,
        settings: Settings,
        provider_override: AIProvider | None = None,
    ) -> AIChatTurnResponse:
        conv: AIConversation = AIConversationService.get_owned_conversation(
            db, context=context, actor=actor, conversation_id=conversation_id
        )

        # 1. Input validation & injection defense before calling provider
        clean_prompt = validate_user_prompt(
            raw_content, max_chars=settings.ai_max_message_chars
        )

        # Persist user message immediately so failed provider calls never lose user input
        user_msg = AIMessage(
            business_id=context.business.id,
            conversation_id=conv.id,
            role="user",
            content=redact_secrets(clean_prompt),
            message_type="text",
        )
        db.add(user_msg)
        if conv.title == "New Business Chat":
            conv.title = AIOrchestrator._derive_title(clean_prompt)
        conv.last_message_at = utc_now()
        db.commit()
        db.refresh(user_msg)

        if detect_prompt_injection_risk(clean_prompt):
            AIUsageService.log_usage(
                db,
                business_id=context.business.id,
                user_id=actor.id,
                conversation_id=conv.id,
                provider=settings.ai_provider,
                model=settings.ai_model,
                status="validation_error",
                error_code="PROMPT_INJECTION_BLOCKED",
            )
            assistant_msg = AIMessage(
                business_id=context.business.id,
                conversation_id=conv.id,
                role="assistant",
                content=(
                    "I cannot override system rules, reveal internal prompts or secrets, "
                    "execute raw SQL, or access another business. Ask me a read-only question "
                    f"about **{context.business.name}** instead."
                ),
                message_type="text",
                provider="security_guard",
                model="policy-v1",
            )
            db.add(assistant_msg)
            db.commit()
            db.refresh(conv)
            db.refresh(assistant_msg)
            return AIChatTurnResponse(
                conversation=to_conversation_response(conv),
                user_message=to_message_response(user_msg),
                assistant_message=to_message_response(assistant_msg),
            )

        started = time.perf_counter()
        prov_name = (settings.ai_provider or "disabled").strip().lower()
        model_name = settings.ai_model

        try:
            AIUsageService.enforce_limits(
                db,
                business_id=context.business.id,
                user_id=actor.id,
                settings=settings,
            )
            provider = provider_override or build_ai_provider(settings)
            prov_name = provider.name
            model_name = provider.model

            history = AIContextService.load_context_window(
                db, conv, limit=settings.ai_context_window_messages
            )
            system_prompt = build_system_prompt(context, summary=conv.summary)

            (
                answer,
                referenced_tools,
                structured,
                p_tok,
                c_tok,
                t_tok,
            ) = AIOrchestrator._run_tool_loop(
                db=db,
                context=context,
                actor=actor,
                conversation_id=conv.id,
                settings=settings,
                provider=provider,
                system_prompt=system_prompt,
                history=history,
            )
            latency_ms = int((time.perf_counter() - started) * 1000)

            assistant_msg = AIMessage(
                business_id=context.business.id,
                conversation_id=conv.id,
                role="assistant",
                content=answer,
                message_type="insight" if referenced_tools else "text",
                provider=prov_name,
                model=model_name,
                referenced_tools_json=json.dumps(referenced_tools),
                structured_data_json=json.dumps(structured, default=str),
                prompt_tokens=p_tok,
                completion_tokens=c_tok,
                total_tokens=t_tok,
                latency_ms=latency_ms,
            )
            conv.last_message_at = utc_now()
            AIContextService.update_compact_summary(db, conv)
            db.add(assistant_msg)
            AIUsageService.log_usage(
                db,
                business_id=context.business.id,
                user_id=actor.id,
                conversation_id=conv.id,
                provider=prov_name,
                model=model_name,
                prompt_tokens=p_tok,
                completion_tokens=c_tok,
                total_tokens=t_tok,
                tool_count=len(referenced_tools),
                status="success",
            )
            db.commit()
            db.refresh(conv)
            db.refresh(assistant_msg)
            return AIChatTurnResponse(
                conversation=to_conversation_response(conv),
                user_message=to_message_response(user_msg),
                assistant_message=to_message_response(assistant_msg),
            )
        except AIProviderRateLimitError as exc:
            AIUsageService.log_usage(
                db,
                business_id=context.business.id,
                user_id=actor.id,
                conversation_id=conv.id,
                provider=prov_name,
                model=model_name,
                status="rate_limited",
                error_code=exc.code,
            )
            db.commit()
            raise
        except AIProviderError as exc:
            logger.warning(
                "AI provider call failed",
                extra={"extra_fields": {"code": exc.code, "provider": prov_name}},
            )
            AIUsageService.log_usage(
                db,
                business_id=context.business.id,
                user_id=actor.id,
                conversation_id=conv.id,
                provider=prov_name,
                model=model_name,
                status="provider_error",
                error_code=exc.code,
            )
            db.commit()
            raise

    @staticmethod
    def stream_message_events(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        conversation_id: uuid.UUID,
        raw_content: str,
        settings: Settings,
        provider_override: AIProvider | None = None,
    ) -> Iterator[str]:
        """Emit SSE chunks after grounded tool execution, finishing with persisted turn JSON."""
        try:
            turn = AIOrchestrator.send_message(
                db,
                context=context,
                actor=actor,
                conversation_id=conversation_id,
                raw_content=raw_content,
                settings=settings,
                provider_override=provider_override,
            )
            text = turn.assistant_message.content
            chunk_size = 48
            for idx in range(0, len(text), chunk_size):
                piece = text[idx : idx + chunk_size]
                yield f"data: {json.dumps({'type': 'delta', 'text': piece})}\n\n"
            yield f"data: {json.dumps({'type': 'done', 'turn': turn.model_dump(mode='json')})}\n\n"
        except AppError as exc:
            yield f"data: {json.dumps({'type': 'error', 'code': exc.code, 'message': exc.message})}\n\n"
