# BizLedger Testing Strategy & Verification Coverage

## 1. Backend Automated Testing (`backend/tests/`)
- **Isolation**: Pytest uses an isolated SQLite/SQLAlchemy session harness for API/RBAC/workflow tests plus PostgreSQL migration & constraint checks (`test_database_integrity.py`) without wiping production data cleanly when configured.
- **Suites**:
  - `test_database_integrity.py` — Roles/permissions seeding, Alembic upgrade/downgrade roundtrip, duplicate membership block, cross-business composite FKs, decimal precision, ledger reconciliation.
  - `test_phase2_sales_purchases.py` — Sales, purchases, customer/supplier isolation, payment idempotency, stock reversals.
  - `test_phase3_4_finance_analytics.py` — Chart of accounts, double-entry balance checks, period locking, P&L, WAC COGS, Cash Flow reconciliation.
  - `test_phase5_ai_assistant.py` — Grounded AI tool calling, mock/provider abstraction, prompt-injection defense, RBAC tool filtering, SSE stream, daily token quotas.
  - `test_phase7_sms_and_integrations.py` — OTP filtering, Ethiopian Telebirr/CBE/Amole parsing, duplicate detection, confirmation-gated accounting impact, HMAC webhook verification, encrypted secrets.
  - `test_phase8_production_readiness.py` — Security headers, global sliding-window rate limit (`429`), authenticated `/health/metrics`, notification deduplication & RBAC filtering, preference toggles, SHA-256 backup creation + tamper detection + retention pruning.

Run backend suite in Windows PowerShell:
```powershell
Set-Location d:\projects\gashw\BizLedger\backend
.\.venv\Scripts\pytest.exe -v
```

## 2. Mobile Automated Testing (`mobile/test/`)
- Widget & integration tests use `ProviderScope` overrides with deterministic fakes (`test_fakes.dart`) and `InMemoryOfflineStore` so UI flows run reliably without live network or native Android SQLite plugins.
- **Suites**:
  - Phase 1–5 tests (`widget_test.dart`, `inventory_products_test.dart`, `phase2_sales_purchases_test.dart`, `phase3_4_finance_analytics_test.dart`, `phase5_ai_assistant_test.dart`)
  - `phase7_integrations_test.dart` — SMS Intelligence tabs, candidates, consent/privacy view, Smart Integrations provider catalog.
  - `phase8_offline_and_notifications_test.dart` — Notifications feed, read filtering, preferences tab, Offline catalog caching, queued offline sale creation with idempotency key, replay sync success, and `422` server conflict preservation (`CONFLICT` badge + Retry/Draft/Discard actions + sync failure alert).

Run Flutter analyzer & tests in Windows PowerShell:
```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
flutter analyze
flutter test
```
