# BizLedger System Architecture (Phases 1–8)

BizLedger is a multi-tenant, AI-ready, offline-capable business & financial management platform built initially for Ethiopian SMEs (default currency `ETB`, default country `Ethiopia`, default timezone `Africa/Addis_Ababa`).

## 1. High-Level Architecture Diagram

```mermaid
flowchart LR
    subgraph Mobile["Flutter Android-First Client (Riverpod + GoRouter)"]
        UI["Screens & Workflows\n(POS, Purchases, Finance, AI, SMS, Notifications)"]
        SyncCtrl["OfflineSyncController"]
        LocalDB["OfflineStore\n(sqflite SQLite on Android/iOS)"]
        SecStore["FlutterSecureStorage\n(JWT & Active Business ID)"]
        UI --> SyncCtrl --> LocalDB
        UI --> SecStore
    end

    subgraph Cloud["Backend & Managed Data Plane"]
        API["FastAPI Backend (/api/v1)\nSecurityHeaders + RateLimiter + Monitoring"]
        Services["Domain Services\n(Inventory, Sales, Purchases, Accounting, Analytics, AI, SMS, Notifications)"]
        Worker["Monitor Worker CLI / Cron\n(python -m app.workers.monitor_worker --once)"]
        BackupCLI["Backup Utility\n(pg_dump / SHA-256 Snapshots)"]
        PG["Supabase PostgreSQL\n(Migrations 0001..0012 + RLS)"]
        SupaAuth["Supabase Auth (JWKS / JWT)"]
        AIProv["AI Provider Adapter\n(Gemini / OpenAI / Mock)"]
        Webhooks["External Providers\n(Telebirr / CBE / Chapa HMAC Webhooks)"]

        API --> Services --> PG
        Worker --> Services
        BackupCLI --> PG
        API -. JWT Verify .-> SupaAuth
        Services -. Read-Only Tools .-> AIProv
        Webhooks -. Signed Events .-> API
    end

    UI -- "HTTPS JSON / SSE" --> API
    SyncCtrl -- "Idempotent Replay" --> API
```

## 2. Backend Layers (`backend/app/`)
- **`core/`**: `config.py` (Pydantic `Settings`), `logging.py` (JSON + secret redaction), `monitoring.py` (runtime counters), `security_middleware.py` (HTTP hardening headers & sliding-window rate limiter), `exceptions.py`.
- **`api/v1/routes/`**: Thin HTTP boundary (`auth`, `businesses`, `categories`, `products`, `inventory`, `customers`, `suppliers`, `sales`, `purchases`, `finance`, `accounting`, `analytics`, `ai`, `integrations`, `notifications`, `health`). Zero domain math inside routes.
- **`permissions/`**: DB-backed roles (`owner`, `manager`, `inventory_manager`, `cashier`, `accountant` extensions) and `require_permission(...)` dependencies verifying active business membership.
- **`services/`**: Transactional services using SQLAlchemy 2.x with `SELECT ... FOR UPDATE` locks, `Decimal` arithmetic, balanced double-entry journal posting, deterministic Ethiopian SMS parsing, Fernet secret encryption, notification deduplication, and SHA-256 snapshot verification.
- **`workers/`**: Standalone `monitor_worker.py` running alert scans across active businesses and purging expired SMS raw candidate payloads.

## 3. Mobile Client Layers (`mobile/lib/`)
- **`app/`**: `AppConfig` (`--dart-define` / `env.json`), `AppTheme` (light & dark Material 3), `appRouterProvider` (`GoRouter` with auth & active-business route guards).
- **`core/`**: `ApiClient` (Dio + Bearer injection + 401 handler), `SecureStorageService`, `OfflineStore` (`sqflite` on Android/iOS, `InMemoryOfflineStore` fallback for desktop/tests), `Formatters`, reusable state views.
- **`features/`**: Feature-sliced modules (`authentication`, `businesses`, `categories`, `products`, `inventory`, `customers`, `suppliers`, `sales`, `purchases`, `finance`, `analytics`, `ai`, `integrations`, `notifications`, `offline`).

## 4. Phase 6 Agentic AI Execution Safety Gate
- **No Unattended Writes**: During chat (`ai:use` + `ai:propose`), `propose_business_action` stages pending `AIActionProposal` records (`stock_adjustment`, `expense_draft`, `purchase_draft`) with impact previews and triggers `approval_request` notifications.
- **Double-Permission Human Approval**: Execution happens only when an authorized user (`ai:approve` + underlying domain write permission `inventory:adjust` / `expense:write` / `purchase:write`) explicitly invokes `POST /ai/proposals/{id}/approve`, delegating atomically to domain services and recording immutable `AIExecutionHistory` & `AuditLog`.
