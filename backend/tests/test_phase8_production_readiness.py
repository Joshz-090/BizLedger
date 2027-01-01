"""Phase 8 Production Readiness tests: security headers, rate limits, notifications, worker, backup & E2E."""

from collections.abc import Generator
import json
from pathlib import Path
import uuid

from fastapi.testclient import TestClient
import pytest
from sqlalchemy import create_engine, event, select
from sqlalchemy.orm import Session, sessionmaker

from app.core.config import Settings
from app.core.monitoring import reset_runtime_metrics
from app.core.security_middleware import reset_api_rate_limits
from app.database.base import Base
from app.database.seed import seed_roles_and_permissions
from app.database.session import get_db
from app.main import create_app
from app.models import Business, Notification
from app.services.backup_service import BackupService
from app.services.notification_service import NotificationService
from tests.conftest import (
    TEST_JWT_SECRET,
    TEST_SUPABASE_URL,
    auth_headers,
    build_supabase_jwt,
)


@pytest.fixture()
def prod_client(tmp_path) -> Generator[tuple[TestClient, sessionmaker, Path], None, None]:
    reset_api_rate_limits()
    reset_runtime_metrics()
    db_file = tmp_path / "p8_test.db"
    engine = create_engine(
        f"sqlite:///{db_file}", connect_args={"check_same_thread": False}
    )

    @event.listens_for(engine, "connect")
    def _fk(conn, _rec) -> None:
        cur = conn.cursor()
        cur.execute("PRAGMA foreign_keys=ON")
        cur.close()

    Base.metadata.create_all(bind=engine)
    factory = sessionmaker(
        bind=engine, autocommit=False, autoflush=False, expire_on_commit=False
    )
    with factory() as s:
        seed_roles_and_permissions(s)
        s.commit()

    settings = Settings(
        app_env="production",
        log_format="json",
        supabase_url=TEST_SUPABASE_URL,
        supabase_jwt_secret=TEST_JWT_SECRET,
        supabase_jwt_audience="authenticated",
        ai_provider="mock",
        enable_security_headers=True,
        api_rate_limit_per_minute=80,
        backup_dir=str(tmp_path / "backups"),
    )
    app = create_app(settings)

    def _override_db() -> Generator[Session, None, None]:
        s = factory()
        try:
            yield s
        finally:
            s.close()

    app.dependency_overrides[get_db] = _override_db
    with TestClient(app) as tc:
        yield tc, factory, tmp_path
    engine.dispose()
    reset_api_rate_limits()
    reset_runtime_metrics()


def test_security_headers_rate_limiting_and_metrics(
    prod_client: tuple[TestClient, sessionmaker, Path],
) -> None:
    client, _factory, _tmp = prod_client
    headers = auth_headers(build_supabase_jwt(auth_user_id=uuid.uuid4(), email="sec@bizledger.et"))

    # Security headers attached on API responses
    r = client.get("/api/v1/auth/me", headers=headers)
    assert r.status_code == 200
    assert r.headers.get("X-Content-Type-Options") == "nosniff"
    assert r.headers.get("X-Frame-Options") == "DENY"
    assert r.headers.get("Cache-Control") == "no-store"

    # Interactive API docs disabled in production environment
    assert client.get("/docs").status_code == 404
    assert client.get("/redoc").status_code == 404
    assert client.get("/openapi.json").status_code == 404

    # Authenticated operational metrics endpoint reports counters safely without secrets
    metrics = client.get("/api/v1/health/metrics", headers=headers)
    assert metrics.status_code == 200
    assert metrics.json()["data"]["requests_total"] >= 1

    # Global rate limiter enforces limit per forwarded IP (health probe exempted)
    reset_api_rate_limits()
    tight_settings = Settings(
        app_env="test",
        supabase_url=TEST_SUPABASE_URL,
        supabase_jwt_secret=TEST_JWT_SECRET,
        supabase_jwt_audience="authenticated",
        api_rate_limit_per_minute=2,
    )
    tight_app = create_app(tight_settings)
    tight_app.dependency_overrides[get_db] = client.app.dependency_overrides[get_db]
    with TestClient(tight_app) as tc:
        assert tc.get("/health").status_code == 200
        ip_a = {**headers, "X-Forwarded-For": "198.51.100.10"}
        ip_b = {**headers, "X-Forwarded-For": "198.51.100.20"}
        tc.get("/api/v1/auth/me", headers=ip_a)
        tc.get("/api/v1/auth/me", headers=ip_a)
        blocked = tc.get("/api/v1/auth/me", headers=ip_a)
        assert blocked.status_code == 429
        assert blocked.json()["error"]["code"] == "RATE_LIMIT_EXCEEDED"
        assert tc.get("/api/v1/auth/me", headers=ip_b).status_code == 200


