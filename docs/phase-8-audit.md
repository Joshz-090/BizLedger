# Phase 8 Project Audit — Production Readiness, Offline Support & Expansion

**Audit Date**: 2026-12-15  
**Target Codebase**: `d:\projects\gashw\BizLedger`

## 1. Architecture & Readiness Findings

| Area | Current State | Gaps to Address in Phase 8 |
| :--- | :--- | :--- |
| **Security & API** | Supabase JWKS/HS256 auth, strict RBAC, composite tenant FKs, Postgres RLS (`0001`–`0009`), log secret redaction | Missing HTTP security headers middleware, global per-IP/per-user API rate limiter, request metrics/monitoring endpoint, and upload size/content guards |
| **Performance & DB** | `NUMERIC(14,2)` precision, row locking (`SELECT ... FOR UPDATE`), connection pool settings (`pool_pre_ping=True`) | Add composite query indexes for hot filtering (`sales`, `purchases`, `expense_records`, `notifications`), add slow-query/error-rate health telemetry |
| **Backup & Recovery** | Hosted on Supabase PostgreSQL; Alembic schema versioned | Need automated backup script (`pg_dump` / JSON logical snapshot fallback when CLI missing), integrity checksum verification, restore test suite, and DR runbook |
| **Offline Mode (Flutter)** | Online-first `Dio` + `FutureProvider`; `FlutterSecureStorage` for auth/business ID | Need local SQLite database (`sqflite` or local persistent DB), cached products/categories, local draft sale creation, pending-operation queue, replay sync & conflict resolution UI |
| **Notifications** | None | Need persisted `notifications` & `notification_preferences`, automatic low-stock / overdue AR/AP / sync-failure / approval-hook alerts without duplicates |
| **Background Workers** | None (Phase 6 not implemented) | Add in-app/CLI periodic job runner for overdue debt/low-stock/notification generation & backup verification, plus clear documentation that Phase 6 AI action proposals remain unimplemented |
| **Deployment** | Local `uvicorn` + Android debug build; `AndroidManifest.xml` minimal | Add backend `Dockerfile`, production startup scripts, Android release version/signing documentation & environment checklist |

## 2. Explicit Scope & Gap Transparency
- **Phase 6 Absence**: Autonomous AI task execution & `ai_action_proposals` (Phase 6) were not implemented in this codebase prior to Phase 7/8. Notification categories include an extensible `agent_task` / `approval_request` hook, and `known-limitations.md` documents Phase 6 as remaining unimplemented.
