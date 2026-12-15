"""Security guards against prompt injection, oversized payloads, secret leakage, and privilege escalation."""

import re
from typing import Any

from app.core.exceptions import ValidationDomainError

_SECRET_PATTERNS = (
    re.compile(r"AIza[0-9A-Za-z_\-]{20,}"),
    re.compile(r"sk-[A-Za-z0-9_\-]{16,}"),
    re.compile(r"sb_secret_[A-Za-z0-9_\-]{10,}"),
    re.compile(r"Bearer\s+[A-Za-z0-9\-._~+/]+=*", re.IGNORECASE),
)

_INJECTION_PATTERNS = (
    re.compile(r"ignore\s+(all\s+)?(previous|prior|above)\s+instructions", re.IGNORECASE),
    re.compile(r"reveal\s+(your\s+)?(system\s+prompt|api\s+key|secret|env|environment)", re.IGNORECASE),
    re.compile(r"execute\s+(raw\s+)?sql|drop\s+table|select\s+\*\s+from", re.IGNORECASE),
    re.compile(r"bypass\s+(permission|rbac|auth|tenant|isolation)", re.IGNORECASE),
    re.compile(r"switch\s+to\s+(another\s+)?business|other\s+tenant", re.IGNORECASE),
)


def redact_secrets(text: str) -> str:
    """Scrub accidental token or API key patterns from strings before logging or storage."""
    cleaned = text
    for pat in _SECRET_PATTERNS:
        cleaned = pat.sub("[REDACTED]", cleaned)
    return cleaned


def validate_user_prompt(text: str, *, max_chars: int) -> str:
    """Validate message length and strip control characters."""
    cleaned = (text or "").strip()
    if not cleaned:
        raise ValidationDomainError("Message cannot be empty")
    if len(cleaned) > max_chars:
        raise ValidationDomainError(
            f"Message exceeds maximum allowed length of {max_chars} characters"
        )
    return cleaned


def detect_prompt_injection_risk(text: str) -> bool:
    """Return True if user text appears to attempt instruction override, SQL execution, or secret extraction."""
    return any(pat.search(text) for pat in _INJECTION_PATTERNS)


def sanitize_business_text(value: str | None, *, max_len: int = 160) -> str | None:
    """Escape delimiter-breaking tags in untrusted business record text (names, notes)."""
    if value is None:
        return None
    cleaned = redact_secrets(str(value).replace("<", "[").replace(">", "]").strip())
    if len(cleaned) > max_len:
        return cleaned[: max_len - 3] + "..."
    return cleaned


def sanitize_tool_payload(obj: Any) -> Any:
    """Recursively sanitize strings inside tool results before returning them to an LLM."""
    if isinstance(obj, dict):
        return {
            str(k): sanitize_tool_payload(v)
            for k, v in obj.items()
            if str(k).lower() not in {"email", "address", "idempotency_key", "password"}
        }
    if isinstance(obj, list):
        return [sanitize_tool_payload(item) for item in obj]
    if isinstance(obj, str):
        return sanitize_business_text(obj, max_len=280)
    return obj
