"""Stage 5 & 6 tests: categories, products, units, decimal money, and inventory ledger."""

from decimal import Decimal
import uuid

from fastapi.testclient import TestClient

from tests.conftest import auth_headers, build_supabase_jwt


def _create_business(client: TestClient, token: str, name: str = "Habesha Mart") -> str:
    resp = client.post(
        "/api/v1/businesses",
        headers=auth_headers(token),
        json={"name": name, "business_type": "Grocery", "city": "Addis Ababa"},
    )
    assert resp.status_code == 201
    return resp.json()["data"]["id"]


def test_category_crud_archive_and_uniqueness(client: TestClient) -> None:
    token = build_supabase_jwt(email="cat_owner@bizledger.et")
    biz_id = _create_business(client, token)

    # Create
    c1 = client.post(
        f"/api/v1/businesses/{biz_id}/categories",
        headers=auth_headers(token),
        json={"name": "Beverages", "description": "Coffee, tea, and bottled drinks"},
    )
    assert c1.status_code == 201
    cat_id = c1.json()["data"]["id"]

    # Case-insensitive duplicate rejected
    dup = client.post(
        f"/api/v1/businesses/{biz_id}/categories",
        headers=auth_headers(token),
        json={"name": "beverages"},
    )
    assert dup.status_code == 409

    # Update
    upd = client.patch(
        f"/api/v1/businesses/{biz_id}/categories/{cat_id}",
        headers=auth_headers(token),
        json={"name": "Hot & Cold Beverages"},
    )
    assert upd.status_code == 200
    assert upd.json()["data"]["name"] == "Hot & Cold Beverages"

    # Archive hides from default list
    arch = client.post(
        f"/api/v1/businesses/{biz_id}/categories/{cat_id}/archive",
        headers=auth_headers(token),
    )
    assert arch.status_code == 200
    assert arch.json()["data"]["is_archived"] is True

    active_list = client.get(
        f"/api/v1/businesses/{biz_id}/categories",
        headers=auth_headers(token),
    )
    assert active_list.status_code == 200
    assert active_list.json()["data"] == []

    all_list = client.get(
        f"/api/v1/businesses/{biz_id}/categories?include_archived=true",
        headers=auth_headers(token),
    )
    assert len(all_list.json()["data"]) == 1


def test_product_crud_search_filter_units_and_opening_stock(client: TestClient) -> None:
    owner_token = build_supabase_jwt(email="prod_owner@bizledger.et", full_name="Kaleb Girma")
    outsider_token = build_supabase_jwt(email="outsider@bizledger.et", full_name="Outsider")
    biz_id = _create_business(client, owner_token)
    other_biz_id = _create_business(client, outsider_token, name="Other Shop")

    cat_resp = client.post(
        f"/api/v1/businesses/{biz_id}/categories",
        headers=auth_headers(owner_token),
        json={"name": "Grains & Flour"},
    )
    cat_id = cat_resp.json()["data"]["id"]

    # Create product with fractional kg opening stock and exact decimal ETB pricing
    p_resp = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=auth_headers(owner_token),
        json={
            "name": "White Teff 1kg",
            "description": "Magna white teff from Ada",
            "sku": "TEFF-W-01",
            "barcode": "8901234567890",
            "category_id": cat_id,
            "unit": "kg",
            "purchase_cost": "115.50",
            "selling_price": "145.75",
            "min_stock_threshold": "10.000",
            "opening_stock": "25.500",
        },
    )
    assert p_resp.status_code == 201
    product = p_resp.json()["data"]
    product_id = product["id"]
    assert product["unit"] == "kg"
    assert product["purchase_cost"] == "115.50"
    assert product["selling_price"] == "145.75"
    assert product["current_stock"] == "25.500"
    assert product["is_low_stock"] is False

    # Duplicate SKU rejected
    dup_sku = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=auth_headers(owner_token),
        json={"name": "Dup", "sku": "teff-w-01", "unit": "kg"},
    )
    assert dup_sku.status_code == 409

    # Cross-tenant category cannot be assigned to another business's product
    cross_cat = client.post(
        f"/api/v1/businesses/{other_biz_id}/products",
        headers=auth_headers(outsider_token),
        json={"name": "Stolen Cat", "sku": "X-1", "category_id": cat_id},
    )
    assert cross_cat.status_code == 404

    # Search by barcode & filter by category
    search_resp = client.get(
        f"/api/v1/businesses/{biz_id}/products?search=8901234&category_id={cat_id}",
        headers=auth_headers(owner_token),
    )
    assert search_resp.status_code == 200
    assert search_resp.json()["meta"]["total"] == 1
    assert search_resp.json()["data"][0]["id"] == product_id

    # Outsider cannot read owner's product
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/products/{product_id}",
            headers=auth_headers(outsider_token),
        ).status_code
        == 403
    )

    # Opening stock created a ledger entry
    mov_resp = client.get(
        f"/api/v1/businesses/{biz_id}/inventory/movements?product_id={product_id}",
        headers=auth_headers(owner_token),
    )
    assert mov_resp.status_code == 200
    movements = mov_resp.json()["data"]
    assert len(movements) == 1
    assert movements[0]["movement_type"] == "opening_stock"
    assert movements[0]["quantity_delta"] == "25.500"
    assert movements[0]["performed_by_name"] == "Kaleb Girma"


