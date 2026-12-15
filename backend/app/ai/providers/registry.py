"""AI provider factory resolving runtime provider adapters from typed Settings."""

from app.ai.providers.base import AIProvider, AIProviderUnavailableError
from app.ai.providers.gemini_provider import GeminiAIProvider
from app.ai.providers.mock_provider import MockAIProvider
from app.ai.providers.openai_provider import OpenAICompatibleProvider
from app.core.config import Settings


def build_ai_provider(settings: Settings) -> AIProvider:
    """Instantiate configured provider adapter without exposing secrets."""
    provider_name = (settings.ai_provider or "disabled").strip().lower()
    if provider_name == "gemini":
        return GeminiAIProvider(
            api_key=settings.ai_api_key,
            model=settings.ai_model or "gemini-2.5-flash",
            timeout_seconds=settings.ai_timeout_seconds,
            max_retries=settings.ai_max_retries,
            base_url=settings.ai_base_url,
        )
    if provider_name == "openai":
        return OpenAICompatibleProvider(
            api_key=settings.ai_api_key,
            model=settings.ai_model or "gpt-4o-mini",
            timeout_seconds=settings.ai_timeout_seconds,
            max_retries=settings.ai_max_retries,
            base_url=settings.ai_base_url,
        )
    if provider_name == "mock":
        return MockAIProvider()
    raise AIProviderUnavailableError("AI assistant is disabled on this server")
