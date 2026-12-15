"""Phase 3 tests: Double-entry accounting, WAC costing, income, expenses, transfers, AR/AP & period locking."""

from decimal import Decimal
import uuid

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import BusinessMembership, Role, User
from tests.conftest import auth_headers, build_supabase_jwt


def _bootstrap_business(client: TestClient, email: str = "fin_owner@bizledger.et") -> tuple[dict[str, str], str]:
    headers = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email=email)
    )
    resp = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={
            "name": "Merkato Financial Co",
            "business_type": "Wholesale",
            "timezone": "Africa/Addis_Ababa",
        },
    )
    assert resp.status_code == 201
    return headers, resp.json()["data"]["id"]


def test_financial_scenarios_cash_credit_purchase_expense_transfer_and_trial_balance(
    client: TestClient,
) -> None:
    headers, biz_id = _bootstrap_business(client)

    # Create product: cost 600, selling 1000, opening stock 10
    prod_id = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=headers,
        json={
            "name": "Coffee Machine",
            "sku": "CFM-01",
            "unit": "piece",
            "purchase_cost": "600.00",
            "selling_price": "1000.00",
            "opening_stock": "10.000",
        },
    ).json()["data"]["id"]

    # Create customer & supplier
    cust_id = client.post(
        f"/api/v1/businesses/{biz_id}/customers",
        headers=headers,
        json={"name": "Bole Bistro", "phone": "+251911220011"},
    ).json()["data"]["id"]

    sup_id = client.post(
        f"/api/v1/businesses/{biz_id}/suppliers",
        headers=headers,
        json={"name": "Ethio Import PLC", "phone": "+251911220022"},
    ).json()["data"]["id"]

    # Example 1: Cash sale of 1 unit @ 1000.00 (cost 600.00)
    sale1 = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "customer_id": cust_id,
            "status": "completed",
            "items": [{"product_id": prod_id, "quantity": "1.000"}],
            "initial_payment": {"amount": "1000.00", "payment_method": "cash"},
        },
    ).json()["data"]
    assert sale1["items"][0]["cogs_amount"] == "600.00"

    # Example 2: Credit sale of 1 unit @ 1000.00 (unpaid)
    sale2 = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "customer_id": cust_id,
            "status": "completed",
            "items": [{"product_id": prod_id, "quantity": "1.000"}],
        },
    ).json()["data"]

    # Example 3: Customer pays 400 later -> Cash +400 (now 1400), AR = 600
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/sales/{sale2['id']}/payments",
            headers=headers,
            json={"amount": "400.00", "payment_method": "cash"},
        ).status_code
        == 201
    )

    # Example 4: Inventory purchase on credit (2000.00) at 500/unit -> 4 units
    pur = client.post(
        f"/api/v1/businesses/{biz_id}/purchases",
        headers=headers,
        json={
            "supplier_id": sup_id,
            "status": "received",
            "items": [
                {"product_id": prod_id, "quantity": "4.000", "unit_cost": "500.00"}
            ],
        },
    ).json()["data"]
    assert pur["grand_total"] == "2000.00"

    # Verify WAC updated from (8*600 + 4*500) / 12 = 6800/12 = 566.67
    prod_after = client.get(
        f"/api/v1/businesses/{biz_id}/products/{prod_id}", headers=headers
    ).json()["data"]
    assert prod_after["weighted_avg_cost"] == "566.67"

    # Example 5: Supplier repayment 500 cash -> Cash = 900, AP = 1500
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/purchases/{pur['id']}/payments",
            headers=headers,
            json={"amount": "500.00", "payment_method": "cash"},
        ).status_code
        == 201
    )

    # Example 6: Operating expense 300 electricity paid cash -> Cash = 600
    exp_cats = client.get(
        f"/api/v1/businesses/{biz_id}/finance/expenses/categories", headers=headers
    ).json()["data"]
    elec_cat = next(c for c in exp_cats if c["name"] == "Electricity")
    exp_resp = client.post(
        f"/api/v1/businesses/{biz_id}/finance/expenses",
        headers=headers,
        json={
            "category_id": elec_cat["id"],
            "description": "Monthly electric bill",
            "amount": "300.00",
            "payment_method": "cash",
            "is_paid": True,
        },
    )
    assert exp_resp.status_code == 201

    # Example 7: Internal transfer 500 cash -> bank -> Cash = 100, Bank = 500
    accounts = client.get(
        f"/api/v1/businesses/{biz_id}/finance/accounts", headers=headers
    ).json()["data"]
    cash_acc = next(a for a in accounts if a["account_type"] == "cash")
    bank_acc = next(a for a in accounts if a["account_type"] == "bank")
    trf_resp = client.post(
        f"/api/v1/businesses/{biz_id}/finance/transfers",
        headers=headers,
        json={
            "from_account_id": cash_acc["id"],
            "to_account_id": bank_acc["id"],
            "amount": "500.00",
            "reference_number": "DEP-001",
        },
    )
    assert trf_resp.status_code == 201

    summary = client.get(
        f"/api/v1/businesses/{biz_id}/finance/summary", headers=headers
    ).json()["data"]
    assert summary["cash_balance"] == "100.00"
    assert summary["bank_balance"] == "500.00"
    assert summary["total_receivables"] == "600.00"
    assert summary["total_payables"] == "1500.00"
    assert summary["total_operating_expenses"] == "300.00"

    # Trial balance must be strictly balanced (DR == CR)
    tb = client.get(
        f"/api/v1/businesses/{biz_id}/accounting/trial-balance", headers=headers
    ).json()["data"]
    assert tb["is_balanced"] is True
    assert Decimal(tb["total_debit"]) == Decimal(tb["total_credit"])
    assert Decimal(tb["total_debit"]) > Decimal("0")

    # Statements & Aging
    cust_stmt = client.get(
        f"/api/v1/businesses/{biz_id}/finance/receivables/statement/{cust_id}",
        headers=headers,
    ).json()["data"]
    assert cust_stmt["closing_balance"] == "600.00"
    assert len(cust_stmt["lines"]) == 4  # 2 sales + 2 payments

    sup_stmt = client.get(
        f"/api/v1/businesses/{biz_id}/finance/payables/statement/{sup_id}",
        headers=headers,
    ).json()["data"]
    assert sup_stmt["closing_balance"] == "1500.00"

    aging = client.get(
        f"/api/v1/businesses/{biz_id}/finance/receivables/aging", headers=headers
    ).json()["data"]
    assert aging["totals"]["total"] == "600.00"


