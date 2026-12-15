# BizLedger Backup, Integrity & Recovery Runbook

## 1. Backup Layers
1. **Supabase Managed PostgreSQL Backups**: Production databases on Supabase rely on Supabase automated daily snapshots / Point-in-Time Recovery (depending on plan tier) for full cluster recovery.
2. **PostgreSQL Custom Dump (`pg_dump`)**: Full logical backup using `backend/scripts/backup_and_restore.py --mode pg_dump`. Requires PostgreSQL client tools (`pg_dump`) on `PATH`.
3. **Tenant Logical Snapshot (`BackupService`)**: Per-business JSON snapshot (`create_business_snapshot`) capturing business profile, categories, products, customers, suppliers, sales, purchases, financial accounts, chart of accounts, and journal entry counts, paired with a `.sha256` checksum sidecar file. Works in Python without requiring native `pg_dump` binaries.

## 2. Running Backups (Windows PowerShell)

```powershell
Set-Location d:\projects\gashw\BizLedger\backend

# Option A: Full PostgreSQL custom archive (requires pg_dump on PATH)
.\.venv\Scripts\python.exe -m scripts.backup_and_restore --mode pg_dump

# Option B: Tenant logical snapshot + automatic retention pruning
.\.venv\Scripts\python.exe -m scripts.backup_and_restore --mode snapshot --business-id <BUSINESS_UUID>

# Option C: Verify snapshot integrity against .sha256 checksum
.\.venv\Scripts\python.exe -m scripts.backup_and_restore --mode verify --file backups\snapshot_<id>_<ts>.json
```

## 3. Integrity Verification & Retention
- Every snapshot writes `<name>.json` and `<name>.json.sha256`.
- `BackupService.verify_snapshot_integrity(path)` recomputes SHA-256 and raises `ValueError` on mismatch or missing sidecar (verified by `test_notifications_dedup_preferences_backup_restore_and_end_to_end_workflow` in `backend/tests/test_phase8_production_readiness.py`).
- `BackupService.prune_old_backups(output_dir, retention_days)` deletes snapshot/checksum pairs older than `BACKUP_RETENTION_DAYS` (default `30`).

## 4. Restore Procedure (`pg_dump` Archive)
1. Provision or target an empty PostgreSQL database (**never overwrite production directly without testing first**).
2. Run `pg_restore --no-owner --clean --if-exists --dbname="$TARGET_DATABASE_URL" backups/bizledger_pg_<timestamp>.dump`.
3. Verify Alembic revision matches head: `.\.venv\Scripts\alembic.exe current`.
4. Verify API readiness: `GET /api/v1/health/db` returns `{"database": "connected"}`.
