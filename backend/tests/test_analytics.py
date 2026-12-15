"""Phase 4 tests: Business Analytics, Profit & Loss, Cash Flow, Inventory Valuation, RBAC & Isolation."""

from datetime import date, datetime, timedelta, timezone
from decimal import Decimal
import uuid

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import BusinessMembership, Role, User
from tests.conftest import auth_headers, build_supabase_jwt


def _bootstrap_business(
    client: TestClient, email: str = "analytics_owner@bizledger.et", name: str = "Addis Analytics Co"
) -> tuple[dict[str, str], str]:
    headers = auth_headers(build_supabase_jwt(auth_user_id=uuid.uuid4(), email=email))
    resp = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={
            "name": name,
            "business_type": "Wholesale",
            "timezone": "Africa/Addis_Ababa",
        },
    )
    assert resp.status_code == 201
    return headers, resp.json()["data"]["id"]


def test_profit_and_loss_cash_flow_and_analytics_endpoints(client: TestClient) -> None:
    headers, biz_id = _bootstrap_business(client)

    # Empty business handles all analytics cleanly without divide-by-zero
    empty_dash = client.get(
        f"/api/v1/businesses/{biz_id}/analytics/dashboard", headers=headers
    )
    assert empty_dash.status_code == 200
    assert empty_dash.json()["data"]["net_profit"] == "0.00"
    assert empty_dash.json()["data"]["gross_profit_margin_pct"] is None

    # Create category + product: cost 600.00, selling 1000.00, opening stock 20
    cat_id = client.post(
        f"/api/v1/businesses/{biz_id}/categories",
        headers=headers,
        json={"name": "Appliances"},
    ).json()["data"]["id"]

    prod_id = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=headers,
        json={
            "name": "Espresso Maker",
            "sku": "ESP-100",
            "category_id": cat_id,
            "unit": "piece",
            "purchase_cost": "600.00",
            "selling_price": "1000.00",
            "opening_stock": "20.000",
        },
    ).json()["data"]["id"]

    cust_id = client.post(
        f"/api/v1/businesses/{biz_id}/customers",
        headers=headers,
        json={"name": "Habesha Cafe", "phone": "+251911334455"},
    ).json()["data"]["id"]

    sup_id = client.post(
        f"/api/v1/businesses/{biz_id}/suppliers",
        headers=headers,
        json={"name": "Horn Traders", "phone": "+251911334466"},
    ).json()["data"]["id"]

    # Example 8 P&L scenario:
    # 1) Sale of 10 units @ 1000 = 10,000 net revenue (+ 1,500 tax excluded from net revenue = 11,500 gross)
    #    COGS = 10 * 600 = 6,000; partial payment 7,000 cash received now, 4,500 AR remaining
    sale_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "customer_id": cust_id,
            "status": "completed",
            "tax_rate": "15.0000",
            "items": [{"product_id": prod_id, "quantity": "10.000"}],
            "initial_payment": {"amount": "7000.00", "payment_method": "cash"},
        },
    )
    assert sale_resp.status_code == 201
    sale_id = sale_resp.json()["data"]["id"]

    # Customer repays 1,500 more via cash (NOT new revenue, reduces AR to 3,000)
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/sales/{sale_id}/payments",
            headers=headers,
            json={"amount": "1500.00", "payment_method": "cash"},
        ).status_code
        == 201
    )

    # Cancelled sale must NOT count toward revenue or COGS
    cancelled_sale_id = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "status": "completed",
            "items": [{"product_id": prod_id, "quantity": "2.000"}],
        },
    ).json()["data"]["id"]
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/sales/{cancelled_sale_id}/cancel",
            headers=headers,
            json={"reason": "Customer changed order"},
        ).status_code
        == 200
    )

    # Purchase 5 units @ 600 = 3,000 (1,000 paid cash, 2,000 AP) -> must NOT count as OpEx
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/purchases",
            headers=headers,
            json={
                "supplier_id": sup_id,
                "status": "received",
                "items": [
                    {"product_id": prod_id, "quantity": "5.000", "unit_cost": "600.00"}
                ],
                "initial_payment": {"amount": "1000.00", "payment_method": "cash"},
            },
        ).status_code
        == 201
    )

    # Operating expense = 2,000 Rent paid cash -> Operating Profit = 4,000 - 2,000 = 2,000
    exp_cats = client.get(
        f"/api/v1/businesses/{biz_id}/finance/expenses/categories", headers=headers
    ).json()["data"]
    rent_cat = next(c for c in exp_cats if c["name"] == "Rent")
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/finance/expenses",
            headers=headers,
            json={
                "category_id": rent_cat["id"],
                "description": "Showroom monthly rent",
                "amount": "2000.00",
                "payment_method": "cash",
                "is_paid": True,
            },
        ).status_code
        == 201
    )

    # Other Income = 500 -> Net Profit = 2,000 + 500 = 2,500
    inc_cats = client.get(
        f"/api/v1/businesses/{biz_id}/finance/income/categories", headers=headers
    ).json()["data"]
    inc_cat = inc_cats[0]
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/finance/income",
            headers=headers,
            json={
                "category_id": inc_cat["id"],
                "description": "Packaging service fee",
                "amount": "500.00",
                "payment_method": "cash",
            },
        ).status_code
        == 201
    )

    # Internal transfer 1,000 cash -> bank -> NOT revenue/expense/inflow/outflow
    accounts = client.get(
        f"/api/v1/businesses/{biz_id}/finance/accounts", headers=headers
    ).json()["data"]
    cash_acc = next(a for a in accounts if a["account_type"] == "cash")
    bank_acc = next(a for a in accounts if a["account_type"] == "bank")
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/finance/transfers",
            headers=headers,
            json={
                "from_account_id": cash_acc["id"],
                "to_account_id": bank_acc["id"],
                "amount": "1000.00",
            },
        ).status_code
        == 201
    )

    # 1. Verify Profit & Loss
    pnl_resp = client.get(
        f"/api/v1/businesses/{biz_id}/analytics/profit-and-loss?preset=this_month",
        headers=headers,
    )
    assert pnl_resp.status_code == 200
    pnl = pnl_resp.json()["data"]
    assert pnl["sales_tax_excluded"] == "1500.00"
    assert pnl["net_sales_revenue"] == "10000.00"
    assert pnl["cost_of_goods_sold"] == "6000.00"
    assert pnl["gross_profit"] == "4000.00"
    assert pnl["gross_profit_margin_pct"] == "40.00"
    assert pnl["operating_expenses_total"] == "2000.00"
    assert pnl["operating_profit"] == "2000.00"
    assert pnl["other_income"] == "500.00"
    assert pnl["net_profit"] == "2500.00"
    assert pnl["has_complete_cost_data"] is True

    # 2. Verify Cash Flow reconciliation
    # Inflows: 7000 + 1500 (sales/AR) + 500 (other income) = 9000
    # Outflows: 1000 (supplier) + 2000 (expense) = 3000
    # Net cash flow = 6000; opening = 0; closing = 6000; internal transfer = 1000
    cf_resp = client.get(
        f"/api/v1/businesses/{biz_id}/analytics/cash-flow?preset=this_month",
        headers=headers,
    )
    assert cf_resp.status_code == 200
    cf = cf_resp.json()["data"]
    assert cf["cash_from_sales_and_receivables"] == "8500.00"
    assert cf["other_income_received"] == "500.00"
    assert cf["total_cash_inflows"] == "9000.00"
    assert cf["payments_to_suppliers"] == "1000.00"
    assert cf["operating_expenses_paid"] == "2000.00"
    assert cf["total_cash_outflows"] == "3000.00"
    assert cf["net_cash_flow"] == "6000.00"
    assert cf["internal_transfers_volume"] == "1000.00"
    assert cf["closing_cash_balance"] == "6000.00"
    assert Decimal(cf["opening_cash_balance"]) + Decimal(cf["net_cash_flow"]) == Decimal(
        cf["closing_cash_balance"]
    )

    # 3. Verify Dashboard Analytics KPIs
    dash = client.get(
        f"/api/v1/businesses/{biz_id}/analytics/dashboard?preset=this_month",
        headers=headers,
    ).json()["data"]
    assert dash["total_revenue_net"] == "10000.00"
    assert dash["net_profit"] == "2500.00"
    assert dash["total_liquid_balance"] == "6000.00"
    assert dash["customer_receivables"] == "3000.00"
    assert dash["supplier_payables"] == "2000.00"
    assert dash["inventory_value_wac"] == "9000.00"  # 15 units * 600

    # 4. Verify remaining analytics endpoints & custom date window
    today_iso = date.today().isoformat()
    for path in [
        f"/analytics/sales?preset=custom&start_date={today_iso}&end_date={today_iso}",
        "/analytics/purchases?preset=this_month",
        "/analytics/inventory?preset=this_month",
        "/analytics/expenses?preset=this_month",
        "/analytics/customers?preset=this_month",
        "/analytics/suppliers?preset=this_month",
    ]:
        r = client.get(f"/api/v1/businesses/{biz_id}{path}", headers=headers)
        assert r.status_code == 200, f"Failed {path}: {r.text}"

    inv_data = client.get(
        f"/api/v1/businesses/{biz_id}/analytics/inventory?preset=this_month",
        headers=headers,
    ).json()["data"]
    assert inv_data["total_stock_units"] == "15.000"
    assert inv_data["total_valuation_wac"] == "9000.00"
    assert inv_data["fast_moving_products"][0]["units_sold_in_period"] == "10.000"

    # Zero-cost product sets has_complete_cost_data = False
    free_prod = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=headers,
        json={
            "name": "Promo Item",
            "sku": "PRM-01",
            "unit": "piece",
            "purchase_cost": "0.00",
            "selling_price": "100.00",
            "opening_stock": "5.000",
        },
    ).json()["data"]["id"]
    client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={"status": "completed", "items": [{"product_id": free_prod, "quantity": "1.000"}]},
    )
    pnl_incomplete = client.get(
        f"/api/v1/businesses/{biz_id}/analytics/profit-and-loss?preset=this_month",
        headers=headers,
    ).json()["data"]
    assert pnl_incomplete["has_complete_cost_data"] is False


