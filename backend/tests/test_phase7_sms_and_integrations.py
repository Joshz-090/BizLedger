"""Phase 7 tests: Privacy-first SMS Intelligence, duplicate detection, financial posting & Smart Integrations."""

from decimal import Decimal
import hashlib
import hmac
import json
import uuid

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import BusinessMembership, Role, User
from tests.conftest import auth_headers, build_supabase_jwt


def _bootstrap(client: TestClient, email: str = "sms_owner@bizledger.et") -> tuple[dict[str, str], str]:
    headers = auth_headers(build_supabase_jwt(auth_user_id=uuid.uuid4(), email=email))
    biz_id = client.post(
        "/api/v1/businesses",
        headers=headers,
        json={"name": "Addis SMS & Trade", "business_type": "Retail", "timezone": "Africa/Addis_Ababa"},
    ).json()["data"]["id"]
    return headers, biz_id


def test_sms_consent_otp_filter_parsing_matching_duplicate_and_confirm_posting(
    client: TestClient,
) -> None:
    headers, biz_id = _bootstrap(client)

    # Setup product, customer, credit sale (3500.00), supplier & received purchase (1200.00)
    prod_id = client.post(
        f"/api/v1/businesses/{biz_id}/products",
        headers=headers,
        json={
            "name": "Wireless Router",
            "sku": "WR-10",
            "unit": "piece",
            "purchase_cost": "1000.00",
            "selling_price": "1750.00",
            "opening_stock": "10.000",
        },
    ).json()["data"]["id"]
    cust_id = client.post(
        f"/api/v1/businesses/{biz_id}/customers",
        headers=headers,
        json={"name": "Abebe Kebede", "phone": "+251911550011"},
    ).json()["data"]["id"]
    sup_id = client.post(
        f"/api/v1/businesses/{biz_id}/suppliers",
        headers=headers,
        json={"name": "Ethio Net Supply", "phone": "+251911550022"},
    ).json()["data"]["id"]

    sale = client.post(
        f"/api/v1/businesses/{biz_id}/sales",
        headers=headers,
        json={
            "customer_id": cust_id,
            "status": "completed",
            "items": [{"product_id": prod_id, "quantity": "2.000"}],
        },
    ).json()["data"]
    assert sale["outstanding_amount"] == "3500.00"

    purchase = client.post(
        f"/api/v1/businesses/{biz_id}/purchases",
        headers=headers,
        json={
            "supplier_id": sup_id,
            "status": "received",
            "items": [{"product_id": prod_id, "quantity": "1.000", "unit_cost": "1200.00"}],
        },
    ).json()["data"]

    # 1. Submitting without explicit user consent must fail (privacy-first)
    no_consent = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/messages",
        headers=headers,
        json={
            "message_text": "You have received ETB 3,500.00 from Abebe Kebede via Telebirr. Txn ID: TB88441122.",
            "input_method": "manual_paste",
        },
    )
    assert no_consent.status_code == 422

    # Grant explicit consent on manual_paste and csv_import
    for src_type in ("manual_paste", "csv_import"):
        assert (
            client.patch(
                f"/api/v1/businesses/{biz_id}/sms-intelligence/sources/{src_type}",
                headers=headers,
                json={"consent_granted": True, "is_enabled": True, "filter_otp": True},
            ).status_code
            == 200
        )

    # 2. OTP message is filtered locally without storing raw OTP code
    otp_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/messages",
        headers=headers,
        json={
            "message_text": "Your Telebirr OTP verification code is 994812. Do not share this code.",
            "input_method": "manual_paste",
        },
    )
    assert otp_resp.status_code == 201
    otp_cand = otp_resp.json()["data"]
    assert otp_cand["status"] == "ignored_otp"
    assert otp_cand["is_otp_filtered"] is True
    assert "994812" not in otp_cand["sanitized_preview"]

    # 3. Parse Telebirr customer inflow SMS with service fee -> matches Sale & Mobile Money account
    msg_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/messages",
        headers=headers,
        json={
            "message_text": "You have received ETB 3,500.00 from Abebe Kebede via Telebirr. Service fee of ETB 5.00. Txn ID: TB88441122.",
            "input_method": "manual_paste",
            "sender_label": "Telebirr",
        },
    )
    assert msg_resp.status_code == 201
    cand = msg_resp.json()["data"]
    assert cand["status"] == "pending"
    det = cand["detection"]
    assert det["is_financial_transaction"] is True
    assert det["transaction_category"] == "customer_payment"
    assert det["direction"] == "inflow"
    assert det["amount"] == "3500.00"
    assert det["fee_amount"] == "5.00"
    assert det["provider_name"] == "Telebirr"
    assert det["transaction_reference"] == "TB88441122"
    assert any(s["match_type"] == "sale_payment" and s["target_id"] == sale["id"] for s in cand["suggestions"])

    # Ensure no financial entry was auto-posted yet before explicit confirmation
    assert (
        client.get(f"/api/v1/businesses/{biz_id}/sales/{sale['id']}", headers=headers).json()["data"]["outstanding_amount"]
        == "3500.00"
    )

    # Duplicate exact submission warns about duplicate
    dup_resp = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/messages",
        headers=headers,
        json={
            "message_text": "You have received ETB 3,500.00 from Abebe Kebede via Telebirr. Service fee of ETB 5.00. Txn ID: TB88441122.",
            "input_method": "manual_paste",
        },
    )
    assert dup_resp.status_code == 201
    assert dup_resp.json()["data"]["detection"]["duplicate_warning"] is not None

    # 4. Confirm candidate as sale_payment + record fee separately
    accounts = client.get(f"/api/v1/businesses/{biz_id}/finance/accounts", headers=headers).json()["data"]
    momo_acc = next(a for a in accounts if a["account_type"] == "mobile_money")

    conf = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/candidates/{cand['id']}/confirm",
        headers=headers,
        json={
            "action_type": "sale_payment",
            "sale_id": sale["id"],
            "financial_account_id": momo_acc["id"],
            "payment_method": "mobile_money",
            "record_fee_separately": True,
        },
    )
    assert conf.status_code == 200
    assert conf.json()["data"]["status"] == "confirmed"

    # Sale is now fully paid, Mobile Money = 3500 - 5 (fee) = 3495.00!
    sale_after = client.get(f"/api/v1/businesses/{biz_id}/sales/{sale['id']}", headers=headers).json()["data"]
    assert sale_after["outstanding_amount"] == "0.00"
    assert sale_after["payment_status"] == "paid"

    accounts_after = client.get(f"/api/v1/businesses/{biz_id}/finance/accounts", headers=headers).json()["data"]
    momo_after = next(a for a in accounts_after if a["id"] == momo_acc["id"])
    assert Decimal(momo_after["current_balance"]) == Decimal("3495.00")

    # Confirming the same candidate again is blocked cleanly (409)
    assert (
        client.post(
            f"/api/v1/businesses/{biz_id}/sms-intelligence/candidates/{cand['id']}/confirm",
            headers=headers,
            json={"action_type": "sale_payment", "sale_id": sale["id"]},
        ).status_code
        == 409
    )

    # 5. Parse CBE supplier outflow and reject another candidate
    out_cand = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/messages",
        headers=headers,
        json={
            "message_text": "Your CBE account 100099884321 has been debited ETB 1200.00 paid to Ethio Net Supply. Ref: FT261199.",
            "input_method": "manual_paste",
        },
    ).json()["data"]
    assert out_cand["detection"]["account_hint"] == "****4321"
    assert out_cand["detection"]["direction"] == "outflow"
    conf_pur = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/candidates/{out_cand['id']}/confirm",
        headers=headers,
        json={
            "action_type": "purchase_payment",
            "purchase_id": purchase["id"],
            "payment_method": "bank_transfer",
        },
    )
    assert conf_pur.status_code == 200
    assert (
        client.get(f"/api/v1/businesses/{biz_id}/purchases/{purchase['id']}", headers=headers).json()["data"]["payment_status"]
        == "paid"
    )


