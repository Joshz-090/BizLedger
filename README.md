# BizLedger — Phases 1–8 Complete Platform

BizLedger is a multi-tenant, AI-ready, offline-capable business, inventory, and double-entry financial management platform targeting Ethiopian SMEs (default currency: `ETB`, default country: `Ethiopia`, default timezone: `Africa/Addis_Ababa`).

## Repository Layout

- `backend/` — FastAPI + SQLAlchemy 2.x + Alembic + Pydantic v2 + PostgreSQL (Supabase) + Monitoring Worker + Backup Utility + `Dockerfile`
- `mobile/` — Android-first Flutter application (Riverpod, GoRouter, Dio, Supabase Auth, `sqflite` offline store)
- `docs/` — Architecture, Database (`0001`–`0011`), API Reference, Security Guide, Deployment Guide, Backup & Recovery, Offline Sync, Testing Strategy, Environment Variables, Known Limitations, Production Readiness Report

---

## Implemented Capabilities

### Phase 1–5 Foundation
1. **Authentication & Multi-Business RBAC**: Supabase Auth + FastAPI JWKS/JWT verification, multi-business switching, invitations, membership roles, and append-only `audit_logs`.
2. **Products, Categories & Ledger-Backed Inventory**: Nested categories, unit conversions (`piece`, `kg`, `g`, `l`, `ml`, `box`, `packet`, `carton`), `NUMERIC(14,2)`/`NUMERIC(14,3)` exact `Decimal` precision, and row-locked immutable `inventory_movements`.
3. **Customers, Suppliers, Sales & Purchases**: Tax/discount recalculation on backend, sequential `INV-` / `PUR-` numbering, full/partial/credit/multi-payment tracking, idempotency, and stock reversals.
4. **Double-Entry Accounting & Analytics**: Chart of Accounts, immutable balanced Journal Entries, Financial Periods, WAC COGS, Profit & Loss, Cash Flow reconciliation, and KPI dashboards.
5. **Grounded AI Assistant & Agentic Action Proposals (Phases 5 & 6)**: Provider-independent adapter (Gemini, OpenAI-compatible, Mock) with 26 read-only RBAC business tools, prompt-injection defense, plus `ai_action_proposals` & `ai_execution_history` human-approval workflow (`stock_adjustment`, `expense_draft`, `purchase_draft`) calling existing transactional services safely.

### Phase 7: SMS Transaction Intelligence & Smart Integrations
- **Privacy-First SMS Processing**: No restricted Android `READ_SMS` permissions (`AndroidManifest.xml` keeps `INTERNET` only). Supports explicit opt-in `manual_paste`, `share_sheet`, `csv_import`, and HMAC-verified `provider_webhook`.
- **Deterministic Ethiopian Parser & Confirmation Gate**: Local OTP filtering, Telebirr/CBE/Amole/Awash/Chapa/COOP regex extraction, duplicate detection, invoice/order matching, and human confirmation before accounting impact.
- **Smart Integrations**: Fernet-encrypted secrets, sandbox/config testing, webhook signature verification, CSV import/export, and sync audit logs.

### Phase 8: Production Readiness, Offline Support & Expansion
- **API Hardening & Telemetry**: Security headers (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, `Cache-Control: no-store`), sliding-window per-IP rate limiting (`429`), upload size caps, and authenticated `/api/v1/health/metrics`.
- **Notifications & Monitoring Worker**: Deduplicated persisted `notifications`, per-category `notification_preferences`, RBAC category filtering, and standalone CLI/cron `python -m app.workers.monitor_worker --once`.
- **Backup & Recovery**: `backend/scripts/backup_and_restore.py` (`pg_dump`, SHA-256 verified tenant snapshots, integrity verification, retention pruning) and deployment files (`backend/Dockerfile`, `backend/Procfile`, `render.yaml`).
- **Offline Caching & Safe Sync (Flutter)**: `sqflite` SQLite local persistence (`InMemoryOfflineStore` on desktop/tests), cached products/categories snapshot, local draft & queued offline sales with client UUID idempotency keys, FIFO replay sync, and conflict preservation.

---

## Quick Start (Windows PowerShell)

### 1. Backend

```powershell
Set-Location d:\projects\gashw\BizLedger\backend
Copy-Item .env.example .env
.\.venv\Scripts\alembic.exe upgrade head
.\.venv\Scripts\pytest.exe -v
.\.venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000
```

### 2. Mobile

```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
Copy-Item env.example.json env.json
flutter analyze
flutter test
flutter run --dart-define-from-file=env.json
```

See [docs/production-readiness-report.md](docs/production-readiness-report.md), [docs/deployment-guide.md](docs/deployment-guide.md), and [docs/environment-variables.md](docs/environment-variables.md) for production setup and verification details.
