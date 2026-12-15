"""CLI utility for PostgreSQL pg_dump backups, tenant snapshots, integrity checks, and retention pruning."""

import argparse
from datetime import datetime, timezone
import os
from pathlib import Path
import shutil
import subprocess
import uuid

from app.core.config import get_settings
from app.database.session import get_session_factory
from app.services.backup_service import BackupService


def run_pg_dump(database_url: str, output_dir: str) -> str:
    pg_dump_bin = shutil.which("pg_dump")
    if not pg_dump_bin:
        raise RuntimeError(
            "pg_dump executable not found on PATH; use --mode snapshot or install PostgreSQL client tools."
        )
    # Strip SQLAlchemy driver prefix (+psycopg) for libpq pg_dump CLI
    libpq_url = database_url.replace("postgresql+psycopg://", "postgresql://", 1)
    out_path = Path(output_dir)
    out_path.mkdir(parents=True, exist_ok=True)
    ts = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    dump_file = out_path / f"bizledger_pg_{ts}.dump"
    cmd = [pg_dump_bin, "--format=custom", "--no-owner", "--file", str(dump_file), libpq_url]
    subprocess.run(cmd, check=True, env={**os.environ})
    return str(dump_file)


def main() -> None:
    parser = argparse.ArgumentParser(description="BizLedger Backup & Verification Utility")
    parser.add_argument("--mode", choices=("pg_dump", "snapshot", "verify"), required=True)
    parser.add_argument("--business-id", default=None)
    parser.add_argument("--file", default=None)
    args = parser.parse_args()

    cfg = get_settings()
    if args.mode == "pg_dump":
        out = run_pg_dump(cfg.database_url, cfg.backup_dir)
        print(f"Created pg_dump archive: {out}")
    elif args.mode == "snapshot":
        if not args.business_id:
            raise SystemExit("--business-id is required for snapshot mode")
        with get_session_factory()() as db:
            res = BackupService.create_business_snapshot(
                db, business_id=uuid.UUID(args.business_id), output_dir=cfg.backup_dir
            )
            BackupService.prune_old_backups(
                cfg.backup_dir, retention_days=cfg.backup_retention_days
            )
            print(res)
    elif args.mode == "verify":
        if not args.file:
            raise SystemExit("--file is required for verify mode")
        payload = BackupService.verify_snapshot_integrity(args.file)
        print(
            f"Integrity verified: business={payload['business']['name']} schema={payload['schema_version']}"
        )


if __name__ == "__main__":
    main()
