"""Phase 6 Agentic AI Action Proposals & Execution History tests."""

from collections.abc import Generator
from decimal import Decimal
import uuid

from fastapi.testclient import TestClient
import pytest
from sqlalchemy import create_engine, event, select
from sqlalchemy.orm import Session, sessionmaker

from app.ai.usage_service import reset_ai_runtime_state
from app.core.config import Settings
from app.database.base import Base
from app.database.seed import seed_roles_and_permissions
from app.database.session import get_db
from app.main import create_app
from app.models import BusinessMembership, Role, User
from tests.conftest import (
    TEST_JWT_SECRET,
    TEST_SUPABASE_URL,
    auth_headers,
    build_supabase_jwt,
)


@pytest.fixture()
def p6_client(tmp_path) -> Generator[tuple[TestClient, Session], None, None]:
    reset_ai_runtime_state()
    db_file = tmp_path / "p6_test.db"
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
    seed_session = factory()
    seed_roles_and_permissions(seed_session)
    seed_session.commit()

    settings = Settings(
        app_env="test",
        log_format="plain",
        supabase_url=TEST_SUPABASE_URL,
        supabase_jwt_secret=TEST_JWT_SECRET,
        supabase_jwt_audience="authenticated",
        ai_provider="mock",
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
        yield tc, seed_session
    seed_session.close()
    engine.dispose()
    reset_ai_runtime_state()


def test_ai_proposal_chat_and_approval_execution_lifecycle(
    p6_client: tuple[TestClient, Session],
) -> None:
    client, _db_session = p6_client
    owner_h = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="p6_owner@bizledger.et")
    )
    other_h = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="p6_other@bizledger.et")
    )

    biz_id = client.post(
        "/api/v1/businesses",
        headers=owner_h,
        json={"name": "Zema Trading", "business_type": "Wholesale"},
    ).json()["data"]["id"]

    # Create a low-stock product (opening 3 <= min 10) and supplier
    prod_id = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=owner_h,
        json={
            "name": "Buna Beans",
            "sku": "BUNA-10",
            "unit": "kg",
            "purchase_cost": "200.00",
            "selling_price": "320.00",
            "min_stock_threshold": "10.000",
            "opening_stock": "3.000",
        },
    ).json()["data"]["id"]

    sup_id = client.post(
        f"/api/v1/businesses/{biz_id}/suppliers",
        headers=owner_h,
        json={"name": "Kaffa Growers", "phone": "+251911445566"},
    ).json()["data"]["id"]

    # 1. Start AI conversation and ask AI to propose restock
    conv_id = client.post(
        f"/api/v1/businesses/{biz_id}/ai/conversations",
        headers=owner_h,
        json={"title": "Restock Proposal Chat"},
    ).json()["data"]["id"]

    turn = client.post(
        f"/api/v1/businesses/{biz_id}/ai/conversations/{conv_id}/messages",
        headers=owner_h,
        json={"content": "Please propose stock restock for low stock items"},
    )
    assert turn.status_code == 201
    assistant_msg = turn.json()["data"]["assistant_message"]
    assert "propose_business_action" in assistant_msg["referenced_tools"]
    proposals = assistant_msg["structured_data"]["proposals"]
    assert len(proposals) == 1
    prop_id = proposals[0]["id"]
    assert proposals[0]["status"] == "pending"

    # Stock must NOT change before explicit human approval
    prod_before = client.get(
        f"/api/v1/businesses/{biz_id}/products/{prod_id}", headers=owner_h
    ).json()["data"]
    assert Decimal(prod_before["current_stock"]) == Decimal("3.000")

    # Approval notification was created automatically
    notifs = client.get(
        f"/api/v1/businesses/{biz_id}/notifications", headers=owner_h
    ).json()["data"]
    assert any(n["category"] == "approval_request" for n in notifs)

    # 2. Unauthorized user from another business cannot view or approve
    other_biz = client.post(
        "/api/v1/businesses",
        headers=other_h,
        json={"name": "Rival Shop", "business_type": "Retail"},
    ).json()["data"]["id"]
    assert other_biz != biz_id
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/ai/proposals/{prop_id}", headers=other_h
        ).status_code
        == 403
    )
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/ai/proposals/{prop_id}/approve",
            headers=other_h,
        ).status_code
        == 403
    )

    # 3. Approve & execute stock adjustment proposal cleanly + verify idempotency
    exec_res = client.post(
        f"/api/v1/businesses/{biz_id}/ai/proposals/{prop_id}/approve",
        headers=owner_h,
    )
    assert exec_res.status_code == 200
    exec_data = exec_res.json()["data"]
    assert exec_data["status"] == "executed"
    assert exec_data["result_reference_type"] == "inventory_movement"
    assert len(exec_data["executions"]) == 1
    assert exec_data["executions"][0]["status"] == "succeeded"

    # Calling approve again is idempotent (stock does NOT double-increment)
    exec_again = client.post(
        f"/api/v1/businesses/{biz_id}/ai/proposals/{prop_id}/approve",
        headers=owner_h,
    )
    assert exec_again.status_code == 200
    prod_after = client.get(
        f"/api/v1/businesses/{biz_id}/products/{prod_id}", headers=owner_h
    ).json()["data"]
    assert Decimal(prod_after["current_stock"]) == Decimal("13.000")

    # 4. Propose & approve purchase_draft and expense_draft, plus rejection path
    pur_prop = client.post(
        f"/api/v1/businesses/{biz_id}/ai/proposals",
        headers=owner_h,
        json={
            "action_type": "purchase_draft",
            "rationale": "Draft replenishment PO for Buna Beans",
            "risk_level": "medium",
            "idempotency_key": "p6-pur-1",
            "payload": {
                "supplier_id": sup_id,
                "notes": "Proposed by AI",
                "items": [{"product_id": prod_id, "quantity": "5.000"}],
            },
        },
    )
    assert pur_prop.status_code == 201
    pur_prop_id = pur_prop.json()["data"]["id"]
    pur_exec = client.post(
        f"/api/v1/businesses/{biz_id}/ai/proposals/{pur_prop_id}/approve",
        headers=owner_h,
    ).json()["data"]
    assert pur_exec["status"] == "executed"
    assert pur_exec["result_reference_type"] == "purchase"

    # Reject expense proposal
    exp_prop_id = client.post(
        f"/api/v1/businesses/{biz_id}/ai/proposals",
        headers=owner_h,
        json={
            "action_type": "expense_draft",
            "rationale": "Suggested transport fee",
            "payload": {"description": "Taxi delivery", "amount": "250.00"},
        },
    ).json()["data"]["id"]
    rej = client.post(
        f"/api/v1/businesses/{biz_id}/ai/proposals/{exp_prop_id}/reject",
        headers=owner_h,
        json={"reason": "Already paid in cash"},
    )
    assert rej.status_code == 200
    assert rej.json()["data"]["status"] == "rejected"