def test_unbalanced_journal_rejected_period_locking_and_reversal(
    client: TestClient, db_session: Session
) -> None:
    headers, biz_id = _bootstrap_business(client, email="acct_owner@bizledger.et")
    coa = client.get(
        f"/api/v1/businesses/{biz_id}/accounting/accounts", headers=headers
    ).json()["data"]
    cash_coa = next(a for a in coa if a["code"] == "1010")
    cap_coa = next(a for a in coa if a["code"] == "3000")

    # Unbalanced posted entry rejected
    bad_je = client.post(
        f"/api/v1/businesses/{biz_id}/accounting/journal-entries",
        headers=headers,
        json={
            "description": "Unbalanced test",
            "status": "posted",
            "lines": [
                {"account_id": cash_coa["id"], "debit_amount": "100.00"},
                {"account_id": cap_coa["id"], "credit_amount": "90.00"},
            ],
        },
    )
    assert bad_je.status_code == 422

    # Balanced posted entry succeeds and can be reversed
    good_je = client.post(
        f"/api/v1/businesses/{biz_id}/accounting/journal-entries",
        headers=headers,
        json={
            "description": "Owner cash injection",
            "status": "posted",
            "lines": [
                {"account_id": cash_coa["id"], "debit_amount": "5000.00"},
                {"account_id": cap_coa["id"], "credit_amount": "5000.00"},
            ],
        },
    )
    assert good_je.status_code == 201
    je_id = good_je.json()["data"]["id"]

    rev_je = client.post(
        f"/api/v1/businesses/{biz_id}/accounting/journal-entries/{je_id}/reverse",
        headers=headers,
        json={"reason": "Entered in wrong entity"},
    )
    assert rev_je.status_code == 200
    assert rev_je.json()["data"]["reversed_entry_id"] == je_id

    # Create and lock a period -> posting inside locked date is blocked
    period = client.post(
        f"/api/v1/businesses/{biz_id}/accounting/periods",
        headers=headers,
        json={
            "name": "Jan 2025",
            "period_type": "monthly",
            "start_date": "2025-01-01",
            "end_date": "2025-01-31",
        },
    ).json()["data"]
    assert (
        client.patch(
            f"/api/v1/businesses/{biz_id}/accounting/periods/{period['id']}/status",
            headers=headers,
            json={"status": "locked"},
        ).status_code
        == 200
    )

    locked_je = client.post(
        f"/api/v1/businesses/{biz_id}/accounting/journal-entries",
        headers=headers,
        json={
            "entry_date": "2025-01-15T10:00:00Z",
            "description": "Blocked backdated post",
            "status": "posted",
            "lines": [
                {"account_id": cash_coa["id"], "debit_amount": "100.00"},
                {"account_id": cap_coa["id"], "credit_amount": "100.00"},
            ],
        },
    )
    assert locked_je.status_code == 409

    # Cashier role cannot access accounting/finance endpoints
    cashier_headers = auth_headers(
        build_supabase_jwt(auth_user_id=uuid.uuid4(), email="cashier_fin@bizledger.et")
    )
    assert client.get("/api/v1/auth/me", headers=cashier_headers).status_code == 200
    c_user = db_session.scalar(
        select(User).where(User.email == "cashier_fin@bizledger.et")
    )
    c_role = db_session.scalar(select(Role).where(Role.code == "cashier"))
    assert c_user and c_role
    db_session.add(
        BusinessMembership(
            business_id=uuid.UUID(biz_id),
            user_id=c_user.id,
            role_id=c_role.id,
            status="active",
        )
    )
    db_session.commit()

    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/finance/summary", headers=cashier_headers
        ).status_code
        == 403
    )
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/accounting/trial-balance",
            headers=cashier_headers,
        ).status_code
        == 403
    )
