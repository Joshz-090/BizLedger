"""Phase 2 Stage 1 tests: Customers & Suppliers CRUD, RBAC, and tenant isolation."""

import uuid

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import BusinessMembership, Role, User
from tests.conftest import auth_headers, build_supabase_jwt


def _create_user_and_biz(
    client: TestClient,
    email: str,
    biz_name: str,
) -> tuple[dict[str, str], str]:
    headers = auth_headers(
        build_supabase_jwt(
            auth_user_id=uuid.uuid4(),
            email=email,
            full_name=email.split("@")[0],
        )
    )
    resp = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={"name": biz_name, "business_type": "Retail"},
    )
    assert resp.status_code == 201
    return headers, resp.json()["data"]["id"]


def test_customer_crud_duplicate_phone_and_tenant_isolation(client: TestClient) -> None:
    headers_a, biz_a = _create_user_and_biz(
        client, "ca@bizledger.et", "Abyssinia Market"
    )
    headers_b, biz_b = _create_user_and_biz(
        client, "cb@bizledger.et", "Blue Nile Shop"
    )

    # Create organization customer
    create_resp = client.post(
        f"/api/v1/businesses/{biz_a}/customers",
        headers=headers_a,
        json={
            "name": "Selam Cafe PLC",
            "phone": "+251911223344",
            "email": "orders@selamcafe.et",
            "address": "Bole, Addis Ababa",
            "customer_type": "organization",
            "notes": "Weekly coffee deliveries",
        },
    )
    assert create_resp.status_code == 201
    cust_a = create_resp.json()["data"]
    assert cust_a["customer_type"] == "organization"
    assert cust_a["outstanding_balance"] == "0.00"

    # Duplicate active phone in same business blocked
    dup_resp = client.post(
        f"/api/v1/businesses/{biz_a}/customers",
        headers=headers_a,
        json={"name": "Other Name", "phone": "+251911223344"},
    )
    assert dup_resp.status_code == 409

    # Same phone allowed in Business B
    b_resp = client.post(
        f"/api/v1/businesses/{biz_b}/customers",
        headers=headers_b,
        json={"name": "Selam Cafe (B)", "phone": "+251911223344"},
    )
    assert b_resp.status_code == 201

    # Search, filter & update in Business A
    list_resp = client.get(
        f"/api/v1/businesses/{biz_a}/customers?search=selam&customer_type=organization",
        headers=headers_a,
    )
    assert list_resp.status_code == 200
    assert list_resp.json()["meta"]["total"] == 1

    patch_resp = client.patch(
        f"/api/v1/businesses/{biz_a}/customers/{cust_a['id']}",
        headers=headers_a,
        json={"name": "Selam Coffee PLC", "is_active": False},
    )
    assert patch_resp.status_code == 200
    assert patch_resp.json()["data"]["is_active"] is False

    # Cross-tenant isolation: User B cannot read or update Business A customer
    forbidden_list = client.get(
        f"/api/v1/businesses/{biz_a}/customers",
        headers=headers_b,
    )
    assert forbidden_list.status_code == 403
    forbidden_get = client.get(
        f"/api/v1/businesses/{biz_a}/customers/{cust_a['id']}",
        headers=headers_b,
    )
    assert forbidden_get.status_code == 403


def test_supplier_crud_and_role_permissions(
    client: TestClient, db_session: Session
) -> None:
    headers_owner, biz_id = _create_user_and_biz(
        client, "owner@bizledger.et", "Merkato Depot"
    )
    headers_cashier = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="cashier@bizledger.et")
    )
    headers_inv = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="inv@bizledger.et")
    )
    assert client.get("/api/v1/auth/me", headers=headers_cashier).status_code == 200
    assert client.get("/api/v1/auth/me", headers=headers_inv).status_code == 200

    cashier_user = db_session.scalar(
        select(User).where(User.email == "cashier@bizledger.et")
    )
    inv_user = db_session.scalar(
        select(User).where(User.email == "inv@bizledger.et")
    )
    cashier_role = db_session.scalar(select(Role).where(Role.code == "cashier"))
    inv_role = db_session.scalar(select(Role).where(Role.code == "inventory_manager"))
    assert cashier_user and inv_user and cashier_role and inv_role

    db_session.add_all(
        [
            BusinessMembership(
                business_id=uuid.UUID(biz_id),
                user_id=cashier_user.id,
                role_id=cashier_role.id,
                status="active",
            ),
            BusinessMembership(
                business_id=uuid.UUID(biz_id),
                user_id=inv_user.id,
                role_id=inv_role.id,
                status="active",
            ),
        ]
    )
    db_session.commit()

    # Owner creates supplier
    sup_resp = client.post(
        f"/api/v1/businesses/{biz_id}/suppliers",
        headers=headers_owner,
        json={
            "name": "Yirgacheffe Growers Coop",
            "contact_person": "Dawit Bekele",
            "phone": "+251922000111",
            "tax_id": "TIN-0098123",
        },
    )
    assert sup_resp.status_code == 201
    supplier_id = sup_resp.json()["data"]["id"]

    # Cashier can read/write customers, but cannot access suppliers
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/suppliers", headers=headers_cashier
        ).status_code
        == 403
    )
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/customers",
            headers=headers_cashier,
            json={"name": "Walk-in Regular"},
        ).status_code
        == 201
    )

    # Inventory manager can read suppliers, but cannot write suppliers
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/suppliers/{supplier_id}", headers=headers_inv
        ).status_code
        == 200
    )
    assert (
        client.patch(
            f"/api/v1/businesses/{biz_id}/suppliers/{supplier_id}",
            headers=headers_inv,
            json={"name": "Blocked Edit"},
        ).status_code
        == 403
    )