def test_analytics_rbac_and_tenant_isolation(
    client: TestClient, db_session: Session
) -> None:
    owner_headers, biz_a_id = _bootstrap_business(client, email="ana_owner@bizledger.et", name="Biz A")
    other_headers, _ = _bootstrap_business(client, email="ana_other@bizledger.et", name="Biz B")

    # Cross-business access denied
    assert (
        client.get(
            f"/api/v1/businesses/{biz_a_id}/analytics/dashboard", headers=other_headers
        ).status_code
        == 403
    )

    # Create accountant, inventory_manager & cashier memberships in Biz A
    acct_auth_id = uuid.uuid4()
    inv_auth_id = uuid.uuid4()
    cash_auth_id = uuid.uuid4()
    acct_headers = auth_headers(
        build_supabase_jwt(auth_user_id=acct_auth_id, email="acct_ana@bizledger.et")
    )
    inv_headers = auth_headers(
        build_supabase_jwt(auth_user_id=inv_auth_id, email="inv_mgr@bizledger.et")
    )
    cash_headers = auth_headers(
        build_supabase_jwt(auth_user_id=cash_auth_id, email="cashier_ana@bizledger.et")
    )
    assert client.get("/api/v1/auth/me", headers=acct_headers).status_code == 200
    assert client.get("/api/v1/auth/me", headers=inv_headers).status_code == 200
    assert client.get("/api/v1/auth/me", headers=cash_headers).status_code == 200

    acct_user = db_session.scalar(select(User).where(User.auth_user_id == acct_auth_id))
    inv_user = db_session.scalar(select(User).where(User.auth_user_id == inv_auth_id))
    cash_user = db_session.scalar(select(User).where(User.auth_user_id == cash_auth_id))
    acct_role = db_session.scalar(select(Role).where(Role.code == "accountant"))
    inv_role = db_session.scalar(select(Role).where(Role.code == "inventory_manager"))
    cash_role = db_session.scalar(select(Role).where(Role.code == "cashier"))
    assert acct_user and inv_user and cash_user and acct_role and inv_role and cash_role

    db_session.add_all(
        [
            BusinessMembership(
                business_id=uuid.UUID(biz_a_id),
                user_id=acct_user.id,
                role_id=acct_role.id,
                status="active",
            ),
            BusinessMembership(
                business_id=uuid.UUID(biz_a_id),
                user_id=inv_user.id,
                role_id=inv_role.id,
                status="active",
            ),
            BusinessMembership(
                business_id=uuid.UUID(biz_a_id),
                user_id=cash_user.id,
                role_id=cash_role.id,
                status="active",
            ),
        ]
    )
    db_session.commit()

    # accountant CAN view all financial & inventory analytics
    assert (
        client.get(
            f"/api/v1/businesses/{biz_a_id}/analytics/inventory", headers=acct_headers
        ).status_code
        == 200
    )
    assert (
        client.get(
            f"/api/v1/businesses/{biz_a_id}/analytics/profit-and-loss", headers=acct_headers
        ).status_code
        == 200
    )

    # inventory_manager & cashier CANNOT view financial analytics/margins
    for denied_headers in (inv_headers, cash_headers):
        assert (
            client.get(
                f"/api/v1/businesses/{biz_a_id}/analytics/dashboard", headers=denied_headers
            ).status_code
            == 403
        )
        assert (
            client.get(
                f"/api/v1/businesses/{biz_a_id}/analytics/profit-and-loss", headers=denied_headers
            ).status_code
            == 403
        )
        assert (
            client.get(
                f"/api/v1/businesses/{biz_a_id}/analytics/inventory", headers=denied_headers
            ).status_code
            == 403
        )

    # Invalid custom range rejected cleanly
    yesterday = (date.today() - timedelta(days=1)).isoformat()
    today_iso = date.today().isoformat()
    assert (
        client.get(
            f"/api/v1/businesses/{biz_a_id}/analytics/sales?preset=custom&start_date={today_iso}&end_date={yesterday}",
            headers=owner_headers,
        ).status_code
        == 422
    )
