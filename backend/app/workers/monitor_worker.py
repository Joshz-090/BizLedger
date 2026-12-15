"""Phase 8 standalone background worker for alert evaluation and expired SMS candidate cleanup."""

import argparse
import logging

from sqlalchemy import select

from app.core.config import get_settings
from app.core.logging import configure_logging
from app.database.session import get_session_factory
from app.models.business import Business
from app.services.notification_service import NotificationService
from app.services.sms_intelligence_service import SmsIntelligenceService

logger = logging.getLogger("bizledger.worker")


def run_monitoring_cycle() -> dict[str, int]:
    """Scan all active businesses for alerts and enforce SMS retention cleanup."""
    factory = get_session_factory()
    businesses_scanned = 0
    notifications_created = 0
    expired_purged = 0

    with factory() as db:
        businesses = list(
            db.scalars(select(Business).where(Business.is_active.is_(True))).all()
        )
        for biz in businesses:
            businesses_scanned += 1
            notifications_created += NotificationService.evaluate_business_alerts(
                db, business=biz
            )
            expired_purged += SmsIntelligenceService.purge_expired(db, biz.id)

    summary = {
        "businesses_scanned": businesses_scanned,
        "notifications_created": notifications_created,
        "expired_sms_purged": expired_purged,
    }
    logger.info("Monitoring cycle completed", extra={"extra_fields": summary})
    return summary


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="BizLedger monitoring worker")
    parser.add_argument("--once", action="store_true", help="Run a single monitoring cycle")
    args = parser.parse_args()
    cfg = get_settings()
    configure_logging(level=cfg.log_level, log_format=cfg.log_format)
    run_monitoring_cycle()
