# BizLedger Deployment Guide

## 1. Deployment Artifacts Included
- `backend/Dockerfile` — Python 3.13 slim image running `alembic upgrade head && uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}`.
- `backend/.dockerignore` — Excludes `.env`, `.venv`, `__pycache__`, tests, and local backups from image builds.
- `backend/Procfile` — Process declaration for Heroku/Railway/Render-style web + worker dynos (`web` + `worker`).
- `render.yaml` — Multi-service Render blueprint for `bizledger-api` (web service with `/health` check) and `bizledger-monitor-worker` (cron every 6 hours running `python -m app.workers.monitor_worker --once`).

## 2. Backend Production Checklist
1. Provision Supabase PostgreSQL + Supabase Auth and run `.\.venv\Scripts\alembic.exe upgrade head` (or let container startup run `alembic upgrade head`).
2. Configure environment variables (`APP_ENV=production`, strong `APP_SECRET_KEY`, `INTEGRATION_ENCRYPTION_KEY`, `DATABASE_URL` with `?sslmode=require`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, explicit `CORS_ORIGINS`, `AI_PROVIDER` / `AI_API_KEY` on backend only).
3. Schedule periodic execution of `python -m app.workers.monitor_worker --once` (via `render.yaml` cron or platform scheduler) to scan low-stock / overdue AR / AP alerts and enforce SMS retention purges.
4. Monitor `GET /api/v1/health/db` (readiness) and authenticated `GET /api/v1/health/metrics` (error rates & slow requests).

## 3. Android Release Build Checklist (`mobile/`)
- AndroidManifest (`mobile/android/app/src/main/AndroidManifest.xml`) declares minimal permissions (`INTERNET` only).
- **Important Signing Note**: `mobile/android/app/build.gradle.kts` currently references `signingConfigs.getByName("debug")` in `buildTypes.release` so local release builds work out of the box without committing private keystores. Before publishing to an app store or distributing signed production APKs, generate a JKS keystore, configure `android/key.properties` (excluded from Git), and wire release signing in `build.gradle.kts`.
- Pass production endpoint & Supabase public publishable key via `--dart-define-from-file=env.prod.json` (never include `SUPABASE_SERVICE_ROLE_KEY`, `AI_API_KEY`, or database URLs).

```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
flutter build apk --release --dart-define-from-file=env.prod.json
```

## 4. Free-Tier Compatibility Notes
- **Supabase Free Tier**: Covers Postgres + Auth; note project auto-pausing on prolonged inactivity and snapshot limits.
- **Render / Cloud Free Web Tier**: Supported by `render.yaml` + `Dockerfile`; expect cold-start latency on idle free instances.
- **Gemini Free Tier / Mock Mode**: `AI_PROVIDER=gemini` respects daily token limits per business (`AI_DAILY_TOKEN_LIMIT_PER_BUSINESS`); `AI_PROVIDER=mock` operates at zero external AI cost for verification/offline demos.