def test_stock_adjustments_negative_guard_idempotency_and_summary(client: TestClient) -> None:
    token = build_supabase_jwt(email="inv_owner@bizledger.et", full_name="Mekdes Hailu")
    biz_id = _create_business(client, token, name="Merkato Provisions")

    p_resp = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=auth_headers(token),
        json={
            "name": "Sunflower Oil 5L",
            "sku": "OIL-5L",
            "unit": "piece",
            "purchase_cost": "720.00",
            "selling_price": "850.00",
            "min_stock_threshold": "5.000",
            "opening_stock": "6.000",
        },
    )
    product_id = p_resp.json()["data"]["id"]

    # Invalid adjustment taking stock below zero is rejected
    invalid_out = client.post(
        f"/api/v1/businesses/{biz_id}/inventory/adjustments",
        headers=auth_headers(token),
        json={
            "product_id": product_id,
            "direction": "out",
            "quantity": "10.000",
            "reason": "Damaged goods write-off",
        },
    )
    assert invalid_out.status_code == 422
    assert invalid_out.json()["error"]["code"] == "INSUFFICIENT_STOCK"

    # Valid adjustment out (2 pieces) drops stock from 6 to 4 -> triggers low stock (<= 5)
    idem_key = f"adj-{uuid.uuid4()}"
    adj_out = client.post(
        f"/api/v1/businesses/{biz_id}/inventory/adjustments",
        headers=auth_headers(token),
        json={
            "product_id": product_id,
            "direction": "out",
            "quantity": "2.000",
            "reason": "Damaged bottle removed",
            "idempotency_key": idem_key,
        },
    )
    assert adj_out.status_code == 201
    m_data = adj_out.json()["data"]
    assert m_data["movement_type"] == "adjustment_out"
    assert m_data["quantity_before"] == "6.000"
    assert m_data["quantity_after"] == "4.000"

    # Retrying with same idempotency_key does NOT deduct stock again
    retry = client.post(
        f"/api/v1/businesses/{biz_id}/inventory/adjustments",
        headers=auth_headers(token),
        json={
            "product_id": product_id,
            "direction": "out",
            "quantity": "2.000",
            "reason": "Damaged bottle removed",
            "idempotency_key": idem_key,
        },
    )
    assert retry.status_code == 201
    assert retry.json()["data"]["id"] == m_data["id"]

    # Summary reflects 4.000 stock, low_stock_count == 1, exact cost value 4 * 720 = 2880.00
    summary_resp = client.get(
        f"/api/v1/businesses/{biz_id}/inventory/summary",
        headers=auth_headers(token),
    )
    assert summary_resp.status_code == 200
    summary = summary_resp.json()["data"]
    assert summary["total_products"] == 1
    assert summary["total_categories"] == 0
    assert summary["low_stock_count"] == 1
    assert summary["out_of_stock_count"] == 0
    assert summary["total_stock_quantity"] == "4.000"
    assert summary["total_inventory_cost_value"] == "2880.00"
    assert len(summary["recent_movements"]) == 2
    assert Decimal(summary["low_stock_products"][0]["current_stock"]) == Decimal("4.000")

    # Contradictory movement_type vs direction is rejected
    bad_combo = client.post(
        f"/api/v1/businesses/{biz_id}/inventory/adjustments",
        headers=auth_headers(token),
        json={
            "product_id": product_id,
            "direction": "in",
            "movement_type": "stock_out",
            "quantity": "1.000",
            "reason": "Contradictory test",
        },
    )
    assert bad_combo.status_code == 422

    # Valid stock_in movement with notes succeeds
    stock_in_resp = client.post(
        f"/api/v1/businesses/{biz_id}/inventory/adjustments",
        headers=auth_headers(token),
        json={
            "product_id": product_id,
            "direction": "in",
            "movement_type": "stock_in",
            "quantity": "3.000",
            "reason": "Supplier restock",
            "notes": "Invoice #INV-99",
        },
    )
    assert stock_in_resp.status_code == 201
    assert stock_in_resp.json()["data"]["movement_type"] == "stock_in"
    assert stock_in_resp.json()["data"]["notes"] == "Invoice #INV-99"
    assert stock_in_resp.json()["data"]["quantity_after"] == "7.000"

    # Archived product cannot be adjusted
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/products/{product_id}/archive",
            headers=auth_headers(token),
        ).status_code
        == 200
    )
    archived_adj = client.post(
        f"/api/v1/businesses/{biz_id}/inventory/adjustments",
        headers=auth_headers(token),
        json={
            "product_id": product_id,
            "direction": "in",
            "quantity": "1.000",
            "reason": "Attempt on archived",
        },
    )
    assert archived_adj.status_code == 422


