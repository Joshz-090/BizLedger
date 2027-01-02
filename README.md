# BizLedger

**BizLedger** is a multi-tenant, AI-ready, offline-capable business management platform built for small and medium-sized enterprises—starting with Ethiopian businesses (`ETB`, `Africa/Addis_Ababa`, **English & Amharic** UI).

It combines a fast **Android-first Flutter mobile app** with a **FastAPI + PostgreSQL (Supabase) backend** to unify inventory, sales, purchases, double-entry accounting, Telebirr/bank SMS balance tracking, and a grounded AI business assistant in one system.

---

## Why BizLedger?

Many SMEs track sales in notebooks, inventory in spreadsheets, and Telebirr or bank transfers across scattered SMS messages. BizLedger brings those operations into one permission-controlled ledger:

- **One workspace per business, multiple businesses per user**: Switch seamlessly between businesses with role-based permissions (`owner`, `manager`, `cashier`, `inventory_manager`).
- **Real financial precision**: Every price, quantity, tax, COGS calculation, and journal line uses exact `Decimal` / PostgreSQL `NUMERIC` arithmetic—never floating-point math.
- **Built for real-world Ethiopian workflows**: Supports `ETB` formatting, Ethiopian payment SMS parsing (Telebirr, CBE, Awash, Amole, Chapa, COOP), English/Amharic switching, and offline sales capture when connectivity drops.

---

## Key Features
 
### 1. Executive Dashboard & Bilingual UI
- **Focused Hero Overview & Animated KPIs**: Highlights live Telebirr/bank SMS balance, Cash & Bank position, Purchases Value, Sales Revenue, Net Profit, Active Products, and Low-Stock alerts with smooth entrance and press animations.
- **English & Amharic Support**: Defaults to English and switches cleanly to Amharic (`አማርኛ`) from Settings, with plain-language error messages for network, auth, and server issues.

### 2. Products, Categories & Ledger-Backed Inventory
- Nested product categories, multi-unit support (`piece`, `kg`, `g`, `l`, `ml`, `box`, `packet`, `carton`), SKU/barcode fields, and archival without losing audit history.
- Immutable `inventory_movements` ledger (`opening_stock`, `stock_in`, `stock_out`, `adjustment_in`, `adjustment_out`) preventing silent stock tampering or negative stock drift.

### 3. Customers, Suppliers, Sales & Purchases
- Backend-recalculated totals, discounts, and configurable tax rates with sequential `INV-` / `PUR-` document numbers.
- Full cash, credit, and multi-installment partial payments with automatic outstanding receivable/payable tracking and safe cancellation/stock reversal workflows.

### 4. Double-Entry Accounting & Analytics
- Per-business Chart of Accounts, balanced immutable Journal Entries, Financial Periods, Weighted Average Cost (WAC) COGS, Trial Balance, Profit & Loss, and Cash Flow reports.

### 5. Grounded AI Business Assistant & Action Proposals
- Provider-independent backend adapter supporting **Google Gemini**, **OpenAI-compatible APIs**, or **Mock** mode.
- Read-only RBAC-scoped business data tools (revenue, profit, cash flow, receivables, payables, low stock) plus a human-in-the-loop **Action Proposal** flow (`stock_adjustment`, `expense_draft`, `purchase_draft`) that only executes after explicit user confirmation.

### 6. Telebirr & Bank SMS Intelligence + Integrations
- **Provider-Aware Ethiopian Parser**: Extracts sender/recipient, transaction reference, fees/VAT, net inflows vs. outflows, and current account balances from **CBE** and **Telebirr** (plus Awash, Amole, Chapa, COOP) while filtering out OTP noise.
- **Opt-In Android Sync & Manual Workflows**: Supports Android background/inbox sync (`READ_SMS` / `RECEIVE_SMS` with user consent and 1-day default window) as well as manual paste, share-sheet, CSV import, and HMAC-verified provider webhooks—never modifying accounting records without user confirmation.