def test_integrations_encryption_hmac_webhooks_csv_and_rbac_isolation(
    client: TestClient, db_session: Session
) -> None:
    headers, biz_id = _bootstrap(client, email="int_owner@bizledger.et")
    other_headers, _ = _bootstrap(client, email="int_other@bizledger.et")

    # Provider catalog lists supported adapters with honest capabilities/limitations
    provs = client.get("/api/v1/integrations/providers", headers=headers)
    assert provs.status_code == 200
    assert any(p["code"] == "telebirr" and p["is_live_supported"] is False for p in provs.json()["data"])
    assert any(p["code"] == "csv_export" and p["is_live_supported"] is True for p in provs.json()["data"])

    # Configure Telebirr integration with secret & webhook_secret -> secrets NEVER returned in response
    secret_val = "super_secret_telebirr_api_key_9876"
    webhook_secret = "whsec_live_123456"
    cfg = client.put(
        f"/api/v1/businesses/{biz_id}/integrations/telebirr",
        headers=headers,
        json={
            "environment": "sandbox",
            "status": "active",
            "config": {"merchant_app_id": "app_123", "api_secret": secret_val},
            "webhook_secret": webhook_secret,
        },
    )
    assert cfg.status_code == 200
    assert secret_val not in cfg.text
    assert cfg.json()["data"]["has_webhook_secret"] is True

    # Test connection works in sandbox
    test_conn = client.post(
        f"/api/v1/businesses/{biz_id}/integrations/telebirr/test", headers=headers
    )
    assert test_conn.status_code == 200
    assert test_conn.json()["data"]["ok"] is True

    # Verified HMAC webhook routes transaction into SMS review queue & deduplicates replay
    wh_payload = json.dumps(
        {
            "event_id": "ev_tb_1001",
            "event_type": "payment_received",
            "amount": "950.00",
            "currency": "ETB",
            "reference": "TBWH1001",
            "counterparty": "Bole Cafe",
        }
    ).encode("utf-8")
    wh_secret_hash = hashlib.sha256(webhook_secret.encode("utf-8")).hexdigest()
    good_sig = hmac.new(wh_secret_hash.encode("utf-8"), wh_payload, hashlib.sha256).hexdigest()

    bad_wh = client.post(
        f"/api/v1/businesses/{biz_id}/integrations/telebirr/webhook",
        headers={**headers, "Content-Type": "application/json", "X-BizLedger-Signature": "bad"},
        content=wh_payload,
    )
    assert bad_wh.status_code == 403

    ok_wh = client.post(
        f"/api/v1/businesses/{biz_id}/integrations/telebirr/webhook",
        headers={**headers, "Content-Type": "application/json", "X-BizLedger-Signature": good_sig},
        content=wh_payload,
    )
    assert ok_wh.status_code == 200
    assert ok_wh.json()["data"]["status"] == "processed"

    dup_wh = client.post(
        f"/api/v1/businesses/{biz_id}/integrations/telebirr/webhook",
        headers={**headers, "Content-Type": "application/json", "X-BizLedger-Signature": good_sig},
        content=wh_payload,
    )
    assert dup_wh.status_code == 200
    assert dup_wh.json()["data"]["status"] == "duplicate"

    # CSV Import & Export
    assert (
        client.patch(
            f"/api/v1/businesses/{biz_id}/sms-intelligence/sources/csv_import",
            headers=headers,
            json={"consent_granted": True, "is_enabled": True},
        ).status_code
        == 200
    )
    csv_imp = client.post(
        f"/api/v1/businesses/{biz_id}/integrations/csv/import",
        headers=headers,
        json={
            "provider_hint": "CBE",
            "csv_content": "type,amount,reference,description\ncredit,2200.00,FT9001,Customer deposit\n",
        },
    )
    assert csv_imp.status_code == 200
    assert csv_imp.json()["data"]["rows_imported"] == 1

    csv_exp = client.get(
        f"/api/v1/businesses/{biz_id}/integrations/csv/export", headers=headers
    )
    assert csv_exp.status_code == 200
    assert "type,reference,date,currency" in csv_exp.text

    # Tenant isolation & cashier RBAC denial
    assert (
        client.get(
            f"/api/v1/businesses/{biz_id}/sms-intelligence/candidates", headers=other_headers
        ).status_code
        == 403
    )

    cash_auth = uuid.uuid4()
    cash_headers = auth_headers(
        build_supabase_jwt(auth_user_id=cash_auth, email="cashier_sms@bizledger.et")
    )
    assert client.get("/api/v1/auth/me", headers=cash_headers).status_code == 200
    c_user = db_session.scalar(select(User).where(User.auth_user_id == cash_auth))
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
            f"/api/v1/businesses/{biz_id}/sms-intelligence/candidates", headers=cash_headers
        ).status_code
        == 403
    )


