"""Supabase Auth JWT verification and principal extraction."""

from dataclasses import dataclass
from functools import lru_cache
from typing import Any
import uuid

import jwt
from jwt import InvalidTokenError, PyJWKClient

from app.core.config import Settings, get_settings
from app.core.exceptions import AuthenticationError

SUPPORTED_ASYMMETRIC_ALGS = ("ES256", "RS256", "EdDSA")


@dataclass(frozen=True)
class AuthenticatedPrincipal:
    """Verified identity claims extracted from a Supabase JWT."""

    auth_user_id: uuid.UUID
    email: str
    full_name: str
    phone: str | None
    raw_claims: dict[str, Any]


class SupabaseJWTVerifier:
    """Verify Supabase access tokens via JWKS (asymmetric) or HS256 secret."""

    def __init__(self, settings: Settings, jwk_client: PyJWKClient | None = None) -> None:
        self._settings = settings
        self._jwk_client = jwk_client

    def _get_jwk_client(self) -> PyJWKClient:
        if self._jwk_client is None:
            self._jwk_client = PyJWKClient(
                self._settings.supabase_jwks_url,
                cache_jwk_set=True,
                lifespan=self._settings.supabase_jwks_cache_seconds,
            )
        return self._jwk_client

    def verify_token(self, token: str) -> AuthenticatedPrincipal:
        """Decode and validate a Supabase JWT, returning an AuthenticatedPrincipal."""
        if not token or not token.strip():
            raise AuthenticationError("Missing bearer token")

        try:
            header = jwt.get_unverified_header(token)
        except InvalidTokenError as exc:
            raise AuthenticationError("Malformed authentication token") from exc

        alg = str(header.get("alg") or "")
        decode_kwargs: dict[str, Any] = {
            "audience": self._settings.supabase_jwt_audience,
            "issuer": self._settings.supabase_issuer,
            "options": {"require": ["exp", "sub"]},
        }

        try:
            if alg == "HS256":
                if not self._settings.supabase_jwt_secret:
                    raise AuthenticationError("HS256 JWT verification is not configured")
                claims = jwt.decode(
                    token,
                    self._settings.supabase_jwt_secret,
                    algorithms=["HS256"],
                    **decode_kwargs,
                )
            elif alg in SUPPORTED_ASYMMETRIC_ALGS:
                signing_key = self._get_jwk_client().get_signing_key_from_jwt(token)
                claims = jwt.decode(
                    token,
                    signing_key.key,
                    algorithms=[alg],
                    **decode_kwargs,
                )
            else:
                raise AuthenticationError("Unsupported authentication token algorithm")
        except AuthenticationError:
            raise
        except InvalidTokenError as exc:
            raise AuthenticationError("Invalid or expired authentication token") from exc
        except Exception as exc:
            raise AuthenticationError("Unable to verify authentication token") from exc

        sub_raw = claims.get("sub")
        try:
            auth_user_id = uuid.UUID(str(sub_raw))
        except (ValueError, TypeError) as exc:
            raise AuthenticationError("Token subject is not a valid user identifier") from exc

        email = str(claims.get("email") or "").strip().lower()
        if not email:
            raise AuthenticationError("Authenticated token is missing an email claim")

        user_meta = claims.get("user_metadata")
        if not isinstance(user_meta, dict):
            user_meta = {}

        full_name = str(
            user_meta.get("full_name") or user_meta.get("name") or email.split("@")[0]
        ).strip()
        phone_raw = claims.get("phone") or user_meta.get("phone")
        phone = str(phone_raw).strip() if phone_raw else None

        return AuthenticatedPrincipal(
            auth_user_id=auth_user_id,
            email=email,
            full_name=full_name,
            phone=phone,
            raw_claims=claims,
        )


@lru_cache
def get_cached_jwt_verifier(
    supabase_url: str,
    supabase_jwt_secret: str,
    supabase_jwt_audience: str,
    supabase_jwks_cache_seconds: int,
) -> SupabaseJWTVerifier:
    """Return a cached verifier keyed by JWT verification settings."""
    settings = Settings(
        supabase_url=supabase_url,
        supabase_jwt_secret=supabase_jwt_secret,
        supabase_jwt_audience=supabase_jwt_audience,
        supabase_jwks_cache_seconds=supabase_jwks_cache_seconds,
    )
    return SupabaseJWTVerifier(settings=settings)


def build_jwt_verifier(settings: Settings | None = None) -> SupabaseJWTVerifier:
    """Resolve a SupabaseJWTVerifier for the given or default settings."""
    cfg = settings or get_settings()
    return get_cached_jwt_verifier(
        cfg.supabase_url,
        cfg.supabase_jwt_secret,
        cfg.supabase_jwt_audience,
        cfg.supabase_jwks_cache_seconds,
    )