def test_end_to_end_multi_business_workflow_and_isolation(client: TestClient) -> None:
    """Verify full Stage 8.10 end-to-end workflow across two businesses."""
    owner_token = build_supabase_jwt(email="e2e@bizledger.et", full_name="E2E Owner")
    other_token = build_supabase_jwt(email="rival@bizledger.et", full_name="Rival Owner")

    biz1_id = _create_business(client, owner_token, name="Addis Market 1")
    biz2_id = _create_business(client, owner_token, name="Addis Market 2")

    # Category in biz1
    cat_resp = client.post(
        f"/api/v1/businesses/{biz1_id}/categories",
        headers=auth_headers(owner_token),
        json={"name": "Cooking Oils"},
    )
    assert cat_resp.status_code == 201
    cat_id = cat_resp.json()["data"]["id"]

    # Search category
    cat_search = client.get(
        f"/api/v1/businesses/{biz1_id}/categories?search=oil",
        headers=auth_headers(owner_token),
    )
    assert len(cat_search.json()["data"]) == 1

    # Product + opening stock in biz1
    prod_resp = client.post(
        f"/api/v1/businesses/{biz1_id}/products",
        headers=auth_headers(owner_token),
        json={
            "name": "Olive Oil 1L",
            "sku": "OLV-1L",
            "category_id": cat_id,
            "unit": "l",
            "purchase_cost": "900.00",
            "selling_price": "1150.00",
            "min_stock_threshold": "5.000",
            "opening_stock": "10.000",
            "image_url": "https://storage.example.com/olive.png",
        },
    )
    assert prod_resp.status_code == 201
    prod_id = prod_resp.json()["data"]["id"]

    # Stock adjustment in biz1
    adj_resp = client.post(
        f"/api/v1/businesses/{biz1_id}/inventory/adjustments",
        headers=auth_headers(owner_token),
        json={
            "product_id": prod_id,
            "direction": "out",
            "movement_type": "stock_out",
            "quantity": "6.000",
            "reason": "Kitchen transfer",
        },
    )
    assert adj_resp.status_code == 201
    assert adj_resp.json()["data"]["quantity_after"] == "4.000"

    # Switch to biz2 -> biz1's product/category are NOT in biz2
    assert (
        client.get(
            f"/api/v1/businesses/{biz2_id}/products",
            headers=auth_headers(owner_token),
        ).json()["meta"]["total"]
        == 0
    )
    assert (
        client.get(
            f"/api/v1/businesses/{biz2_id}/categories",
            headers=auth_headers(owner_token),
        ).json()["data"]
        == []
    )
    assert (
        client.get(
            f"/api/v1/businesses/{biz2_id}/products/{prod_id}",
            headers=auth_headers(owner_token),
        ).status_code
        == 404
    )

    # Rival user cannot touch biz1
    assert (
        client.get(
            f"/api/v1/businesses/{biz1_id}/inventory/summary",
            headers=auth_headers(other_token),
        ).status_code
        == 403
    )


def test_product_supports_number_and_unitless_units(client: TestClient) -> None:
    token = build_supabase_jwt(email="units_owner@bizledger.et")
    headers = auth_headers(token)
    biz_id = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={"name": "Addis Supply", "business_type": "Retail"},
    ).json()["data"]["id"]

    for idx, unit in enumerate(("number", "unitless"), start=1):
        resp = client.post(
            f"/api/v1/businesses/{biz_id}/products",
            headers=headers,
            json={
                "name": f"Item {unit}",
                "sku": f"UNIT-{idx}",
                "unit": unit,
                "purchase_cost": "10.00",
                "selling_price": "15.00",
                "opening_stock": "4.000",
            },
        )
        assert resp.status_code == 201
        assert resp.json()["data"]["unit"] == unit