def test_sms_auto_sync_batch_provider_filtering_and_live_balance_sum(
    client: TestClient,
) -> None:
    headers, biz_id = _bootstrap(client, email="sms_auto@bizledger.et")

    # Configure android_sms_limited with consent + selected providers [telebirr, cbe]
    cfg = client.patch(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/sources/android_sms_limited",
        headers=headers,
        json={
            "consent_granted": True,
            "is_enabled": True,
            "filter_otp": True,
            "selected_providers": ["telebirr", "cbe"],
        },
    )
    assert cfg.status_code == 200
    assert cfg.json()["data"]["selected_providers"] == ["telebirr", "cbe"]

    # Sync batch with:
    # - 2 Telebirr messages (older balance 10000, newer balance 12450.50 -> latest wins)
    # - 1 CBE message (account ****1234, balance 48200.00)
    # - 1 OTP message (ignored locally / counted)
    # - 1 Awash Bank message (unselected -> ignored)
    batch = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/sync-batch",
        headers=headers,
        json={
            "input_method": "android_sms_limited",
            "messages": [
                {
                    "sender_label": "127",
                    "received_at": "2026-12-16T08:00:00Z",
                    "message_text": "You have received ETB 1,000.00 from Dawit via Telebirr. Your transaction number is TB1001. Your current balance is ETB 10,000.00.",
                },
                {
                    "sender_label": "Telebirr",
                    "received_at": "2026-12-16T10:00:00Z",
                    "message_text": "You have received ETB 2,450.50 from Sara via Telebirr. Your transaction number is TB1002. Your current E-Money Account balance is ETB 12,450.50.",
                },
                {
                    "sender_label": "CBE",
                    "received_at": "2026-12-16T11:00:00Z",
                    "message_text": "Dear Customer, your Account 1000*****1234 has been credited with ETB 15,000.00 on 16-Dec-2026. Your Current Balance is ETB 48,200.00. Ref: FT26350ABC12",
                },
                {
                    "sender_label": "Telebirr",
                    "received_at": "2026-12-16T11:05:00Z",
                    "message_text": "Your Telebirr OTP verification code is 551209. Do not share.",
                },
                {
                    "sender_label": "AwashBank",
                    "received_at": "2026-12-16T11:10:00Z",
                    "message_text": "Awash Bank: Account 0132*****9988 credited with ETB 9,000.00. Available Balance is ETB 90,000.00. Ref: AW7712",
                },
            ],
        },
    )
    assert batch.status_code == 200
    data = batch.json()["data"]
    assert data["ingested_count"] == 3
    assert data["otp_filtered_count"] == 1
    assert data["ignored_unselected_provider_count"] == 1
    assert data["skipped_duplicates"] == 0

    bal = data["balance_summary"]
    assert bal["total_balance"] == "60650.50"  # 12450.50 + 48200.00
    assert len(bal["accounts"]) == 2

    # Re-sending the exact same batch is idempotent (skipped as duplicates)
    batch2 = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/sync-batch",
        headers=headers,
        json={
            "input_method": "android_sms_limited",
            "messages": [
                {
                    "sender_label": "Telebirr",
                    "received_at": "2026-12-16T10:00:00Z",
                    "message_text": "You have received ETB 2,450.50 from Sara via Telebirr. Your transaction number is TB1002. Your current E-Money Account balance is ETB 12,450.50.",
                }
            ],
        },
    )
    assert batch2.status_code == 200
    assert batch2.json()["data"]["ingested_count"] == 0
    assert batch2.json()["data"]["skipped_duplicates"] == 1

    # Narrowing selected_providers to telebirr only updates GET /balances sum cleanly
    assert (
        client.patch(
            f"/api/v1/businesses/{biz_id}/sms-intelligence/sources/android_sms_limited",
            headers=headers,
            json={"selected_providers": ["telebirr"]},
        ).status_code
        == 200
    )
    bal_only_tb = client.get(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/balances",
        headers=headers,
    )
    assert bal_only_tb.status_code == 200
    assert bal_only_tb.json()["data"]["total_balance"] == "12450.50"
    assert len(bal_only_tb.json()["data"]["accounts"]) == 1


