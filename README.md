# BizLedger — Phase 1 Foundation

BizLedger is a multi-tenant, AI-ready, offline-capable business & inventory management platform targeting Ethiopian SMEs (default currency: `ETB`).

## Repository Layout

- `backend/` — FastAPI + SQLAlchemy 2.x + Alembic + Pydantic v2 + PostgreSQL (Supabase)
- `mobile/` — Android-first Flutter application (Riverpod, GoRouter, Dio, Supabase Auth)
- `docs/` — Architecture blueprint & future AI/offline integration notes ([architecture.md](docs/architecture.md))

---

## 1. Supabase Free-Tier Setup

1. Create a free project at Supabase.
2. Under **Project Settings → API / Data API**:
   - Copy the **Project URL** (`https://<project-ref>.supabase.co`).
   - Copy the **anon / publishable key** (safe for Flutter & backend).
   - Keep the **service_role key** strictly on the backend (never place it in `mobile/`).
3. Under **Project Settings → Database → Connection String**:
   - On Windows, prefer the **Session Pooler** URI (`port 5432`, IPv4-compatible):
     ```text
     postgresql+psycopg://postgres.<project-ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres?sslmode=require
     ```

---

## 2. Running the Backend Locally on Windows (PowerShell)

```powershell
Set-Location d:\projects\gashw\BizLedger\backend

# 1. Create and activate venv (if not already initialized)
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt

# 2. Configure environment variables
Copy-Item .env.example .env
# Edit .env with your Supabase URL, DATABASE_URL, and CORS origins

# 3. Apply database migrations (creates tables, seeds roles/permissions, enables RLS)
.\.venv\Scripts\alembic.exe upgrade head

# 4. Run the FastAPI server
.\.venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000
```

Verify health:
- Liveness: `http://127.0.0.1:8000/api/v1/health`
- Database readiness: `http://127.0.0.1:8000/api/v1/health/db`
- OpenAPI docs: `http://127.0.0.1:8000/docs`

Run backend tests:
```powershell
Set-Location d:\projects\gashw\BizLedger\backend
.\.venv\Scripts\pytest.exe -v
```

---

## 3. Running the Flutter App Locally on Windows (PowerShell)

1. Accept Android SDK licenses once if not already done:
   ```powershell
   flutter doctor --android-licenses
   ```
2. Copy `mobile/env.example.json` to `mobile/env.json` and fill in:
   - `API_BASE_URL`:
     - Android Emulator: `http://10.0.2.2:8000/api/v1`
     - Windows Desktop / Chrome: `http://127.0.0.1:8000/api/v1`
   - `SUPABASE_URL`: your Supabase Project URL
   - `SUPABASE_ANON_KEY`: your Supabase anon/publishable key
3. Run the app:
   ```powershell
   Set-Location d:\projects\gashw\BizLedger\mobile
   flutter pub get
   flutter run --dart-define-from-file=env.json
   ```

Run Flutter static analysis and tests:
```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
flutter analyze
flutter test
```
