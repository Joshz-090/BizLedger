# BizLedger Security & Privacy Guide

## 1. Authentication & Token Verification
- **Identity Provider**: Supabase Auth manages credential storage, password resets, and JWT issuance.
- **Backend Verification**: FastAPI verifies Bearer JWTs via `SUPABASE_JWKS_URL` (JWKS asymmetric public keys with caching) or `SUPABASE_JWT_SECRET` (HS256 when configured). User identity always comes from the verified token `sub` claim mapped to `users.auth_user_id`.
- **Client Token Storage**: Flutter stores session tokens and active `business_id` in `FlutterSecureStorage`, never plain `SharedPreferences`.
- **No Client Secrets**: `SUPABASE_SERVICE_ROLE_KEY`, `DATABASE_URL`, `AI_API_KEY`, `APP_SECRET_KEY`, and `INTEGRATION_ENCRYPTION_KEY` exist solely on the backend.

## 2. Multi-Tenant Isolation & RBAC
- Every business-owned table carries `business_id` (`ON DELETE RESTRICT`) and composite foreign keys (`(business_id, id)`) where child rows reference parent entities so cross-tenant links fail at the database level.
- Protected endpoints depend on `require_permission("<perm>")`, which validates active user status, active `BusinessMembership`, and role-granted permission in PostgreSQL before any query executes.
- PostgreSQL Row Level Security (`tenant_isolation_policy` using `public.is_business_member(business_id)`) is applied across business-owned tables (`0001` through `0011`).

## 3. Financial & Inventory Integrity
- Monetary amounts are stored as `NUMERIC(14, 2)` and quantities as `NUMERIC(14, 3)` using Python `Decimal` / Dart `Decimal` (no IEEE-754 floats).
- Inventory ledger rows (`inventory_movements`) and posted `journal_entries` are protected against silent tampering via database triggers and reversal workflows.
- Payments, inventory adjustments, sales, transfers, and offline queued sales enforce idempotency keys (`idempotency_key`).

## 4. HTTP Hardening & Rate Limiting (`Phase 8`)
- `security_middleware.py` applies response headers when `ENABLE_SECURITY_HEADERS=true`:
  - `X-Content-Type-Options: nosniff`
  - `X-Frame-Options: DENY`
  - `Referrer-Policy: no-referrer`
  - `Permissions-Policy: geolocation=(), microphone=(), camera=()`
  - `Cache-Control: no-store` on `/api/*` endpoints
- Global per-IP sliding-window rate limiter (`API_RATE_LIMIT_PER_MINUTE`, default `120`) returns HTTP `429 RATE_LIMIT_EXCEEDED` with `Retry-After`.
- Request body uploads exceeding `MAX_UPLOAD_BYTES` (default `2,097,152` bytes / 2 MB) are rejected cleanly before parsing.
- Structured JSON logs (`core/logging.py`) redact sensitive secret keys and headers.

## 5. SMS & Integration Privacy (`Phase 7`)
- **No Play-Restricted `READ_SMS` Permission**: `AndroidManifest.xml` requests only `INTERNET`; SMS processing uses explicit opt-in input methods (`manual_paste`, `share_sheet`, `csv_import`, `provider_webhook`).
- **Local OTP Filter & Retention**: OTP/verification messages are filtered locally before storage/parsing; raw message texts are purgeable via `SmsIntelligenceService.purge_expired(...)` / `monitor_worker.py`.
- **Credential Encryption & Webhooks**: Integration provider credentials are encrypted with Fernet (`INTEGRATION_ENCRYPTION_KEY`, or SHA-256 derived from `APP_SECRET_KEY` when unset) and never returned in plaintext via API responses. Webhooks verify `X-BizLedger-Signature` HMAC-SHA256 signatures using constant-time comparison (`hmac.compare_digest`).