def test_real_ethiopian_cbe_and_telebirr_income_outcome_and_own_account(
    client: TestClient,
) -> None:
    """Verify real CBE & Telebirr SMS formats never sum sender accounts or mix income/outcome."""
    headers, biz_id = _bootstrap(client, email="eyasu_real_sms@bizledger.et")
    assert (
        client.patch(
            f"/api/v1/businesses/{biz_id}/sms-intelligence/sources/android_sms_limited",
            headers=headers,
            json={
                "consent_granted": True,
                "is_enabled": True,
                "selected_providers": ["telebirr", "cbe"],
            },
        ).status_code
        == 200
    )

    batch = client.post(
        f"/api/v1/businesses/{biz_id}/sms-intelligence/sync-batch",
        headers=headers,
        json={
            "input_method": "android_sms_limited",
            "messages": [
                # 1. CBE incoming from someone else's account 1**1007 to user's own account 1**3865
                {
                    "sender_label": "CBE",
                    "received_at": "2026-12-16T10:00:00Z",
                    "message_text": (
                        "Dear Eyasu Zerihun Asma You have received ETB 110.00 from account 1**1007 "
                        "(Dawit Kebede Gutema) to your account 1**3865. Your current balance is ETB 611.56. "
                        "Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-hfHCxOLFIMxvFasVCAFf"
                    ),
                },
                # 2. CBE outgoing from user's own account 1**3865 to recipient 1**0018 -> balance drops to 5.34
                {
                    "sender_label": "CBE",
                    "received_at": "2026-12-16T11:00:00Z",
                    "message_text": (
                        "Dear Eyasu Zerihun Asma You have successfully transferred ETB 350.00 from account "
                        "1**3865 to account 1**0018 (Mathiwos Emeru Ayza). Service charge of ETB 0.50 and "
                        "VAT(15%) of ETB 0.08 and Disaster Recovery(5%) of 0.03 with total of ETB 350.61. "
                        "Your current balance is ETB 5.34. Thanks for Banking with CBE. "
                        "https://mbreciept.cbe.com.et/v2-hfHCxOLQSAScP4tBlvjc"
                    ),
                },
                # 3. Telebirr incoming (balance 239.52)
                {
                    "sender_label": "127",
                    "received_at": "2026-12-16T10:30:00Z",
                    "message_text": (
                        "Dear Eyasu You have received ETB 200.00 from Eyasu Zerihun(2519****4460) 101705 "
                        "on 21/11/2026 16:56:57. Your transaction number is DKL9HC21YD. "
                        "Your current E-Money Account balance is ETB 239.52. Thank you for using telebirr Ethio telecom"
                    ),
                },
                # 4. Telebirr outgoing with same transaction number -> balance drops to 57.00
                {
                    "sender_label": "127",
                    "received_at": "2026-12-16T11:30:00Z",
                    "message_text": (
                        "Dear Eyasu You have transferred ETB 200.00 to Eyasu zerihun (2519****3268) "
                        "on 21/11/2026 16:56:57. Your transaction number is DKL9HC21YD. "
                        "The service fee is ETB 1.74 and 15% VAT on the service fee is ETB 0.26. "
                        "Your current E-Money Account balance is ETB 57.00. Thank you for using telebirr Ethio telecom"
                    ),
                },
            ],
        },
    )
    assert batch.status_code == 200
    res = batch.json()["data"]
    assert res["ingested_count"] == 4

    dets = {c["detection"]["amount"] + ":" + c["detection"]["direction"]: c["detection"] for c in res["candidates"]}
    cbe_in = dets["110.00:inflow"]
    cbe_out = dets["350.00:outflow"]
    tb_in = dets["200.00:inflow"]
    tb_out = dets["200.00:outflow"]

    # Own account must be ****3865 for BOTH CBE messages (never sender ****1007 or recipient ****0018!)
    assert cbe_in["account_hint"] == "****3865"
    assert cbe_in["counterparty_name"] == "Dawit Kebede Gutema"
    assert cbe_out["account_hint"] == "****3865"
    assert cbe_out["counterparty_name"] == "Mathiwos Emeru Ayza"
    assert tb_in["reported_balance"] == "239.52"
    assert tb_out["reported_balance"] == "57.00"

    bal = res["balance_summary"]
    # Combined remaining balance = latest CBE (5.34) + latest Telebirr (57.00) = 62.34 (NOT summing senders or transactions!)
    assert bal["total_balance"] == "62.34"
    assert len(bal["accounts"]) == 2
    assert bal["recent_inflow_total"] == "310.00"  # 110 + 200
    assert bal["recent_outflow_total"] == "550.00"  # 350 + 200

    # Verify unified single-call dashboard overview endpoint
    ov = client.get(
        f"/api/v1/businesses/{biz_id}/dashboard/overview",
        headers=headers,
    )
    assert ov.status_code == 200
    ov_data = ov.json()["data"]
    assert ov_data["inventory_summary"]["total_products"] == 0
    assert ov_data["sales_summary"]["total_sales_count"] == 0
    assert ov_data["purchases_summary"]["total_purchases_count"] == 0
    assert ov_data["finance_summary"]["total_cash_and_bank"] == "0.00"
    assert ov_data["dashboard_analytics"]["sales_count"] == 0
    assert ov_data["sms_balances"]["total_balance"] == "62.34"
