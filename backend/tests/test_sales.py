"""Phase 2 Stage 2 & 6 tests: Sales lifecycle, Decimal totals, payments, reversals, and RBAC."""

from decimal import Decimal
import uuid

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import BusinessMembership, Role, User
from tests.conftest import auth_headers, build_supabase_jwt


def _setup_owner_with_product_and_customer(
    client: TestClient,
) -> tuple[dict[str, str], str, str, str]:
    headers = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="sales_owner@bizledger.et")
    )
    biz_resp = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={"name": "Addis Roasters", "business_type": "Retail"},
    )
    assert biz_resp.status_code == 201
    biz_id = biz_resp.json()["data"]["id"]

    prod_resp = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=headers,
        json={
            "name": "Buna Roast 500g",
            "sku": "BUNA-500",
            "unit": "packet",
            "purchase_cost": "180.00",
            "selling_price": "250.00",
            "opening_stock": "20.000",
            "min_stock_threshold": "5.000",
        },
    )
    assert prod_resp.status_code == 201
    product_id = prod_resp.json()["data"]["id"]

    cust_resp = client.post(
        f"/api/v1/businesses/{biz_id}/customers",
        headers=headers,
        json={
            "name": "Kaldi Cafe",
            "phone": "+251911778899",
            "customer_type": "organization",
        },
    )
    assert cust_resp.status_code == 201
    customer_id = cust_resp.json()["data"]["id"]

    return headers, biz_id, product_id, customer_id


def test_sale_totals_payments_customer_balance_and_idempotency(
    client: TestClient,
) -> None:
    headers, biz_id, product_id, customer_id = _setup_owner_with_product_and_customer(
        client
    )

    # Create completed sale with 4 packets @ 250.00 = 1000.00, 100.00 discount, 15% tax => 900 + 135 = 1035.00
    # Immediate partial payment of 400.00 => 635.00 outstanding
    sale_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "customer_id": customer_id,
            "status": "completed",
            "discount_amount": "100.00",
            "tax_rate": "15",
            "idempotency_key": "sale-req-1",
            "items": [
                {
                    "product_id": product_id,
                    "quantity": "4.000",
                }
            ],
            "initial_payment": {
                "amount": "400.00",
                "payment_method": "mobile_money",
                "reference_number": "TELEBIRR-123",
                "idempotency_key": "pay-req-1",
            },
        },
    )
    assert sale_resp.status_code == 201
    sale = sale_resp.json()["data"]
    assert sale["invoice_number"] == "INV-00001"
    assert sale["subtotal"] == "1000.00"
    assert sale["discount_amount"] == "100.00"
    assert sale["tax_amount"] == "135.00"
    assert sale["grand_total"] == "1035.00"
    assert sale["amount_paid"] == "400.00"
    assert sale["outstanding_amount"] == "635.00"
    assert sale["payment_status"] == "partial"

    # Duplicate sale request with same idempotency_key returns existing sale without deducting again
    dup_sale_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "customer_id": customer_id,
            "status": "completed",
            "idempotency_key": "sale-req-1",
            "items": [{"product_id": product_id, "quantity": "4.000"}],
        },
    )
    assert dup_sale_resp.status_code == 201
    assert dup_sale_resp.json()["data"]["id"] == sale["id"]

    # Stock should be 20 - 4 = 16
    prod_after = client.get(
        f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
    ).json()["data"]
    assert Decimal(prod_after["current_stock"]) == Decimal("16.000")

    # Customer balance should be 635.00
    cust_after = client.get(
        f"/api/v1/businesses/{biz_id}/customers/{customer_id}", headers=headers
    ).json()["data"]
    assert cust_after["outstanding_balance"] == "635.00"
    assert cust_after["total_sales_count"] == 1

    # Overpayment rejected
    overpay = client.post(
        f"/api/v1/businesses/{biz_id}/sales/{sale['id']}/payments",
        headers=headers,
        json={"amount": "700.00", "payment_method": "cash"},
    )
    assert overpay.status_code == 422

    # Idempotent second payment pays off remaining 635.00
    pay2_payload = {
        "amount": "635.00",
        "payment_method": "bank_transfer",
        "reference_number": "CBE-9988",
        "idempotency_key": "pay-req-2",
    }
    pay2 = client.post(
        f"/api/v1/businesses/{biz_id}/sales/{sale['id']}/payments",
        headers=headers,
        json=pay2_payload,
    )
    assert pay2.status_code == 201

    # Retry with same idempotency key does NOT fail or double charge
    pay2_retry = client.post(
        f"/api/v1/businesses/{biz_id}/sales/{sale['id']}/payments",
        headers=headers,
        json=pay2_payload,
    )
    assert pay2_retry.status_code == 201
    assert pay2_retry.json()["data"]["id"] == pay2.json()["data"]["id"]

    sale_paid = client.get(
        f"/api/v1/businesses/{biz_id}/sales/{sale['id']}", headers=headers
    ).json()["data"]
    assert sale_paid["payment_status"] == "paid"
    assert sale_paid["outstanding_amount"] == "0.00"
    assert len(sale_paid["payments"]) == 2

    # Customer history endpoints return the sale & both payments
    hist_sales = client.get(
        f"/api/v1/businesses/{biz_id}/customers/{customer_id}/sales",
        headers=headers,
    )
    assert hist_sales.status_code == 200
    assert hist_sales.json()["meta"]["total"] == 1

    hist_payments = client.get(
        f"/api/v1/businesses/{biz_id}/customers/{customer_id}/payments",
        headers=headers,
    )
    assert hist_payments.status_code == 200
    assert hist_payments.json()["meta"]["total"] == 2