def test_ai_proposal_rbac_and_failure_audit(
    p6_client: tuple[TestClient, Session],
) -> None:
    client, db_session = p6_client
    owner_h = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="p6_admin@bizledger.et")
    )
    inv_uid = uuid.uuid4()
    inv_h = auth_headers(build_supabase_jwt(auth_user_id=inv_uid, email="p6_inv@bizledger.et"))

    biz_id = client.post(
        "/api/v1/businesses",
        headers=owner_h,
        json={"name": "RBAC Depot", "business_type": "Retail"},
    ).json()["data"]["id"]

    # Sync inv user and grant inventory_manager role
    client.get("/api/v1/auth/me", headers=inv_h)
    inv_user = db_session.scalar(select(User).where(User.auth_user_id == inv_uid))
    inv_role = db_session.scalar(select(Role).where(Role.code == "inventory_manager"))
    assert inv_user is not None and inv_role is not None
    db_session.add(
        BusinessMembership(
            business_id=uuid.UUID(biz_id),
            user_id=inv_user.id,
            role_id=inv_role.id,
            status="active",
        )
    )
    db_session.commit()

    prod_id = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=owner_h,
        json={
            "name": "Oil 5L",
            "sku": "OIL-5L",
            "unit": "piece",
            "purchase_cost": "800.00",
            "selling_price": "950.00",
            "min_stock_threshold": "2.000",
            "opening_stock": "4.000",
        },
    ).json()["data"]["id"]

    # Inventory manager CAN propose, CANNOT approve (403)
    prop = client.post(
        f"/api/v1/businesses/{biz_id}/ai/proposals",
        headers=inv_h,
        json={
            "action_type": "stock_adjustment",
            "rationale": "Damaged 2 tins write-off",
            "payload": {
                "product_id": prod_id,
                "direction": "out",
                "movement_type": "adjustment_out",
                "quantity": "2.000",
                "reason": "Damaged packaging",
            },
        },
    )
    assert prop.status_code == 201
    prop_id = prop.json()["data"]["id"]
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/ai/proposals/{prop_id}/approve",
            headers=inv_h,
        ).status_code
        == 403
    )

    # Deplete stock directly before owner approves -> approval fails cleanly & logs failure
    client.post(
        f"/api/v1/businesses/{biz_id}/inventory/adjustments",
        headers=owner_h,
        json={
            "product_id": prod_id,
            "direction": "out",
            "quantity": "3.000",
            "reason": "Manual sale deduction",
        },
    )
    fail_exec = client.post(
        f"/api/v1/businesses/{biz_id}/ai/proposals/{prop_id}/approve",
        headers=owner_h,
    )
    assert fail_exec.status_code == 200
    fail_data = fail_exec.json()["data"]
    assert fail_data["status"] == "failed"
    assert len(fail_data["executions"]) == 1
    assert fail_data["executions"][0]["status"] == "failed"
