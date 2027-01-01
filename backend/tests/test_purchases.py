"""Phase 2 Stage 4 & 6 tests: Purchases lifecycle, supplier payables, stock-in, reversals, and RBAC."""

from decimal import Decimal
import uuid

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import BusinessMembership, Role, User
from tests.conftest import auth_headers, build_supabase_jwt


def _setup_owner_product_supplier(
    client: TestClient,
) -> tuple[dict[str, str], str, str, str]:
    headers = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="pur_owner@bizledger.et")
    )
    biz_id = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={"name": "Merkato Wholesale", "business_type": "Wholesale"},
    ).json()["data"]["id"]

    product_id = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=headers,
        json={
            "name": "Teff Flour 50kg",
            "sku": "TEFF-50KG",
            "unit": "piece",
            "purchase_cost": "3800.00",
            "selling_price": "4300.00",
            "opening_stock": "5.000",
        },
    ).json()["data"]["id"]

    supplier_id = client.post(
        f"/api/v1/businesses/{biz_id}/suppliers",
        headers=headers,
        json={
            "name": "Adaa Agro Union",
            "contact_person": "Girma",
            "phone": "+251933445566",
        },
    ).json()["data"]["id"]

    return headers, biz_id, product_id, supplier_id


def test_purchase_ordered_to_received_payments_and_supplier_balance(
    client: TestClient,
) -> None:
    headers, biz_id, product_id, supplier_id = _setup_owner_product_supplier(client)

    # Create ORDERED purchase (10 sacks @ 3800 = 38000, no stock increase yet)
    order_resp = client.post(
        f"/api/v1/businesses/{biz_id}/purchases",
        headers=headers,
        json={
            "supplier_id": supplier_id,
            "status": "ordered",
            "discount_amount": "500.00",
            "tax_rate": "0",
            "idempotency_key": "pur-req-1",
            "items": [{"product_id": product_id, "quantity": "10.000"}],
            "initial_payment": {
                "amount": "10000.00",
                "payment_method": "bank_transfer",
                "reference_number": "ADV-01",
                "idempotency_key": "pur-pay-1",
            },
        },
    )
    assert order_resp.status_code == 201
    pur = order_resp.json()["data"]
    assert pur["reference_number"] == "PUR-00001"
    assert pur["grand_total"] == "37500.00"
    assert pur["amount_paid"] == "10000.00"
    assert pur["outstanding_amount"] == "27500.00"
    assert pur["payment_status"] == "partial"

    # Stock must still be 5.000 while ordered
    assert Decimal(
        client.get(
            f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
        ).json()["data"]["current_stock"]
    ) == Decimal("5.000")

    # Receive the purchase -> stock jumps to 15.000
    recv_resp = client.patch(
        f"/api/v1/businesses/{biz_id}/purchases/{pur['id']}/status",
        headers=headers,
        json={"status": "received"},
    )
    assert recv_resp.status_code == 200
    assert recv_resp.json()["data"]["status"] == "received"

    assert Decimal(
        client.get(
            f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
        ).json()["data"]["current_stock"]
    ) == Decimal("15.000")

    # Supplier balance reflects 27500.00 payable
    sup_after = client.get(
        f"/api/v1/businesses/{biz_id}/suppliers/{supplier_id}", headers=headers
    ).json()["data"]
    assert sup_after["outstanding_balance"] == "27500.00"
    assert sup_after["total_purchases_count"] == 1

    # Record second payment (overpayment blocked first)
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/purchases/{pur['id']}/payments",
            headers=headers,
            json={"amount": "30000.00", "payment_method": "cash"},
        ).status_code
        == 422
    )

    pay2 = client.post(
        f"/api/v1/businesses/{biz_id}/purchases/{pur['id']}/payments",
        headers=headers,
        json={
            "amount": "27500.00",
            "payment_method": "bank_transfer",
            "idempotency_key": "pur-pay-2",
        },
    )
    assert pay2.status_code == 201

    sup_paid = client.get(
        f"/api/v1/businesses/{biz_id}/suppliers/{supplier_id}", headers=headers
    ).json()["data"]
    assert sup_paid["outstanding_balance"] == "0.00"

    # History endpoints return the purchase & 2 payments
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/suppliers/{supplier_id}/purchases",
            headers=headers,
        )
        .json()["meta"]["total"]
        == 1
    )
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/suppliers/{supplier_id}/payments",
            headers=headers,
        )
        .json()["meta"]["total"]
        == 2
    )


