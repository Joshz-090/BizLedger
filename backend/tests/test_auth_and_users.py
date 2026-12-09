"""Stage 3 tests: Supabase JWT verification, user provisioning, and profile endpoints."""

from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
import uuid

from cryptography.hazmat.primitives.asymmetric import ec
from fastapi.testclient import TestClient
import jwt
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.core.exceptions import AuthenticationError
from app.core.security import SupabaseJWTVerifier
from app.models import User
from tests.conftest import TEST_SUPABASE_URL, auth_headers, build_supabase_jwt


def test_missing_or_malformed_token_rejected(client: TestClient) -> None:
    resp_missing = client.get("/api/v1/auth/me")
    assert resp_missing.status_code == 401
    assert resp_missing.json()["error"]["code"] == "AUTHENTICATION_ERROR"

    resp_bad = client.get("/api/v1/auth/me", headers={"Authorization": "Bearer not-a-jwt"})
    assert resp_bad.status_code == 401


def test_expired_and_wrong_issuer_tokens_rejected(client: TestClient) -> None:
    expired = build_supabase_jwt(expires_delta=timedelta(minutes=-5))
    assert client.get("/api/v1/auth/me", headers=auth_headers(expired)).status_code == 401

    wrong_issuer = build_supabase_jwt(issuer="https://evil.supabase.co/auth/v1")
    assert client.get("/api/v1/auth/me", headers=auth_headers(wrong_issuer)).status_code == 401


def test_first_authenticated_call_syncs_user_and_updates_profile(
    client: TestClient, db_session: Session
) -> None:
    auth_uid = uuid.uuid4()
    token = build_supabase_jwt(
        auth_user_id=auth_uid,
        email="selam@bizledger.et",
        full_name="Selamawit Bekele",
        phone="+251911223344",
    )

    resp = client.get("/api/v1/auth/me", headers=auth_headers(token))
    assert resp.status_code == 200
    body = resp.json()
    assert body["success"] is True
    assert body["data"]["auth_user_id"] == str(auth_uid)
    assert body["data"]["email"] == "selam@bizledger.et"
    assert body["data"]["full_name"] == "Selamawit Bekele"

    # Update profile
    patch_resp = client.patch(
        "/api/v1/auth/me",
        headers=auth_headers(token),
        json={"full_name": "Selamawit B. Kebede", "phone": "+251922000111"},
    )
    assert patch_resp.status_code == 200
    updated = patch_resp.json()["data"]
    assert updated["full_name"] == "Selamawit B. Kebede"
    assert updated["phone"] == "+251922000111"

    # Deactivated user is denied (403)
    user_row = db_session.get(User, uuid.UUID(updated["id"]))
    assert user_row is not None
    user_row.is_active = False
    db_session.commit()

    denied = client.get("/api/v1/auth/me", headers=auth_headers(token))
    assert denied.status_code == 403


def test_asymmetric_es256_jwks_verification() -> None:
    private_key = ec.generate_private_key(ec.SECP256R1())
    public_key = private_key.public_key()

    class _FakeJWKClient:
        def get_signing_key_from_jwt(self, _token: str):
            return SimpleNamespace(key=public_key)

    uid = uuid.uuid4()
    now = datetime.now(timezone.utc)
    token = jwt.encode(
        {
            "sub": str(uid),
            "aud": "authenticated",
            "iss": f"{TEST_SUPABASE_URL}/auth/v1",
            "email": "es256@bizledger.et",
            "iat": int(now.timestamp()),
            "exp": int((now + timedelta(minutes=15)).timestamp()),
            "user_metadata": {"full_name": "ES256 User"},
        },
        private_key,
        algorithm="ES256",
        headers={"kid": "test-kid"},
    )

    verifier = SupabaseJWTVerifier(
        Settings(supabase_url=TEST_SUPABASE_URL, supabase_jwt_audience="authenticated"),
        jwk_client=_FakeJWKClient(),  # type: ignore[arg-type]
    )
    principal = verifier.verify_token(token)
    assert principal.auth_user_id == uid
    assert principal.email == "es256@bizledger.et"
    assert principal.full_name == "ES256 User"

    # Tampered token fails
    try:
        verifier.verify_token(token + "tamper")
        raise AssertionError("Expected AuthenticationError")
    except AuthenticationError:
        pass
