# BizLedger Environment Variables Reference

## 1. Backend Variables (`backend/.env`, template in `backend/.env.example`)

| Variable | Required | Default / Purpose | Security Scope |
| :--- | :--- | :--- | :--- |
| `APP_NAME` | No | `BizLedger API` | Public |
| `APP_ENV` | Yes | `development` / `production` | Public |
| `APP_DEBUG` | No | `false` (set `false` in production) | Internal |
| `APP_SECRET_KEY` | Yes (Prod) | Backend signing / encryption fallback key | **Secret (Backend Only)** |
| `API_V1_PREFIX` | No | `/api/v1` | Public |
| `HOST` / `PORT` | No | `0.0.0.0` / `8000` | Internal |
| `CORS_ORIGINS` | Yes | Explicit allowed origins (JSON list or CSV) | Config |
| `LOG_LEVEL` / `LOG_FORMAT` | No | `INFO` / `json` | Config |
| `DATABASE_URL` | Yes | PostgreSQL SQLAlchemy URI (`?sslmode=require`) | **Secret (Backend Only)** |
| `TEST_DATABASE_URL` | No | Optional separate PostgreSQL DB for destructive tests | **Secret (Backend Only)** |
| `DB_POOL_SIZE` / `DB_MAX_OVERFLOW` | No | `5` / `10` | Config |
| `SUPABASE_URL` | Yes | Supabase project URL (`https://<ref>.supabase.co`) | Public |
| `SUPABASE_ANON_KEY` | Yes | Supabase publishable/anon key | Public |
| `SUPABASE_SERVICE_ROLE_KEY` | Optional | Reserved backend-only admin key | **Secret (Backend Only)** |
| `SUPABASE_JWKS_URL` / `SUPABASE_JWT_SECRET` | Yes | Token verification endpoint or HS256 secret | **JWT Secret Backend Only** |
| `SUPABASE_JWT_AUDIENCE` | No | `authenticated` | Config |
| `AI_PROVIDER` / `AI_MODEL` | No | `gemini` / `gemini-2.5-flash` (supports `openai`, `mock`, `disabled`) | Config |
| `AI_API_KEY` / `AI_BASE_URL` | Conditional | Provider API key / OpenAI-compatible URL | **Secret (Backend Only)** |
| `AI_DAILY_TOKEN_LIMIT_PER_BUSINESS` | No | `100000` | Quota |
| `AI_USER_RATE_LIMIT_PER_MINUTE` | No | `20` | Quota |
| `INTEGRATION_ENCRYPTION_KEY` | Recommended (Prod) | Dedicated Fernet key for encrypted integration secrets | **Secret (Backend Only)** |
| `API_RATE_LIMIT_PER_MINUTE` | No | `120` requests/min per client IP | Security |
| `MAX_UPLOAD_BYTES` | No | `2097152` (2 MB) | Security |
| `ENABLE_SECURITY_HEADERS` | No | `true` | Security |
| `BACKUP_DIR` / `BACKUP_RETENTION_DAYS` | No | `backups` / `30` | Operations |

## 2. Mobile Variables (`mobile/env.json`, template in `mobile/env.example.json`)
Passed at build/run time with `--dart-define-from-file=env.json`:
- `API_BASE_URL` — e.g. `http://127.0.0.1:8000/api/v1` (USB `adb reverse`) or production `https://.../api/v1`.
- `SUPABASE_URL` — Public project URL.
- `SUPABASE_ANON_KEY` — Public publishable/anon key.

**NEVER** place `DATABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `AI_API_KEY`, `APP_SECRET_KEY`, or `INTEGRATION_ENCRYPTION_KEY` in Flutter!
