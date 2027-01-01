"""Stage 4 tests: business management, multi-business ownership, RBAC, and cross-tenant isolation."""

import uuid

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import BusinessMembership, Role, User
from tests.conftest import auth_headers, build_supabase_jwt


def test_user_can_create_multiple_businesses_with_default_etb(client: TestClient) -> None:
    token = build_supabase_jwt(email="abebe@bizledger.et", full_name="Abebe Tesfaye")

    resp1 = client.post(
        "/api/v1/businesses",
        headers=auth_headers(token),
        json={
            "name": "Bole Mini Market",
            "business_type": "Retail",
            "city": "Addis Ababa",
            "phone": "+251911111111",
        },
    )
    assert resp1.status_code == 201
    b1 = resp1.json()["data"]
    assert b1["default_currency"] == "ETB"
    assert b1["role_code"] == "owner"
    assert "product:write" in b1["permissions"]

    resp2 = client.post(
        "/api/v1/businesses",
        headers=auth_headers(token),
        json={
            "name": "Piassa Electronics",
            "business_type": "Electronics",
            "city": "Addis Ababa",
        },
    )
    assert resp2.status_code == 201

    list_resp = client.get("/api/v1/businesses", headers=auth_headers(token))
    assert list_resp.status_code == 200
    items = list_resp.json()["data"]
    assert len(items) == 2
    assert {item["name"] for item in items} == {"Bole Mini Market", "Piassa Electronics"}


def test_cross_tenant_isolation_and_rbac_enforcement(
    client: TestClient, db_session: Session
) -> None:
    owner_token = build_supabase_jwt(email="owner_a@bizledger.et", full_name="Owner A")
    outsider_token = build_supabase_jwt(email="outsider_b@bizledger.et", full_name="Outsider B")
    cashier_auth_id = uuid.uuid4()
    cashier_token = build_supabase_jwt(
        auth_user_id=cashier_auth_id,
        email="cashier@bizledger.et",
        full_name="Cashier User",
    )

    # Create business as Owner A
    create_resp = client.post(
        "/api/v1/businesses",
        headers=auth_headers(owner_token),
        json={"name": "Addis Pharmacy", "business_type": "Pharmacy"},
    )
    assert create_resp.status_code == 201
    business_id = create_resp.json()["data"]["id"]

    # Outsider B cannot list, view, update, or view memberships of Owner A's business
    outsider_list = client.get("/api/v1/businesses", headers=auth_headers(outsider_token))
    assert outsider_list.status_code == 200
    assert outsider_list.json()["data"] == []

    assert (
        client.get(f"/api/v1/businesses/{business_id}", headers=auth_headers(outsider_token)).status_code
        == 403
    )
    assert (
        client.patch(
            f"/api/v1/businesses/{business_id}",
            headers=auth_headers(outsider_token),
            json={"name": "Hijacked Name"},
        ).status_code
        == 403
    )
    assert (
        client.get(
            f"/api/v1/businesses/{business_id}/memberships",
            headers=auth_headers(outsider_token),
        ).status_code
        == 403
    )

    # Provision Cashier user via /auth/me and attach cashier membership
    assert client.get("/api/v1/auth/me", headers=auth_headers(cashier_token)).status_code == 200
    cashier_user = db_session.scalar(select(User).where(User.auth_user_id == cashier_auth_id))
    cashier_role = db_session.scalar(select(Role).where(Role.code == "cashier"))
    assert cashier_user is not None and cashier_role is not None

    cashier_membership = BusinessMembership(
        business_id=uuid.UUID(business_id),
        user_id=cashier_user.id,
        role_id=cashier_role.id,
        status="active",
    )
    db_session.add(cashier_membership)
    db_session.commit()

    # Cashier can read business, but cannot update business or view/manage memberships
    assert (
        client.get(f"/api/v1/businesses/{business_id}", headers=auth_headers(cashier_token)).status_code
        == 200
    )
    assert (
        client.patch(
            f"/api/v1/businesses/{business_id}",
            headers=auth_headers(cashier_token),
            json={"name": "Unauthorized Change"},
        ).status_code
        == 403
    )
    assert (
        client.get(
            f"/api/v1/businesses/{business_id}/memberships",
            headers=auth_headers(cashier_token),
        ).status_code
        == 403
    )

    # Owner can view memberships and update cashier -> inventory_manager, but cannot demote owner
    members_resp = client.get(
        f"/api/v1/businesses/{business_id}/memberships",
        headers=auth_headers(owner_token),
    )
    assert members_resp.status_code == 200
    members = members_resp.json()["data"]
    assert len(members) == 2

    owner_membership = next(m for m in members if m["role_code"] == "owner")
    non_owner_membership = next(m for m in members if m["role_code"] == "cashier")

    # Promoting cashier to inventory_manager succeeds
    update_member = client.patch(
        f"/api/v1/businesses/{business_id}/memberships/{non_owner_membership['id']}",
        headers=auth_headers(owner_token),
        json={"role_code": "inventory_manager"},
    )
    assert update_member.status_code == 200
    assert update_member.json()["data"]["role_code"] == "inventory_manager"

    # Attempting to modify owner's membership is blocked
    demote_owner = client.patch(
        f"/api/v1/businesses/{business_id}/memberships/{owner_membership['id']}",
        headers=auth_headers(owner_token),
        json={"role_code": "cashier", "status": "suspended"},
    )
    assert demote_owner.status_code == 403


