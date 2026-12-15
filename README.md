# BizLedger — Phases 1–5

BizLedger is a multi-tenant, AI-ready, offline-capable business & inventory management platform targeting Ethiopian SMEs (default currency: `ETB`, default country: `Ethiopia`, default timezone: `Africa/Addis_Ababa`).

## Repository Layout

- `backend/` — FastAPI + SQLAlchemy 2.x + Alembic + Pydantic v2 + PostgreSQL (Supabase)
- `mobile/` — Android-first Flutter application (Riverpod, GoRouter, Dio, Supabase Auth)
- `docs/` — [architecture.md](docs/architecture.md), [database-design.md](docs/database-design.md), [development-setup.md](docs/development-setup.md), [phase-2-sales-and-purchases.md](docs/phase-2-sales-and-purchases.md), [phase-3-financial-management.md](docs/phase-3-financial-management.md), [phase-4-reports-and-analytics.md](docs/phase-4-reports-and-analytics.md), [phase-5-ai-business-assistant.md](docs/phase-5-ai-business-assistant.md), [ai-architecture.md](docs/ai-architecture.md), [ai-provider-integration.md](docs/ai-provider-integration.md), [ai-business-tools.md](docs/ai-business-tools.md), [ai-security.md](docs/ai-security.md), [ai-cost-management.md](docs/ai-cost-management.md), [ai-conversation-management.md](docs/ai-conversation-management.md), [accounting-architecture.md](docs/accounting-architecture.md), [chart-of-accounts.md](docs/chart-of-accounts.md), [financial-workflows.md](docs/financial-workflows.md), [profit-calculation.md](docs/profit-calculation.md), [cash-flow-calculation.md](docs/cash-flow-calculation.md), [analytics-kpi-definitions.md](docs/analytics-kpi-definitions.md), [financial-security.md](docs/financial-security.md), [api-documentation.md](docs/api-documentation.md)

---

## Implemented Capabilities

### Phase 1 Foundation

1. **Authentication & Profiles** (Supabase Auth + FastAPI JWKS/JWT verification): registration, login, password recovery, secure token persistence (`FlutterSecureStorage`), `GET/PATCH /api/v1/auth/me`.
2. **Multi-Business Management**: create, view, update, archive (owner-only), and switch between multiple businesses with automatic business-scoped cache isolation.
3. **Membership, Invitations & RBAC**: seeded roles (`owner`, `manager`, `inventory_manager`, `cashier`), granular permission checks, secure SHA-256 token invitations (`pending` / `accepted` / `revoked` / `expired`), member role/status updates, member removal, explicit ownership transfer, and append-only `audit_logs`.
4. **Product Categories & Catalog**: search, nested categories (`parent_category_id`), archive/restore, product CRUD, unit support (`piece`, `kg`, `g`, `l`, `ml`, `box`, `packet`, `carton`), `NUMERIC(14, 2)` / `Decimal` monetary precision, SKU uniqueness, barcode & optional `image_url`, and paginated listing.
5. **Ledger-Backed Inventory**: opening stock on product creation, `stock_in`, `stock_out`, `adjustment_in`, `adjustment_out` with row-level locking (`SELECT ... FOR UPDATE`), `idempotency_key` deduplication, negative-stock policy enforcement, low-stock & out-of-stock detection, and PostgreSQL immutability trigger on `inventory_movements`.

### Phase 2: Sales, Purchases, Customers & Suppliers

6. **Customer & Supplier Management**: individual/organization customers, supplier TIN/contact profiles, active phone uniqueness per business, transaction history, and live receivable/payable balances.
7. **Sales & Invoicing**: walk-in or customer sales, configurable tax & discounts, backend `Decimal` recalculation, sequential `INV-00001` numbering, Draft/Completed/Cancelled workflow, full/partial/credit/multi-payment recording, invoice receipt view, and atomic stock deduction/reversal.
8. **Purchases & Payables**: sequential `PUR-00001` purchase orders, Draft/Ordered/Received/Cancelled workflow, atomic stock-in on receipt, supplier payments & reversal audit trail, separated from operating expenses.

### Phase 3: Financial Management & Double-Entry Accounting

9. **Double-Entry General Ledger & Costing**: Chart of Accounts, immutable balanced `JournalEntry` + `JournalEntryLine` posting, `FinancialPeriod` close/lock controls, Trial Balance, and Weighted Average Cost (`WAC`) snapshotting on completed sales.
10. **Cash, Bank, Income, Expenses & Debt Statements**: multi-account cash/bank/telebirr tracking, atomic internal transfers, non-sale income, paid/unpaid operating expenses, and chronological customer/supplier debt statements & aging reports (`current`, `1-30d`, `31-60d`, `61-90d`, `90d+`).

### Phase 4: Reports & Business Analytics

11. **Financial Statements & Analytics Dashboards**: backend-authoritative KPIs, Profit & Loss (tax-excluded, WAC COGS, incomplete-cost warning), Cash Flow reconciliation, Sales/Purchase/Expense/Inventory/Partner analytics, business-timezone presets (`Africa/Addis_Ababa`), and interactive Flutter trend & breakdown charts.

### Phase 5: AI Business Assistant

12. **Provider-Independent Grounded AI Assistant**: Gemini, OpenAI-compatible, and deterministic mock adapters, 26 read-only RBAC-enforced business intelligence tools, prompt-injection defense, sliding-window rate & daily token budgets, evidence-based business insights, and Flutter Markdown chat UI.

---

## Quick Start (Windows PowerShell)

### 1. Backend

```powershell
Set-Location d:\projects\gashw\BizLedger\backend
Copy-Item .env.example .env
# Fill in DATABASE_URL (Supabase Session Pooler URI), SUPABASE_URL, SUPABASE_ANON_KEY

.\.venv\Scripts\alembic.exe upgrade head
.\.venv\Scripts\pytest.exe -v
.\.venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000
```

Health endpoints:
- `GET http://127.0.0.1:8000/health`
- `GET http://127.0.0.1:8000/api/v1/health`
- `GET http://127.0.0.1:8000/api/v1/health/db`

### 2. Mobile (Android Device over USB or Emulator)

```powershell
# For a physical Android device over USB (forwarding phone localhost:8000 -> PC localhost:8000):
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8000 tcp:8000

Set-Location d:\projects\gashw\BizLedger\mobile
Copy-Item env.example.json env.json
# Set API_BASE_URL (http://127.0.0.1:8000/api/v1 for USB/Windows, http://10.0.2.2:8000/api/v1 for Emulator)

flutter analyze
flutter test
flutter run --dart-define-from-file=env.json
```

See [docs/development-setup.md](docs/development-setup.md) and [docs/database-design.md](docs/database-design.md) for detailed configuration, migration, and troubleshooting guides.
