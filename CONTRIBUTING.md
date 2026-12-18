# Contributing to BizLedger

Thank you for helping improve **BizLedger**! This guide covers our local development workflow, engineering rules, and verification steps so changes stay clean, secure, and production-ready.

---

## 1. Prerequisites

- **Git**
- **Python 3.11+** (with `venv`)
- **Flutter SDK** (stable channel) + Android Studio / Android SDK for mobile builds
- **PostgreSQL** (or a development Supabase project) for running database migrations locally

---

## 2. Local Setup

### Backend (`backend/`)

```powershell
Set-Location backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
# Fill in DATABASE_URL, SUPABASE_URL, SUPABASE_ANON_KEY, etc.
.\.venv\Scripts\alembic.exe upgrade head
```

### Mobile (`mobile/`)

```powershell
Set-Location mobile
Copy-Item env.example.json env.json
# Fill in API_BASE_URL, SUPABASE_URL, and SUPABASE_ANON_KEY
flutter pub get
```

> **Windows PowerShell tip:** Use `;` instead of `&&` when chaining commands in PowerShell 5.1.

---

## 3. Development Workflow

1. Sync with `main` and create a descriptive branch:
   - Features: `feat/<short-name>`
   - Bug fixes: `fix/<short-name>`
   - Documentation: `docs/<short-name>`
2. Keep pull requests focused on one change or closely related module.
3. Update relevant documentation in `docs/` or `README.md` if you add endpoints, migrations, environment variables, or user-facing flows.
4. Ensure all automated checks pass before submitting your PR.

---

## 4. Engineering & Security Standards

Because BizLedger handles real business inventory, accounting ledgers, and payment records, please follow these non-negotiable rules:

1. **Financial Precision**: Always use `Decimal` (Python) / `Decimal` (`decimal` package in Dart) and PostgreSQL `NUMERIC` columns for currency, quantities, discounts, taxes, and balances. Never use floating-point arithmetic for money.
2. **Multi-Tenant Isolation & RBAC**: Every business-scoped query and mutation must enforce `business_id` membership and role/permission checks on the backend. Never trust client-supplied user IDs or frontend-calculated transaction totals.
3. **Immutable Audit & Ledgers**: Never silently mutate posted journal entries or historical `inventory_movements`; create compensating/reversal records through existing service methods.
4. **AI & SMS Safety**: Keep AI provider keys backend-only. Any AI action proposal or SMS-detected transaction that changes inventory or financial balances must require explicit human confirmation.
5. **Localization & Friendly Errors**: Add both English (`en`) and Amharic (`am`) strings in `mobile/lib/core/l10n/app_strings.dart` for new UI text, and route user-visible errors through `ErrorTranslator`.
6. **Secrets & Build Artifacts**: Never commit `.env`, `mobile/env.json`, signing keystores (`*.jks`, `key.properties`), database dumps, or `*.apk` files.

---

## 5. Required Verification Before PR

Run both backend and mobile checks from their respective directories:

```powershell
# Backend tests
Set-Location backend
.\.venv\Scripts\pytest.exe -v

# Mobile static analysis and widget/unit tests
Set-Location ..\mobile
dart analyze
flutter test
```

---

## 6. Reporting Issues & Proposing Features

When opening an issue, include:
- Clear steps to reproduce (or a concise description of the proposed enhancement)
- Affected component (`backend/`, `mobile/`, or `docs/`)
- Relevant logs or error messages (**redact any tokens, passwords, or API keys**)

By contributing to BizLedger, you agree that your contributions will be licensed under the [MIT License](LICENSE).