def test_invitation_lifecycle_ownership_transfer_archive_and_audit_logs(
    client: TestClient,
) -> None:
    owner_token = build_supabase_jwt(email="owner_inv@bizledger.et", full_name="Owner One")
    employee_token = build_supabase_jwt(email="staff@bizledger.et", full_name="Staff Member")
    wrong_user_token = build_supabase_jwt(email="wrong@bizledger.et", full_name="Wrong Person")

    # Ensure staff & wrong user exist in users table
    assert client.get("/api/v1/auth/me", headers=auth_headers(employee_token)).status_code == 200
    assert client.get("/api/v1/auth/me", headers=auth_headers(wrong_user_token)).status_code == 200

    biz_resp = client.post(
        "/api/v1/businesses",
        headers=auth_headers(owner_token),
        json={"name": "Ethio Hardware", "business_type": "Hardware", "timezone": "Africa/Addis_Ababa"},
    )
    assert biz_resp.status_code == 201
    biz_id = biz_resp.json()["data"]["id"]

    # Invite staff member as manager
    inv_resp = client.post(
        f"/api/v1/businesses/{biz_id}/invitations",
        headers=auth_headers(owner_token),
        json={"email": "staff@bizledger.et", "role_code": "manager", "expires_in_days": 3},
    )
    assert inv_resp.status_code == 201
    inv_id = inv_resp.json()["data"]["invitation"]["id"]
    invite_token = inv_resp.json()["data"]["invite_token"]

    # Duplicate pending invite rejected
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/invitations",
            headers=auth_headers(owner_token),
            json={"email": "staff@bizledger.et", "role_code": "cashier"},
        ).status_code
        == 409
    )

    # Wrong user cannot accept staff's invitation
    assert (
        client.post(
            f"/api/v1/invitations/{inv_id}/accept",
            headers=auth_headers(wrong_user_token),
        ).status_code
        == 403
    )

    # Invited second user can accept directly by invitation ID
    by_id_email = "cashier_by_id@bizledger.et"
    cashier_token = build_supabase_jwt(email=by_id_email, full_name="Cashier Two")
    assert client.get("/api/v1/auth/me", headers=auth_headers(cashier_token)).status_code == 200
    inv2_resp = client.post(
        f"/api/v1/businesses/{biz_id}/invitations",
        headers=auth_headers(owner_token),
        json={"email": by_id_email, "role_code": "cashier", "expires_in_days": 3},
    )
    assert inv2_resp.status_code == 201
    inv2_id = inv2_resp.json()["data"]["invitation"]["id"]
    accept_by_id_resp = client.post(
        f"/api/v1/invitations/{inv2_id}/accept",
        headers=auth_headers(cashier_token),
    )
    assert accept_by_id_resp.status_code == 200
    assert accept_by_id_resp.json()["data"]["role_code"] == "cashier"
    assert (
        client.post(
            f"/api/v1/invitations/{inv2_id}/accept",
            headers=auth_headers(cashier_token),
        ).status_code
        == 422
    )

    # Staff sees pending invitation and accepts via token
    pending_list = client.get("/api/v1/invitations/pending", headers=auth_headers(employee_token))
    assert pending_list.status_code == 200
    assert len(pending_list.json()["data"]) == 1

    accept_resp = client.post(
        "/api/v1/invitations/accept-by-token",
        headers=auth_headers(employee_token),
        json={"invite_token": invite_token},
    )
    assert accept_resp.status_code == 200
    staff_membership_id = accept_resp.json()["data"]["id"]
    assert accept_resp.json()["data"]["role_code"] == "manager"

    # Staff can suspend/reactivate? No, manager lacks membership:manage (403)
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/invitations",
            headers=auth_headers(employee_token),
            json={"email": "other@bizledger.et", "role_code": "cashier"},
        ).status_code
        == 403
    )

    # Owner suspends staff -> staff immediately loses business access (403)
    suspend_resp = client.patch(
        f"/api/v1/businesses/{biz_id}/memberships/{staff_membership_id}",
        headers=auth_headers(owner_token),
        json={"status": "suspended"},
    )
    assert suspend_resp.status_code == 200
    assert (
        client.get(f"/api/v1/businesses/{biz_id}", headers=auth_headers(employee_token)).status_code
        == 403
    )

    # Owner reactivates staff, then transfers ownership
    assert (
        client.patch(
            f"/api/v1/businesses/{biz_id}/memberships/{staff_membership_id}",
            headers=auth_headers(owner_token),
            json={"status": "active"},
        ).status_code
        == 200
    )
    transfer_resp = client.post(
        f"/api/v1/businesses/{biz_id}/transfer-ownership",
        headers=auth_headers(owner_token),
        json={"target_membership_id": staff_membership_id},
    )
    assert transfer_resp.status_code == 200
    assert transfer_resp.json()["data"]["role_code"] == "manager"

    # New owner checks audit logs and archives business
    audit_resp = client.get(
        f"/api/v1/businesses/{biz_id}/audit-logs",
        headers=auth_headers(employee_token),
    )
    assert audit_resp.status_code == 200
    actions = {entry["action"] for entry in audit_resp.json()["data"]}
    assert {
        "membership.invited",
        "membership.invitation_accepted",
        "membership.updated",
        "business.ownership_transferred",
    }.issubset(actions)

    # Previous owner (now manager) cannot archive business
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/archive",
            headers=auth_headers(owner_token),
        ).status_code
        == 403
    )

    # New owner archives business -> excluded from active list
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/archive",
            headers=auth_headers(employee_token),
        ).status_code
        == 200
    )
    assert client.get("/api/v1/businesses", headers=auth_headers(employee_token)).json()["data"] == []
