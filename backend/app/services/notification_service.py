"""Phase 8 Notification service: permission-filtered alerts, deduplication, and preferences."""

from datetime import datetime, timezone
from decimal import Decimal
import uuid

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.exceptions import AuthorizationError, NotFoundError
from app.database.base import utc_now
from app.models.business import Business
from app.models.catalog import Product
from app.models.integrations import IntegrationSyncLog
from app.models.notifications import Notification, NotificationPreference
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.notifications import (
    NotificationPreferenceResponse,
    NotificationPreferenceUpdateRequest,
    NotificationResponse,
)
from app.services.finance_service import FinanceService

ALL_NOTIFICATION_CATEGORIES: tuple[str, ...] = (
    "low_stock",
    "payment_received",
    "customer_debt",
    "supplier_payable",
    "sales_summary",
    "agent_task",
    "approval_request",
    "sync_failure",
    "system_alert",
)


def _allowed_categories(ctx: BusinessContext) -> set[str]:
    allowed = {"sync_failure", "system_alert"}
    p = ctx.permissions
    if "inventory:read" in p:
        allowed.add("low_stock")
    if "sale:read" in p or "finance:read" in p:
        allowed.add("payment_received")
    if "finance:read" in p and "customer:read" in p:
        allowed.add("customer_debt")
    if "finance:read" in p and "supplier:read" in p:
        allowed.add("supplier_payable")
    if "analytics:read" in p or "sale:read" in p:
        allowed.add("sales_summary")
    if "ai:read" in p:
        allowed.update({"agent_task", "approval_request"})
    return allowed


