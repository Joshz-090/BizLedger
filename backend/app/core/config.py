"""Environment-based application configuration."""

from functools import lru_cache
from typing import Annotated

from pydantic import Field, field_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict


class Settings(BaseSettings):
    """Typed application settings loaded from environment variables or .env."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    app_name: str = "BizLedger API"
    app_env: str = "development"
    app_debug: bool = False
    app_secret_key: str = ""
    api_v1_prefix: str = "/api/v1"

    host: str = "0.0.0.0"
    port: int = 8000

    cors_origins: Annotated[list[str], NoDecode] = Field(
        default_factory=lambda: [
            "http://localhost:3000",
            "http://localhost:8080",
            "http://127.0.0.1:8000",
        ]
    )

    log_level: str = "INFO"
    log_format: str = "json"

    database_url: str = "postgresql+psycopg://postgres:postgres@localhost:5432/bizledger"
    test_database_url: str | None = None
    db_pool_size: int = 5
    db_max_overflow: int = 10
    db_echo: bool = False

    supabase_url: str = "https://example.supabase.co"
    supabase_anon_key: str = ""
    supabase_service_role_key: str = ""
    supabase_jwks_url_override: str | None = Field(
        default=None, validation_alias="SUPABASE_JWKS_URL"
    )
    supabase_jwt_secret: str = ""
    supabase_jwt_audience: str = "authenticated"
    supabase_jwks_cache_seconds: int = 300

    # AI Assistant (Backend-only; NEVER expose AI_API_KEY to mobile clients)
    ai_provider: str = "gemini"
    ai_model: str = "gemini-3.5-flash-lite"
    ai_api_key: str = ""
    ai_base_url: str | None = None
    ai_max_tokens: int = 1200
    ai_temperature: float = 0.2
    ai_timeout_seconds: float = 25.0
    ai_max_retries: int = 2
    ai_max_message_chars: int = 2000
    ai_context_window_messages: int = 12
    ai_user_rate_limit_per_minute: int = 20
    ai_daily_token_limit_per_business: int = 100000
    ai_cache_ttl_seconds: int = 60

    # Phase 7 Integrations & Phase 8 Production Security / Monitoring
    integration_encryption_key: str = ""
    api_rate_limit_per_minute: int = 120
    max_upload_bytes: int = 2_097_152  # 2 MB
    enable_security_headers: bool = True
    backup_dir: str = "backups"
    backup_retention_days: int = 30

    @field_validator("cors_origins", mode="before")
    @classmethod
    def parse_cors_origins(cls, value: object) -> list[str]:
        """Accept either a JSON list or comma-separated string of origins."""
        if isinstance(value, list):
            return [str(item).strip() for item in value if str(item).strip()]
        if isinstance(value, str):
            stripped = value.strip()
            if not stripped:
                return []
            if stripped.startswith("["):
                import json

                parsed = json.loads(stripped)
                return [str(item).strip() for item in parsed if str(item).strip()]
            return [part.strip() for part in stripped.split(",") if part.strip()]
        raise ValueError("Invalid CORS_ORIGINS format")

    @property
    def supabase_jwks_url(self) -> str:
        """Return the Supabase Auth JWKS endpoint URL."""
        if self.supabase_jwks_url_override:
            return self.supabase_jwks_url_override.strip()
        return f"{self.supabase_url.rstrip('/')}/auth/v1/.well-known/jwks.json"

    @property
    def supabase_issuer(self) -> str:
        """Return the expected Supabase JWT issuer URL."""
        return f"{self.supabase_url.rstrip('/')}/auth/v1"


@lru_cache
def get_settings() -> Settings:
    """Return cached settings instance."""
    return Settings()