def test_purchase_cancellation_reversal_and_rbac(
    client: TestClient, db_session: Session
) -> None:
    headers, biz_id, product_id, supplier_id = _setup_owner_product_supplier(client)

    # Create received purchase directly (+8 sacks => stock 13.000)
    pur_resp = client.post(
        f"/api/v1/businesses/{biz_id}/purchases",
        headers=headers,
        json={
            "supplier_id": supplier_id,
            "status": "received",
            "items": [{"product_id": product_id, "quantity": "8.000"}],
            "initial_payment": {"amount": "5000.00", "payment_method": "cash"},
        },
    )
    assert pur_resp.status_code == 201
    pur_id = pur_resp.json()["data"]["id"]
    assert Decimal(
        client.get(
            f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
        ).json()["data"]["current_stock"]
    ) == Decimal("13.000")

    # Add inventory_manager user: can create/receive purchases, CANNOT record payments or cancel
    inv_headers = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="inv_pur@bizledger.et")
    )
    assert client.get("/api/v1/auth/me", headers=inv_headers).status_code == 200
    inv_user = db_session.scalar(
        select(User).where(User.email == "inv_pur@bizledger.et")
    )
    inv_role = db_session.scalar(
        select(Role).where(Role.code == "inventory_manager")
    )
    assert inv_user and inv_role
    db_session.add(
        BusinessMembership(
            business_id=uuid.UUID(biz_id),
            user_id=inv_user.id,
            role_id=inv_role.id,
            status="active",
        )
    )
    db_session.commit()

    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/purchases/{pur_id}/payments",
            headers=inv_headers,
            json={"amount": "1000.00", "payment_method": "cash"},
        ).status_code
        == 403
    )
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/purchases/{pur_id}/cancel",
            headers=inv_headers,
            json={"reason": "No cancel perm"},
        ).status_code
        == 403
    )

    # Owner cancels received purchase -> stock returns from 13 to 5, payment marked reversed
    cancel_resp = client.post(
        f"/api/v1/businesses/{biz_id}/purchases/{pur_id}/cancel",
        headers=headers,
        json={"reason": "Damaged bags returned to supplier"},
    )
    assert cancel_resp.status_code == 200
    cancelled = cancel_resp.json()["data"]
    assert cancelled["status"] == "cancelled"
    assert cancelled["payment_status"] == "void"
    assert cancelled["payments"][0]["status"] == "reversed"

    assert Decimal(
        client.get(
            f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
        ).json()["data"]["current_stock"]
    ) == Decimal("5.000")


def test_guest_purchase_without_registered_supplier(client: TestClient) -> None:
    headers, biz_id, product_id, _ = _setup_owner_product_supplier(client)

    guest_pur = client.post(
        f"/api/v1/businesses/{biz_id}/purchases",
        headers=headers,
        json={
            "status": "received",
            "items": [{"product_id": product_id, "quantity": "2.000"}],
            "initial_payment": {
                "amount": "7600.00",
                "payment_method": "cash",
            },
        },
    )
    assert guest_pur.status_code == 201
    data = guest_pur.json()["data"]
    assert data["supplier_id"] is None
    assert data["supplier_name"] is None
    assert data["payment_status"] == "paid"
    assert Decimal(data["grand_total"]) == Decimal("7600.00")

    # Stock increases from 5 to 7 cleanly
    assert Decimal(
        client.get(
            f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
        ).json()["data"]["current_stock"]
    ) == Decimal("7.000")
