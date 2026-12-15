"""Structured logging with request correlation and secret redaction."""

import contextvars
import json
import logging
import sys
from datetime import datetime, timezone
from typing import Any

request_id_ctx_var: contextvars.ContextVar[str | None] = contextvars.ContextVar(
    "request_id", default=None
)

REDACTED_KEYS = frozenset(
    {
        "authorization",
        "password",
        "token",
        "access_token",
        "refresh_token",
        "secret",
        "app_secret_key",
        "service_role_key",
        "supabase_service_role_key",
        "supabase_jwt_secret",
        "ai_api_key",
        "openai_api_key",
        "gemini_api_key",
        "api_key",
        "x-goog-api-key",
    }
)


def sanitize_log_data(data: Any) -> Any:
    """Recursively mask sensitive keys so secrets never reach log sinks."""
    if isinstance(data, dict):
        sanitized: dict[str, Any] = {}
        for key, value in data.items():
            if str(key).lower() in REDACTED_KEYS:
                sanitized[str(key)] = "[REDACTED]"
            else:
                sanitized[str(key)] = sanitize_log_data(value)
        return sanitized
    if isinstance(data, list):
        return [sanitize_log_data(item) for item in data]
    return data


class JsonFormatter(logging.Formatter):
    """Emit structured JSON log lines."""

    def format(self, record: logging.LogRecord) -> str:
        payload: dict[str, Any] = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        request_id = request_id_ctx_var.get()
        if request_id:
            payload["request_id"] = request_id

        extra = getattr(record, "extra_fields", None)
        if isinstance(extra, dict):
            payload.update(sanitize_log_data(extra))

        if record.exc_info:
            payload["exception"] = self.formatException(record.exc_info)

        return json.dumps(payload, default=str)


def configure_logging(level: str = "INFO", log_format: str = "json") -> None:
    """Configure root and uvicorn loggers consistently."""
    root_logger = logging.getLogger()
    root_logger.handlers.clear()

    handler = logging.StreamHandler(sys.stdout)
    if log_format.lower() == "json":
        handler.setFormatter(JsonFormatter())
    else:
        handler.setFormatter(
            logging.Formatter("%(asctime)s %(levelname)s [%(name)s] %(message)s")
        )

    root_logger.addHandler(handler)
    root_logger.setLevel(level.upper())

    for noisy_logger in ("uvicorn.access",):
        logging.getLogger(noisy_logger).setLevel(logging.WARNING)
