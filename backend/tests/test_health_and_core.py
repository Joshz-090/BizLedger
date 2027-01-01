"""Stage 1 tests: core configuration, logging redaction, exceptions, and health endpoints."""

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.exceptions import NotFoundError
from app.core.logging import sanitize_log_data
from app.main import create_app


def test_settings_parses_csv_and_json_cors_origins() -> None:
    csv_settings = Settings(cors_origins="http://localhost:3000, https://app.bizledger.et")
    assert csv_settings.cors_origins == [
        "http://localhost:3000",
        "https://app.bizledger.et",
    ]

    json_settings = Settings(cors_origins='["http://127.0.0.1:8080"]')
    assert json_settings.cors_origins == ["http://127.0.0.1:8080"]


def test_log_sanitization_redacts_sensitive_fields() -> None:
    payload = {
        "authorization": "Bearer super-secret-jwt",
        "nested": {
            "password": "my-password",
            "token": "abc",
            "safe_field": "ETB",
        },
    }
    sanitized = sanitize_log_data(payload)
    assert sanitized["authorization"] == "[REDACTED]"
    assert sanitized["nested"]["password"] == "[REDACTED]"
    assert sanitized["nested"]["token"] == "[REDACTED]"
    assert sanitized["nested"]["safe_field"] == "ETB"


def test_health_endpoint_returns_standard_envelope(client: TestClient) -> None:
    for path in ("/health", "/api/v1/health"):
        response = client.get(path)
        assert response.status_code == 200
        body = response.json()
        assert body["success"] is True
        assert body["data"]["status"] == "ok"
        assert body["data"]["environment"] == "test"
        assert body["data"]["database"] == "connected"
        assert "X-Request-Id" in response.headers


def test_health_reports_database_unavailable_without_leaking_secrets() -> None:
    from app.database.session import get_db

    def _broken_db():
        class _BrokenSession:
            def execute(self, _stmt):
                raise RuntimeError("postgresql://secret:pw@host/db connection refused")

        yield _BrokenSession()

    app = create_app(Settings(app_env="test", log_format="plain"))
    app.dependency_overrides[get_db] = _broken_db
    client = TestClient(app)

    response = client.get("/api/v1/health")
    assert response.status_code == 200
    body = response.json()
    assert body["data"]["status"] == "ok"
    assert body["data"]["database"] == "unavailable"
    assert "secret" not in response.text


def test_domain_exception_maps_to_consistent_error_envelope() -> None:
    app = create_app(Settings(app_env="test", log_format="plain"))

    @app.get("/_test/not-found")
    def raise_not_found() -> None:
        raise NotFoundError("Product does not exist")

    client = TestClient(app)
    response = client.get("/_test/not-found")
    assert response.status_code == 404
    body = response.json()
    assert body["success"] is False
    assert body["error"]["code"] == "NOT_FOUND"
    assert body["error"]["message"] == "Product does not exist"
    assert body["request_id"]


def test_auth_confirmed_landing_page(client: TestClient) -> None:
    for path in ("/auth/confirmed", "/auth/callback"):
        response = client.get(path)
        assert response.status_code == 200
        assert "text/html" in response.headers["content-type"]
        assert "Email Confirmed!" in response.text
        assert "bizledger://login-callback" in response.text