def test_notifications_dedup_preferences_backup_restore_and_end_to_end_workflow(
    prod_client: tuple[TestClient, sessionmaker, Path],
) -> None:
    client, factory, tmp_path = prod_client
    headers = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="e2e_owner@bizledger.et")
    )

    # 1. Create business, product (low stock triggered when 10 - 8 = 2 <= min 5), customer & supplier
    biz_id = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={"name": "Ethio End-to-End PLC", "business_type": "Wholesale"},
    ).json()["data"]["id"]

    prod_id = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=headers,
        json={
            "name": "Ethiopian Roasted Coffee 1kg",
            "sku": "COF-1KG",
            "unit": "kg",
            "purchase_cost": "400.00",
            "selling_price": "650.00",
            "min_stock_threshold": "5.000",
            "opening_stock": "10.000",
        },
    ).json()["data"]["id"]

    cust_id = client.post(
        f"/api/v1/businesses/{biz_id}/customers",
        headers=headers,
        json={"name": "Tomoca Partner", "phone": "+251911009988"},
    ).json()["data"]["id"]

    sup_id = client.post(
        f"/api/v1/businesses/{biz_id}/suppliers",
        headers=headers,
        json={"name": "Yirgacheffe Union", "phone": "+251911009977"},
    ).json()["data"]["id"]

    # Purchase 5 kg @ 400 = 2000 (1000 paid cash, 1000 payable) -> stock 15 kg
    pur = client.post(
        f"/api/v1/businesses/{biz_id}/purchases",
        headers=headers,
        json={
            "supplier_id": sup_id,
            "status": "received",
            "items": [{"product_id": prod_id, "quantity": "5.000", "unit_cost": "400.00"}],
            "initial_payment": {"amount": "1000.00", "payment_method": "cash"},
        },
    ).json()["data"]

    # Sale 12 kg @ 650 = 7800 (4000 paid cash, 3800 receivable) -> stock drops to 3 <= min 5 (low stock!)
    sale = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "customer_id": cust_id,
            "status": "completed",
            "items": [{"product_id": prod_id, "quantity": "12.000"}],
            "initial_payment": {"amount": "4000.00", "payment_method": "cash"},
        },
    ).json()["data"]

    # SMS Intelligence: consent -> submit Telebirr payment 1800 -> confirm -> AR drops to 2000
    assert (
        client.patch(
            f"/api/v1/businesses/{biz_id}/sms-intelligence/sources/manual_paste",
            headers=headers,
            json={"consent_granted": True, "is_enabled": True},
        ).status_code
        == 200
    )
    cand = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/messages",
        headers=headers,
        json={
            "message_text": "You received ETB 1,800.00 from Tomoca Partner via Telebirr. Txn ID: TB554433.",
            "input_method": "manual_paste",
        },
    ).json()["data"]
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/sms-intelligence/candidates/{cand['id']}/confirm",
            headers=headers,
            json={"action_type": "sale_payment", "sale_id": sale["id"]},
        ).status_code
        == 200
    )

    # Supplier payment 500 -> AP drops to 500
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/purchases/{pur['id']}/payments",
            headers=headers,
            json={"amount": "500.00", "payment_method": "cash"},
        ).status_code
        == 201
    )

    # Analytics P&L check: Net revenue 7800 - COGS 4800 = Gross Profit 3000
    pnl = client.get(
        f"/api/v1/businesses/{biz_id}/analytics/profit-and-loss", headers=headers
    ).json()["data"]
    assert pnl["net_sales_revenue"] == "7800.00"
    assert pnl["cost_of_goods_sold"] == "4800.00"
    assert pnl["gross_profit"] == "3000.00"

    # AI Assistant Q&A grounded in verified numbers
    conv_id = client.post(
        f"/api/v1/businesses/{biz_id}/ai/conversations",
        headers=headers,
        json={"title": "P&L Check"},
    ).json()["data"]["id"]
    turn = client.post(
        f"/api/v1/businesses/{biz_id}/ai/conversations/{conv_id}/messages",
        headers=headers,
        json={"content": "Explain my profit and loss this month."},
    )
    assert turn.status_code == 201
    assert "7800.00" in turn.json()["data"]["assistant_message"]["content"]

    # 2. Notifications: Scan alerts -> creates low-stock alert; re-scanning creates 0 duplicates!
    scan1 = client.post(
        f"/api/v1/businesses/{biz_id}/notifications/scan", headers=headers
    )
    assert scan1.status_code == 200
    assert scan1.json()["data"]["created_count"] >= 1

    scan2 = client.post(
        f"/api/v1/businesses/{biz_id}/notifications/scan", headers=headers
    )
    assert scan2.json()["data"]["created_count"] == 0

    # Sync failure report & preference toggle
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/notifications/sync-failure",
            headers=headers,
            json={"operation_summary": "Draft Sale #3", "error_reason": "Insufficient stock on server"},
        ).status_code
        == 200
    )
    notifs = client.get(
        f"/api/v1/businesses/{biz_id}/notifications", headers=headers
    ).json()["data"]
    assert any(n["category"] == "low_stock" for n in notifs)
    assert any(n["category"] == "sync_failure" for n in notifs)

    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/notifications/read-all", headers=headers
        ).status_code
        == 200
    )
    assert (
        client.patch(
            f"/api/v1/businesses/{biz_id}/notifications/preferences/low_stock",
            headers=headers,
            json={"email_enabled": True},
        ).json()["data"]["email_enabled"]
        is True
    )

    # 3. Backup creation, SHA-256 verification, tamper detection & dry-run restore test
    with factory() as s:
        snap = BackupService.create_business_snapshot(
            s, business_id=uuid.UUID(biz_id), output_dir=tmp_path / "backups"
        )
        assert snap["products_count"] == 1
        assert snap["sales_count"] == 1

    # Verify clean restore into an independent fresh SQLite DB
    restore_engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=restore_engine)
    with Session(restore_engine) as rs:
        restored = BackupService.verify_restore_into_clean_session(
            rs, file_path=snap["file_path"]
        )
        assert restored["verified"] is True
        assert restored["products_count"] == 1
        assert rs.scalar(select(Business).where(Business.id == uuid.UUID(biz_id))) is not None
    restore_engine.dispose()

    # Tampered backup must be rejected by SHA-256 check
    raw = json.loads(Path(snap["file_path"]).read_text(encoding="utf-8"))
    raw["payload"]["business"]["name"] = "TAMPERED"
    tampered_path = tmp_path / "tampered.json"
    tampered_path.write_text(json.dumps(raw), encoding="utf-8")
    with pytest.raises(ValueError, match="checksum mismatch"):
        BackupService.verify_snapshot_integrity(tampered_path)
