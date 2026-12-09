"""Shared pytest fixtures for BizLedger backend tests."""

from collections.abc import Generator
from datetime import datetime, timedelta, timezone
import uuid

from fastapi.testclient import TestClient
import jwt
import pytest
from sqlalchemy import create_engine, event
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session, sessionmaker

from app.core.config import Settings
from app.database.base import Base
from app.database.seed import seed_roles_and_permissions
from app.database.session import get_db
from app.main import create_app
import app.models  # noqa: F401

TEST_JWT_SECRET = "test-only-super-secret-hs256-key-at-least-32-bytes"
TEST_SUPABASE_URL = "https://testproject.supabase.co"


@pytest.fixture()
def db_engine(tmp_path) -> Generator[Engine, None, None]:
    """Create a fresh SQLite database with foreign keys enabled per test."""
    db_file = tmp_path / "test_bizledger.db"
    engine = create_engine(
        f"sqlite:///{db_file}",
        connect_args={"check_same_thread": False},
    )

    @event.listens_for(engine, "connect")
    def _set_sqlite_pragma(dbapi_connection, _connection_record) -> None:
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()

    Base.metadata.create_all(bind=engine)
    yield engine
    engine.dispose()


@pytest.fixture()
def db_session(db_engine: Engine) -> Generator[Session, None, None]:
    """Provide a seeded SQLAlchemy session per test."""
    factory = sessionmaker(
        bind=db_engine,
        autocommit=False,
        autoflush=False,
        expire_on_commit=False,
    )
    session = factory()
    seed_roles_and_permissions(session)
    session.commit()
    try:
        yield session
    finally:
        session.close()


@pytest.fixture()
def test_settings() -> Settings:
    return Settings(
        app_env="test",
        log_format="plain",
        supabase_url=TEST_SUPABASE_URL,
        supabase_jwt_secret=TEST_JWT_SECRET,
        supabase_jwt_audience="authenticated",
    )


@pytest.fixture()
def client(db_engine: Engine, db_session: Session, test_settings: Settings) -> Generator[TestClient, None, None]:
    """FastAPI TestClient wired to the isolated test database."""
    factory = sessionmaker(
        bind=db_engine,
        autocommit=False,
        autoflush=False,
        expire_on_commit=False,
    )
    app = create_app(test_settings)

    def _override_get_db() -> Generator[Session, None, None]:
        session = factory()
        try:
            yield session
        finally:
            session.close()

    app.dependency_overrides[get_db] = _override_get_db
    with TestClient(app) as test_client:
        yield test_client


def build_supabase_jwt(
    *,
    auth_user_id: uuid.UUID | None = None,
    email: str = "owner@bizledger.et",
    full_name: str = "Dawit Mekonnen",
    phone: str | None = "+251911000001",
    expires_delta: timedelta = timedelta(hours=1),
    audience: str = "authenticated",
    issuer: str = f"{TEST_SUPABASE_URL}/auth/v1",
    secret: str = TEST_JWT_SECRET,
) -> str:
    """Create a signed Supabase-style HS256 JWT for automated tests."""
    uid = auth_user_id or uuid.uuid4()
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(uid),
        "aud": audience,
        "iss": issuer,
        "email": email,
        "iat": int(now.timestamp()),
        "exp": int((now + expires_delta).timestamp()),
        "user_metadata": {
            "full_name": full_name,
            "phone": phone,
        },
    }
    return jwt.encode(payload, secret, algorithm="HS256")


def auth_headers(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def make_uuid() -> uuid.UUID:
    return uuid.uuid4()