def test_draft_sale_stock_guard_cancellation_reversal_and_rbac(
    client: TestClient, db_session: Session
) -> None:
    headers, biz_id, product_id, customer_id = _setup_owner_with_product_and_customer(
        client
    )

    # Walk-in draft sale does NOT touch stock
    draft_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "status": "draft",
            "items": [{"product_id": product_id, "quantity": "5.000"}],
        },
    )
    assert draft_resp.status_code == 201
    draft_id = draft_resp.json()["data"]["id"]
    prod_mid = client.get(
        f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
    ).json()["data"]
    assert Decimal(prod_mid["current_stock"]) == Decimal("20.000")

    # Trying to complete a sale exceeding stock fails atomically
    oversell = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "status": "completed",
            "items": [{"product_id": product_id, "quantity": "25.000"}],
        },
    )
    assert oversell.status_code == 422

    # Complete draft sale and pay in full
    comp_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sales/{draft_id}/complete",
        headers=headers,
        json={"initial_payment": {"amount": "1250.00", "payment_method": "cash"}},
    )
    assert comp_resp.status_code == 200
    assert Decimal(
        client.get(
            f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
        ).json()["data"]["current_stock"]
    ) == Decimal("15.000")

    # Cashier role cannot cancel sales, but can create/complete/pay
    cashier_headers = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="pos_cashier@bizledger.et")
    )
    assert client.get("/api/v1/auth/me", headers=cashier_headers).status_code == 200
    cashier_user = db_session.scalar(
        select(User).where(User.email == "pos_cashier@bizledger.et")
    )
    cashier_role = db_session.scalar(select(Role).where(Role.code == "cashier"))
    assert cashier_user and cashier_role
    db_session.add(
        BusinessMembership(
            business_id=uuid.UUID(biz_id),
            user_id=cashier_user.id,
            role_id=cashier_role.id,
            status="active",
        )
    )
    db_session.commit()

    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/sales/{draft_id}/cancel",
            headers=cashier_headers,
            json={"reason": "Test forbidden"},
        ).status_code
        == 403
    )

    # Owner cancels completed sale -> restores stock back to 20.000 and marks payment reversed
    cancel_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sales/{draft_id}/cancel",
        headers=headers,
        json={"reason": "Customer returned sealed packets"},
    )
    assert cancel_resp.status_code == 200
    cancelled = cancel_resp.json()["data"]
    assert cancelled["status"] == "cancelled"
    assert cancelled["payment_status"] == "void"
    assert cancelled["amount_paid"] == "0.00"
    assert cancelled["outstanding_amount"] == "0.00"
    assert cancelled["payments"][0]["status"] == "reversed"

    assert Decimal(
        client.get(
            f"/api/v1/businesses/{biz_id}/products/{product_id}", headers=headers
        ).json()["data"]["current_stock"]
    ) == Decimal("20.000")

    # Cross-business access denied
    other_headers = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="stranger@bizledger.et")
    )
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/sales/{draft_id}", headers=other_headers
        ).status_code
        == 403
    )
