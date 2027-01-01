"""Tests for customer credit limits and end-of-day cash register reconciliation."""

import uuid

from fastapi.testclient import TestClient

from tests.conftest import auth_headers, build_supabase_jwt


def _setup_owner_business(
    client: TestClient, email: str, name: str
) -> tuple[dict[str, str], str]:
    headers = auth_headers(
        build_supabase_jwt(
            auth_user_id=uuid.uuid4(),
            email=email,
            full_name=email.split("@")[0],
        )
    )
    res = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={"name": name, "business_type": "Retail", "default_currency": "ETB"},
    )
    assert res.status_code == 201
    return headers, res.json()["data"]["id"]


def test_customer_credit_limit_create_update_and_validation(client: TestClient) -> None:
    headers, biz_id = _setup_owner_business(
        client, "credit-owner@bizledger.et", "Bole Mart"
    )

    # Create with credit limit
    res = client.post(
        f"/api/v1/businesses/{biz_id}/customers",
        headers=headers,
        json={
            "name": "Abebe Kebede",
            "phone": "+251911000111",
            "credit_limit": "5000.00",
        },
    )
    assert res.status_code == 201
    cust = res.json()["data"]
    assert cust["credit_limit"] == "5000.00"

    # Update credit limit
    upd = client.patch(
        f"/api/v1/businesses/{biz_id}/customers/{cust['id']}",
        headers=headers,
        json={"credit_limit": "7500.50"},
    )
    assert upd.status_code == 200
    assert upd.json()["data"]["credit_limit"] == "7500.50"

    # Negative credit limit rejected
    bad = client.post(
        f"/api/v1/businesses/{biz_id}/customers",
        headers=headers,
        json={"name": "Invalid Limit", "credit_limit": "-10.00"},
    )
    assert bad.status_code == 422


def test_cash_closing_preview_exact_over_short_and_isolation(client: TestClient) -> None:
    headers_a, biz_a = _setup_owner_business(
        client, "cash-a@bizledger.et", "Merkato Shop"
    )
    headers_b, _ = _setup_owner_business(
        client, "cash-b@bizledger.et", "Other Shop"
    )

    # Get cash account & verify preview starts at 0.00
    preview1 = client.get(
        f"/api/v1/businesses/{biz_a}/finance/cash-closings/preview",
        headers=headers_a,
    )
    assert preview1.status_code == 200
    p1 = preview1.json()["data"]
    cash_account_id = p1["financial_account_id"]
    assert p1["expected_balance"] == "0.00"
    assert p1["already_closed_today"] is False

    # Post an income of 1000 ETB into the cash account
    inc_cats = client.get(
        f"/api/v1/businesses/{biz_a}/finance/income/categories",
        headers=headers_a,
    ).json()["data"]
    inc_res = client.post(
        f"/api/v1/businesses/{biz_a}/finance/income",
        headers=headers_a,
        json={
            "category_id": inc_cats[0]["id"],
            "financial_account_id": cash_account_id,
            "description": "Cash float seed",
            "amount": "1000.00",
            "payment_method": "cash",
            "status": "posted",
        },
    )
    assert inc_res.status_code == 201

    preview2 = client.get(
        f"/api/v1/businesses/{biz_a}/finance/cash-closings/preview",
        headers=headers_a,
        params={"financial_account_id": cash_account_id},
    )
    assert preview2.status_code == 200
    p2 = preview2.json()["data"]
    assert p2["cash_inflows_today"] == "1000.00"
    assert p2["expected_balance"] == "1000.00"

    # Exact match closing (no variance JE)
    exact_res = client.post(
        f"/api/v1/businesses/{biz_a}/finance/cash-closings",
        headers=headers_a,
        json={
            "financial_account_id": cash_account_id,
            "counted_balance": "1000.00",
            "notes": "Morning shift balanced",
            "idempotency_key": "close-exact-1",
        },
    )
    assert exact_res.status_code == 201
    exact = exact_res.json()["data"]
    assert exact["variance_amount"] == "0.00"
    assert exact["journal_entry_id"] is None

    # Idempotent replay returns exact same row
    replay_res = client.post(
        f"/api/v1/businesses/{biz_a}/finance/cash-closings",
        headers=headers_a,
        json={
            "financial_account_id": cash_account_id,
            "counted_balance": "1000.00",
            "idempotency_key": "close-exact-1",
        },
    )
    assert replay_res.status_code == 201
    assert replay_res.json()["data"]["id"] == exact["id"]

    # Overage (+50.00) posts balanced journal entry and raises account balance to 1050.00
    over_res = client.post(
        f"/api/v1/businesses/{biz_a}/finance/cash-closings",
        headers=headers_a,
        json={
            "financial_account_id": cash_account_id,
            "counted_balance": "1050.00",
            "notes": "Extra cash found",
        },
    )
    assert over_res.status_code == 201
    over = over_res.json()["data"]
    assert over["variance_amount"] == "50.00"
    assert over["journal_entry_id"] is not None

    # Shortage (-30.00 -> 1020.00) posts balanced journal entry and adjusts balance to 1020.00
    short_res = client.post(
        f"/api/v1/businesses/{biz_a}/finance/cash-closings",
        headers=headers_a,
        json={
            "financial_account_id": cash_account_id,
            "counted_balance": "1020.00",
            "notes": "Drawer short 30 ETB",
        },
    )
    assert short_res.status_code == 201
    short = short_res.json()["data"]
    assert short["expected_balance"] == "1050.00"
    assert short["variance_amount"] == "-30.00"
    assert short["journal_entry_id"] is not None

    # Confirm history list & tenant isolation
    hist = client.get(
        f"/api/v1/businesses/{biz_a}/finance/cash-closings",
        headers=headers_a,
    )
    assert hist.status_code == 200
    assert hist.json()["meta"]["total"] == 3

    cross = client.get(
        f"/api/v1/businesses/{biz_a}/finance/cash-closings/preview",
        headers=headers_b,
    )
    assert cross.status_code == 403