### 7. Offline Support, Notifications & Production Hardening
- Local SQLite persistence (`sqflite`) for cached product catalogs, offline draft/queued sales with idempotency keys, FIFO sync replay, and conflict preservation.
- Persisted notifications with per-category user preferences, standalone monitoring worker (`app.workers.monitor_worker`), `pg_dump` backup/restore utility, security headers, upload size limits, and per-IP rate limiting.

---

## Tech Stack

| Layer | Technologies |
| --- | --- |
| **Mobile App** | Flutter (Dart), Riverpod, GoRouter, Dio, Supabase Auth (`supabase_flutter`), `sqflite`, `decimal` |
| **Backend API** | Python, FastAPI, Uvicorn, SQLAlchemy 2.x, Alembic (`0001`–`0015`), Pydantic v2, PyJWT / JWKS |
| **Database & Auth** | PostgreSQL (Supabase), Supabase Auth, Row-Level/Tenant isolation & append-only `audit_logs` |
| **AI & Security** | Google Gemini / OpenAI adapter abstraction, `cryptography` (Fernet secrets), rate limiting |
| **Deployment** | Docker (`backend/Dockerfile`), Render (`render.yaml`), Android Release APK |

---

## Repository Structure

```text
BizLedger/
├── backend/                 # FastAPI API, SQLAlchemy models, services, Alembic migrations (0001-0015), tests
├── mobile/                  # Flutter Android-first application (features/, core/, app/, test/)
├── docs/                    # Architecture, DB design, API reference, security, deployment & phase audits
├── render.yaml              # Render deployment blueprint for backend service
├── README.md                # Project overview and quick start
├── CONTRIBUTING.md          # Contribution workflow, coding standards, and test requirements
└── LICENSE                  # MIT License
```

---

## Getting Started

### Option 1: Install or Build the Android APK

If you are building the Android APK locally (pointing to your backend and Supabase project via `mobile/env.json`):

```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
Copy-Item env.example.json env.json
# Edit env.json with your API_BASE_URL, SUPABASE_URL, and SUPABASE_ANON_KEY
flutter pub get
flutter build apk --release --dart-define-from-file=env.json
```

The compiled APK is output to `mobile/build/app/outputs/flutter-apk/app-release.apk`.

### Option 2: Run the Backend Locally (Windows PowerShell)

```powershell
Set-Location d:\projects\gashw\BizLedger\backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
# Edit .env with your DATABASE_URL, SUPABASE_URL, SUPABASE_ANON_KEY, and optional AI_API_KEY
.\.venv\Scripts\alembic.exe upgrade head
.\.venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000
```

Health check endpoints:
- `GET /health`
- `GET /api/v1/health`

### Option 3: Run the Flutter App in Development (Windows PowerShell)

```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
Copy-Item env.example.json env.json
flutter pub get
flutter run --dart-define-from-file=env.json
```

---

## Running Tests & Static Checks

### Backend (`pytest`)

```powershell
Set-Location d:\projects\gashw\BizLedger\backend
.\.venv\Scripts\pytest.exe -v
```

### Mobile (`dart analyze` & `flutter test`)

```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
dart analyze
flutter test
```

---

## Documentation

Detailed design, API, and operations docs live in [`docs/`](docs/):

- [System Architecture](docs/system-architecture.md) & [Database Architecture](docs/database-architecture.md)
- [API Documentation](docs/api-documentation.md) & [Security Guide](docs/security-guide.md)
- [Environment Variables](docs/environment-variables.md) & [Development Setup](docs/development-setup.md)
- [Deployment Guide](docs/deployment-guide.md) & [Backup & Recovery](docs/backup-and-recovery.md)
- [Offline Sync Architecture](docs/offline-sync-architecture.md) & [Production Readiness Report](docs/production-readiness-report.md)

---

## Contributing

Contributions, bug reports, and improvements are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## License

This project is licensed under the **MIT License** — see [LICENSE](LICENSE) for details.
