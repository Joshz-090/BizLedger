"""Phase 8 Notifications & Preferences API routes."""

import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.common import ApiResponse
from app.schemas.notifications import (
    NotificationPreferenceResponse,
    NotificationPreferenceUpdateRequest,
    NotificationResponse,
    NotificationScanResponse,
    SyncFailureReportRequest,
)
from app.services.notification_service import NotificationService

router = APIRouter(
    prefix="/businesses/{business_id}/notifications", tags=["Notifications"]
)


@router.get("", response_model=ApiResponse[list[NotificationResponse]])
def list_notifications(
    unread_only: bool = Query(default=False),
    limit: int = Query(default=50, ge=1, le=200),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[list[NotificationResponse]]:
    return ApiResponse(
        data=NotificationService.list_notifications(
            db,
            context=context,
            actor=current_user,
            unread_only=unread_only,
            limit=limit,
        )
    )


@router.post("/scan", response_model=ApiResponse[NotificationScanResponse])
def scan_business_alerts(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[NotificationScanResponse]:
    created = NotificationService.evaluate_business_alerts(
        db, business=context.business
    )
    unread = NotificationService.unread_count(
        db, context=context, actor=current_user
    )
    return ApiResponse(
        data=NotificationScanResponse(created_count=created, total_unread=unread)
    )


@router.post("/sync-failure", response_model=ApiResponse[NotificationResponse | None])
def report_sync_failure(
    payload: SyncFailureReportRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[NotificationResponse | None]:
    row = NotificationService.create_notification(
        db,
        business_id=context.business.id,
        user_id=current_user.id,
        category="sync_failure",
        severity="warning",
        title=f"Offline sync issue: {payload.operation_summary}",
        message=payload.error_reason,
        target_type="offline_queue",
    )
    db.commit()
    return ApiResponse(
        data=NotificationResponse.model_validate(row) if row else None
    )


@router.patch("/{notification_id}/read", response_model=ApiResponse[NotificationResponse])
def mark_notification_read(
    notification_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[NotificationResponse]:
    return ApiResponse(
        data=NotificationService.mark_read(
            db,
            context=context,
            actor=current_user,
            notification_id=notification_id,
        )
    )


@router.post("/read-all", response_model=ApiResponse[dict[str, int]])
def mark_all_notifications_read(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[dict[str, int]]:
    count = NotificationService.mark_all_read(
        db, context=context, actor=current_user
    )
    return ApiResponse(data={"marked_read": count})


@router.get(
    "/preferences",
    response_model=ApiResponse[list[NotificationPreferenceResponse]],
)
def get_notification_preferences(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[list[NotificationPreferenceResponse]]:
    return ApiResponse(
        data=NotificationService.get_preferences(
            db, context=context, actor=current_user
        )
    )


@router.patch(
    "/preferences/{category}",
    response_model=ApiResponse[NotificationPreferenceResponse],
)
def update_notification_preference(
    category: str,
    payload: NotificationPreferenceUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[NotificationPreferenceResponse]:
    return ApiResponse(
        data=NotificationService.update_preference(
            db,
            context=context,
            actor=current_user,
            category=category,
            payload=payload,
        )
    )
