# BizLedger Windows Development Setup (PowerShell)

## 1. Check Toolchain Versions

```powershell
flutter --version
dart --version
python --version
git --version
```

---

## 2. Backend Setup (FastAPI + SQLAlchemy + Alembic)

```powershell
Set-Location d:\projects\gashw\BizLedger\backend

# 1. Create and activate Python virtual environment
python -m venv .venv
.\.venv\Scripts\Activate.ps1

# 2. Install dependencies
python -m pip install --upgrade pip
pip install -r requirements.txt

# 3. Configure environment variables
Copy-Item .env.example .env
# Edit .env with your Supabase URL, keys, and Session Pooler DATABASE_URL
```

### Supabase Connection String (Windows IPv4)
Supabase direct DB hosts (`db.<ref>.supabase.co`) often require IPv6. On Windows networks without IPv6, use the **Session Pooler** URI from **Supabase Dashboard → Connect → Session Pooler**:
```text
postgresql+psycopg://postgres.<project-ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres?sslmode=require
```

### Run Migrations & Start API Server

```powershell
Set-Location d:\projects\gashw\BizLedger\backend

# Apply migrations
.\.venv\Scripts\alembic.exe upgrade head

# Run backend tests
.\.venv\Scripts\pytest.exe -v

# Start FastAPI
.\.venv\Scripts\uvicorn.exe app.main:app --reload --host 0.0.0.0 --port 8000
```

Verify health endpoints:
- `GET http://127.0.0.1:8000/health`
- `GET http://127.0.0.1:8000/api/v1/health`
- `GET http://127.0.0.1:8000/api/v1/health/db`

---

## 3. Flutter Setup (Android-First + Windows)

```powershell
Set-Location d:\projects\gashw\BizLedger\mobile

# 1. Install Dart/Flutter dependencies
flutter pub get

# 2. Create mobile env.json (NEVER place database URLs or secret keys here)
Copy-Item env.example.json env.json
```

### Run on Physical Android Device over USB

```powershell
# Forward phone localhost:8000 to PC localhost:8000
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8000 tcp:8000

# Run app on connected device
Set-Location d:\projects\gashw\BizLedger\mobile
flutter run --dart-define-from-file=env.json
```

### Run on Windows Desktop or Chrome
```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
flutter run -d windows --dart-define-from-file=env.json
# or Chrome:
flutter run -d chrome --web-port=8080 --dart-define-from-file=env.json
```

### Analyze & Run Flutter Tests
```powershell
Set-Location d:\projects\gashw\BizLedger\mobile
flutter analyze
flutter test
```