class NotificationService:
    """Manages business notifications, category preferences, and deduplicated alert generation."""

    @staticmethod
    def ensure_user_preferences(
        db: Session, *, business_id: uuid.UUID, user_id: uuid.UUID
    ) -> list[NotificationPreference]:
        existing = {
            r.category: r
            for r in db.scalars(
                select(NotificationPreference).where(
                    NotificationPreference.business_id == business_id,
                    NotificationPreference.user_id == user_id,
                )
            ).all()
        }
        changed = False
        for cat in ALL_NOTIFICATION_CATEGORIES:
            if cat not in existing:
                pref = NotificationPreference(
                    business_id=business_id,
                    user_id=user_id,
                    category=cat,
                    in_app_enabled=True,
                    email_enabled=False,
                    push_enabled=True,
                )
                db.add(pref)
                existing[cat] = pref
                changed = True
        if changed:
            db.flush()
        return [existing[c] for c in ALL_NOTIFICATION_CATEGORIES]

    @staticmethod
    def get_preferences(
        db: Session, *, context: BusinessContext, actor: User
    ) -> list[NotificationPreferenceResponse]:
        allowed = _allowed_categories(context)
        prefs = NotificationService.ensure_user_preferences(
            db, business_id=context.business.id, user_id=actor.id
        )
        db.commit()
        return [
            NotificationPreferenceResponse.model_validate(p)
            for p in prefs
            if p.category in allowed
        ]

    @staticmethod
    def update_preference(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        category: str,
        payload: NotificationPreferenceUpdateRequest,
    ) -> NotificationPreferenceResponse:
        if category not in ALL_NOTIFICATION_CATEGORIES:
            raise NotFoundError(f"Unknown notification category: {category}")
        if category not in _allowed_categories(context):
            raise AuthorizationError("Category not permitted for your role")
        NotificationService.ensure_user_preferences(
            db, business_id=context.business.id, user_id=actor.id
        )
        pref = db.scalar(
            select(NotificationPreference).where(
                NotificationPreference.business_id == context.business.id,
                NotificationPreference.user_id == actor.id,
                NotificationPreference.category == category,
            )
        )
        assert pref is not None
        if payload.in_app_enabled is not None:
            pref.in_app_enabled = payload.in_app_enabled
        if payload.email_enabled is not None:
            pref.email_enabled = payload.email_enabled
        if payload.push_enabled is not None:
            pref.push_enabled = payload.push_enabled
        db.commit()
        db.refresh(pref)
        return NotificationPreferenceResponse.model_validate(pref)

    @staticmethod
    def create_notification(
        db: Session,
        *,
        business_id: uuid.UUID,
        category: str,
        severity: str,
        title: str,
        message: str,
        user_id: uuid.UUID | None = None,
        dedup_key: str | None = None,
        target_type: str | None = None,
        target_id: str | None = None,
    ) -> Notification | None:
        """Insert a notification unless an entry with the same (business_id, dedup_key) already exists."""
        if dedup_key:
            existing = db.scalar(
                select(Notification).where(
                    Notification.business_id == business_id,
                    Notification.dedup_key == dedup_key,
                )
            )
            if existing is not None:
                return None

        row = Notification(
            business_id=business_id,
            user_id=user_id,
            category=category,
            severity=severity,
            title=title[:160],
            message=message,
            dedup_key=dedup_key[:160] if dedup_key else None,
            target_type=target_type,
            target_id=target_id,
            is_read=False,
        )
        db.add(row)
        db.flush()
        return row

    @staticmethod
    def evaluate_business_alerts(
        db: Session,
        *,
        business: Business,
        as_of: datetime | None = None,
    ) -> int:
        """Scan low stock, overdue AR/AP, and failed integrations, creating deduplicated alerts."""
        now = as_of or utc_now()
        day_str = now.astimezone(timezone.utc).date().isoformat()
        cur = business.default_currency
        created = 0

        # 1. Low stock & out of stock items
        low_products = list(
            db.scalars(
                select(Product)
                .where(
                    Product.business_id == business.id,
                    Product.is_archived.is_(False),
                    Product.current_stock <= Product.min_stock_threshold,
                )
                .limit(20)
            ).all()
        )
        for p in low_products:
            is_oos = p.current_stock <= Decimal("0")
            n = NotificationService.create_notification(
                db,
                business_id=business.id,
                category="low_stock",
                severity="critical" if is_oos else "warning",
                title=(
                    f"Out of stock: {p.name}"
                    if is_oos
                    else f"Low stock: {p.name}"
                ),
                message=f"Current stock is {p.current_stock} {p.unit} (minimum: {p.min_stock_threshold} {p.unit}).",
                dedup_key=f"low_stock:{p.id}:{day_str}",
                target_type="product",
                target_id=str(p.id),
            )
            if n is not None:
                created += 1

        # 2. Overdue Customer Receivables
        ar = FinanceService.get_receivables_aging(db, business)
        overdue_ar = (
            ar.totals.days_1_30
            + ar.totals.days_31_60
            + ar.totals.days_61_90
            + ar.totals.days_over_90
        )
        if overdue_ar > Decimal("0"):
            n = NotificationService.create_notification(
                db,
                business_id=business.id,
                category="customer_debt",
                severity="warning",
                title="Overdue customer receivables",
                message=f"{cur} {overdue_ar} in customer invoices is past due across {len(ar.partners)} account(s).",
                dedup_key=f"overdue_ar:{day_str}",
                target_type="receivables",
                target_id=str(business.id),
            )
            if n is not None:
                created += 1

        # 3. Overdue Supplier Payables
        ap = FinanceService.get_payables_aging(db, business)
        overdue_ap = (
            ap.totals.days_1_30
            + ap.totals.days_31_60
            + ap.totals.days_61_90
            + ap.totals.days_over_90
        )
        if overdue_ap > Decimal("0"):
            n = NotificationService.create_notification(
                db,
                business_id=business.id,
                category="supplier_payable",
                severity="warning",
                title="Overdue supplier payables",
                message=f"{cur} {overdue_ap} owed to suppliers requires scheduled payment.",
                dedup_key=f"overdue_ap:{day_str}",
                target_type="payables",
                target_id=str(business.id),
            )
            if n is not None:
                created += 1

        # 4. Failed integration sync logs today
        failed_logs = list(
            db.scalars(
                select(IntegrationSyncLog)
                .where(
                    IntegrationSyncLog.business_id == business.id,
                    IntegrationSyncLog.status == "failed",
                )
                .order_by(IntegrationSyncLog.created_at.desc())
                .limit(5)
            ).all()
        )
        for log in failed_logs:
            n = NotificationService.create_notification(
                db,
                business_id=business.id,
                category="sync_failure",
                severity="critical",
                title="Integration sync failure",
                message=log.message,
                dedup_key=f"int_fail:{log.id}",
                target_type="integration_sync_log",
                target_id=str(log.id),
            )
            if n is not None:
                created += 1

        db.commit()
        return created

    @staticmethod
    def list_notifications(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        unread_only: bool = False,
        limit: int = 50,
    ) -> list[NotificationResponse]:
        allowed = _allowed_categories(context)
        prefs = NotificationService.ensure_user_preferences(
            db, business_id=context.business.id, user_id=actor.id
        )
        enabled_cats = {
            p.category for p in prefs if p.in_app_enabled and p.category in allowed
        }
        if not enabled_cats:
            return []

        stmt = select(Notification).where(
            Notification.business_id == context.business.id,
            (Notification.user_id.is_(None)) | (Notification.user_id == actor.id),
            Notification.category.in_(enabled_cats),
        )
        if unread_only:
            stmt = stmt.where(Notification.is_read.is_(False))
        rows = list(
            db.scalars(
                stmt.order_by(Notification.created_at.desc()).limit(limit)
            ).all()
        )
        return [NotificationResponse.model_validate(r) for r in rows]

    @staticmethod
    def unread_count(
        db: Session, *, context: BusinessContext, actor: User
    ) -> int:
        allowed = _allowed_categories(context)
        return int(
            db.scalar(
                select(func.count(Notification.id)).where(
                    Notification.business_id == context.business.id,
                    (Notification.user_id.is_(None))
                    | (Notification.user_id == actor.id),
                    Notification.category.in_(allowed),
                    Notification.is_read.is_(False),
                )
            )
            or 0
        )

    @staticmethod
    def mark_read(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        notification_id: uuid.UUID,
    ) -> NotificationResponse:
        row = db.scalar(
            select(Notification).where(
                Notification.id == notification_id,
                Notification.business_id == context.business.id,
            )
        )
        if row is None or (row.user_id is not None and row.user_id != actor.id):
            raise NotFoundError("Notification not found")
        row.is_read = True
        row.read_at = utc_now()
        db.commit()
        db.refresh(row)
        return NotificationResponse.model_validate(row)

    @staticmethod
    def mark_all_read(
        db: Session, *, context: BusinessContext, actor: User
    ) -> int:
        allowed = _allowed_categories(context)
        rows = list(
            db.scalars(
                select(Notification).where(
                    Notification.business_id == context.business.id,
                    (Notification.user_id.is_(None))
                    | (Notification.user_id == actor.id),
                    Notification.category.in_(allowed),
                    Notification.is_read.is_(False),
                )
            ).all()
        )
        now = utc_now()
        for r in rows:
            r.is_read = True
            r.read_at = now
        db.commit()
        return len(rows)
