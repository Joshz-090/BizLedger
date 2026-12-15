"""Provider-independent AI abstraction layer (interfaces, models, and exceptions)."""

from abc import ABC, abstractmethod
from collections.abc import Iterator
from dataclasses import dataclass, field
from typing import Any

from app.core.exceptions import AppError


class AIProviderError(AppError):
    """Base error raised when communicating with an external AI provider."""

    def __init__(
        self,
        message: str,
        *,
        code: str = "AI_PROVIDER_ERROR",
        status_code: int = 502,
        details: Any = None,
    ) -> None:
        super().__init__(message, code=code, status_code=status_code, details=details)


class AIProviderUnavailableError(AIProviderError):
    """Raised when the AI provider is unconfigured, disabled, or unreachable."""

    def __init__(self, message: str = "AI service is currently unavailable") -> None:
        super().__init__(message, code="AI_UNAVAILABLE", status_code=503)


class AIProviderAuthError(AIProviderError):
    """Raised when backend AI provider credentials are missing or rejected."""

    def __init__(
        self, message: str = "AI provider authentication failed on server"
    ) -> None:
        super().__init__(message, code="AI_AUTH_FAILED", status_code=503)


class AIProviderRateLimitError(AIProviderError):
    """Raised when an upstream provider or internal rate quota rejects requests."""

    def __init__(
        self, message: str = "AI rate limit reached. Please retry shortly."
    ) -> None:
        super().__init__(message, code="AI_RATE_LIMITED", status_code=429)


class AIProviderTimeoutError(AIProviderError):
    """Raised when an AI provider request exceeds configured timeout."""

    def __init__(
        self, message: str = "AI request timed out. Please try again."
    ) -> None:
        super().__init__(message, code="AI_TIMEOUT", status_code=504)


class AIProviderMalformedError(AIProviderError):
    """Raised when a provider returns malformed or unexpected output."""

    def __init__(
        self, message: str = "AI provider returned an unreadable response"
    ) -> None:
        super().__init__(message, code="AI_MALFORMED_RESPONSE", status_code=502)


@dataclass(frozen=True)
class AIProviderCapabilities:
    supports_tool_calling: bool = True
    supports_streaming: bool = True
    supports_structured_output: bool = True


@dataclass(frozen=True)
class AIToolSpec:
    name: str
    description: str
    parameters_schema: dict[str, Any]


@dataclass(frozen=True)
class AIToolCall:
    call_id: str
    name: str
    arguments: dict[str, Any]
    thought_signature: str | None = None


@dataclass(frozen=True)
class AIChatMessage:
    role: str  # system | user | assistant | tool
    content: str
    tool_calls: tuple[AIToolCall, ...] = ()
    tool_call_id: str | None = None
    tool_name: str | None = None


@dataclass(frozen=True)
class AIUsageMetrics:
    prompt_tokens: int = 0
    completion_tokens: int = 0
    total_tokens: int = 0


@dataclass(frozen=True)
class AIProviderResponse:
    content: str
    provider: str
    model: str
    tool_calls: tuple[AIToolCall, ...] = ()
    usage: AIUsageMetrics = field(default_factory=AIUsageMetrics)
    finish_reason: str = "stop"
    raw_metadata: dict[str, Any] = field(default_factory=dict)


@dataclass(frozen=True)
class AIStreamChunk:
    delta_text: str = ""
    is_final: bool = False
    usage: AIUsageMetrics | None = None
    tool_calls: tuple[AIToolCall, ...] = ()


class AIProvider(ABC):
    """Abstract adapter interface implemented by Gemini, OpenAI, and Mock providers."""

    name: str
    model: str
    capabilities: AIProviderCapabilities

    @abstractmethod
    def generate(
        self,
        *,
        system_prompt: str,
        messages: list[AIChatMessage],
        tools: list[AIToolSpec],
        max_tokens: int,
        temperature: float,
    ) -> AIProviderResponse:
        """Execute a synchronous chat completion round, returning text or tool calls."""

    def stream(
        self,
        *,
        system_prompt: str,
        messages: list[AIChatMessage],
        tools: list[AIToolSpec],
        max_tokens: int,
        temperature: float,
    ) -> Iterator[AIStreamChunk]:
        """Stream response chunks; defaults to single-chunk fallback if streaming unused."""
        result = self.generate(
            system_prompt=system_prompt,
            messages=messages,
            tools=tools,
            max_tokens=max_tokens,
            temperature=temperature,
        )
        yield AIStreamChunk(
            delta_text=result.content,
            is_final=True,
            usage=result.usage,
            tool_calls=result.tool_calls,
        )
