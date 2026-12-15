"""AI cost controls: sliding-window rate limiting, daily token caps, tool result TTL cache, and usage logging."""

from collections import defaultdict, deque
from datetime import datetime, timedelta, timezone
from decimal import Decimal
import hashlib
import json
import threading
import time
from typing import Any
import uuid

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.ai.providers.base import AIProviderRateLimitError
from app.core.config import Settings
from app.database.base import utc_now
from app.models.ai import AIUsageLog
from app.models.business import Business
from app.schemas.ai import AIUsageSummaryResponse

_LOCK = threading.Lock()
# Per-user sliding window timestamps (monotonic seconds)
_USER_REQUEST_WINDOWS: dict[str, deque[float]] = defaultdict(deque)
# Safe read-only tool cache scoped strictly by (business_id, user_id, role_code, tool_name, args_hash)
_TOOL_CACHE: dict[str, tuple[float, dict[str, Any]]] = {}

# Approximate conservative USD cost per 1M tokens for accounting visibility only
_USD_PER_1M_PROMPT = Decimal("0.15")
_USD_PER_1M_COMPLETION = Decimal("0.60")


def reset_ai_runtime_state() -> None:
    """Clear in-memory rate-limit windows and read-only cache (useful in tests)."""
    with _LOCK:
        _USER_REQUEST_WINDOWS.clear()
        _TOOL_CACHE.clear()


def _estimate_cost(prompt_tokens: int, completion_tokens: int) -> Decimal:
    cost = (
        Decimal(prompt_tokens) * _USD_PER_1M_PROMPT
        + Decimal(completion_tokens) * _USD_PER_1M_COMPLETION
    ) / Decimal("1000000")
    return cost.quantize(Decimal("0.000001"))


class AIUsageService:
    """Enforces request rate limits, daily business token budgets, and caches safe tool outputs."""

    @staticmethod
    def enforce_limits(
        db: Session,
        *,
        business_id: uuid.UUID,
        user_id: uuid.UUID,
        settings: Settings,
    ) -> None:
        """Check per-user per-minute rate limit and per-business daily token budget."""
        now_mono = time.monotonic()
        max_per_min = max(1, settings.ai_user_rate_limit_per_minute)
        key = f"{business_id}:{user_id}"

        with _LOCK:
            dq = _USER_REQUEST_WINDOWS[key]
            while dq and now_mono - dq[0] >= 60.0:
                dq.popleft()
            if len(dq) >= max_per_min:
                raise AIProviderRateLimitError(
                    f"Rate limit exceeded ({max_per_min} AI requests/minute). Please wait briefly."
                )
            dq.append(now_mono)

        # Enforce daily business token quota from persisted usage logs
        day_start = utc_now().replace(hour=0, minute=0, second=0, microsecond=0)
        tokens_today = int(
            db.scalar(
                select(func.coalesce(func.sum(AIUsageLog.total_tokens), 0)).where(
                    AIUsageLog.business_id == business_id,
                    AIUsageLog.created_at >= day_start,
                )
            )
            or 0
        )
        if tokens_today >= settings.ai_daily_token_limit_per_business:
            raise AIProviderRateLimitError(
                "Daily AI token limit reached for this business."
            )

    @staticmethod
    def get_cached_tool(
        *,
        business_id: uuid.UUID,
        user_id: uuid.UUID,
        role_code: str,
        tool_name: str,
        args: dict[str, Any] | None,
        ttl_seconds: int,
    ) -> dict[str, Any] | None:
        if ttl_seconds <= 0:
            return None
        digest = hashlib.sha256(
            json.dumps(args or {}, sort_keys=True, default=str).encode("utf-8")
        ).hexdigest()[:16]
        cache_key = f"{business_id}:{user_id}:{role_code}:{tool_name}:{digest}"
        now_mono = time.monotonic()
        with _LOCK:
            entry = _TOOL_CACHE.get(cache_key)
            if entry and (now_mono - entry[0]) < ttl_seconds:
                return entry[1]
            if entry:
                _TOOL_CACHE.pop(cache_key, None)
        return None

    @staticmethod
    def set_cached_tool(
        *,
        business_id: uuid.UUID,
        user_id: uuid.UUID,
        role_code: str,
        tool_name: str,
        args: dict[str, Any] | None,
        payload: dict[str, Any],
        ttl_seconds: int,
    ) -> None:
        if ttl_seconds <= 0:
            return
        digest = hashlib.sha256(
            json.dumps(args or {}, sort_keys=True, default=str).encode("utf-8")
        ).hexdigest()[:16]
        cache_key = f"{business_id}:{user_id}:{role_code}:{tool_name}:{digest}"
        with _LOCK:
            if len(_TOOL_CACHE) > 512:
                _TOOL_CACHE.clear()
            _TOOL_CACHE[cache_key] = (time.monotonic(), payload)

    @staticmethod
    def log_usage(
        db: Session,
        *,
        business_id: uuid.UUID,
        user_id: uuid.UUID,
        conversation_id: uuid.UUID | None,
        provider: str,
        model: str,
        prompt_tokens: int = 0,
        completion_tokens: int = 0,
        total_tokens: int = 0,
        tool_count: int = 0,
        status: str = "success",
        error_code: str | None = None,
    ) -> AIUsageLog:
        computed_total = total_tokens or (prompt_tokens + completion_tokens)
        row = AIUsageLog(
            business_id=business_id,
            user_id=user_id,
            conversation_id=conversation_id,
            provider=provider[:40],
            model=model[:80],
            prompt_tokens=prompt_tokens,
            completion_tokens=completion_tokens,
            total_tokens=computed_total,
            estimated_cost_usd=_estimate_cost(prompt_tokens, completion_tokens),
            tool_count=tool_count,
            status=status,
            error_code=error_code[:60] if error_code else None,
        )
        db.add(row)
        db.flush()
        return row

    @staticmethod
    def get_usage_summary(
        db: Session, *, business: Business, settings: Settings
    ) -> AIUsageSummaryResponse:
        day_start = utc_now().replace(hour=0, minute=0, second=0, microsecond=0)
        today_rows = db.execute(
            select(
                func.count(AIUsageLog.id),
                func.coalesce(func.sum(AIUsageLog.total_tokens), 0),
                func.coalesce(func.sum(AIUsageLog.estimated_cost_usd), Decimal("0")),
            ).where(
                AIUsageLog.business_id == business.id,
                AIUsageLog.created_at >= day_start,
            )
        ).one()

        all_time_tokens = int(
            db.scalar(
                select(func.coalesce(func.sum(AIUsageLog.total_tokens), 0)).where(
                    AIUsageLog.business_id == business.id
                )
            )
            or 0
        )

        req_today = int(today_rows[0] or 0)
        tok_today = int(today_rows[1] or 0)
        cost_today = Decimal(today_rows[2] or 0).quantize(Decimal("0.000001"))
        limit = max(1, settings.ai_daily_token_limit_per_business)
        prov = (settings.ai_provider or "disabled").strip().lower()
        is_configured = prov == "mock" or (
            prov in {"gemini", "openai"} and bool((settings.ai_api_key or "").strip())
        )

        return AIUsageSummaryResponse(
            business_id=business.id,
            provider=prov,
            model=settings.ai_model,
            is_configured=is_configured,
            requests_today=req_today,
            tokens_used_today=tok_today,
            daily_token_limit=limit,
            tokens_remaining_today=max(0, limit - tok_today),
            rate_limit_per_minute=settings.ai_user_rate_limit_per_minute,
            estimated_cost_usd_today=cost_today,
            total_tokens_all_time=all_time_tokens,
        )
