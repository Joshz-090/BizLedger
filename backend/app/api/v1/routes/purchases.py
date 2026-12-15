"""Purchases and supplier payment endpoints."""

from datetime import datetime
import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.core.exceptions import AuthorizationError
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.common import ApiResponse, PaginatedMeta, PaginatedResponse
from app.schemas.purchases import (
    PurchaseCancelRequest,
    PurchaseCreateRequest,
    PurchasePaymentCreateRequest,
    PurchasePaymentResponse,
    PurchaseResponse,
    PurchasesSummaryResponse,
    PurchaseStatusUpdateRequest,
)
from app.services.purchase_service import PurchaseService

router = APIRouter(prefix="/businesses/{business_id}/purchases", tags=["Purchases"])


@router.get("/summary", response_model=ApiResponse[PurchasesSummaryResponse])
def get_purchases_summary(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("purchase:read")),
) -> ApiResponse[PurchasesSummaryResponse]:
    """Return purchase dashboard metrics and recent purchases."""
    summary = PurchaseService.get_summary(db, context.business)
    return ApiResponse(data=summary)


@router.get("", response_model=PaginatedResponse[PurchaseResponse])
def list_purchases(
    search: str | None = Query(default=None, max_length=120),
    supplier_id: uuid.UUID | None = Query(default=None),
    purchase_status: str | None = Query(
        default=None,
        alias="status",
        pattern="^(draft|ordered|received|cancelled)$",
    ),
    payment_status: str | None = Query(
        default=None, pattern="^(unpaid|partial|paid|void)$"
    ),
    date_from: datetime | None = Query(default=None),
    date_to: datetime | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("purchase:read")),
) -> PaginatedResponse[PurchaseResponse]:
    """List and filter supplier purchases for the active business."""
    items, total = PurchaseService.list_purchases(
        db,
        context.business.id,
        search=search,
        supplier_id=supplier_id,
        status=purchase_status,
        payment_status=payment_status,
        date_from=date_from,
        date_to=date_to,
        limit=limit,
        offset=offset,
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )


@router.post(
    "",
    response_model=ApiResponse[PurchaseResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_purchase(
    payload: PurchaseCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("purchase:write")),
) -> ApiResponse[PurchaseResponse]:
    """Create a draft, ordered, or received purchase with backend totals."""
    if payload.initial_payment is not None and "purchase:payment" not in context.permissions:
        raise AuthorizationError(
            "Missing permission 'purchase:payment' to record payment"
        )

    created = PurchaseService.create_purchase(
        db,
        business=context.business,
        actor_user=current_user,
        payload=payload,
    )
    return ApiResponse(data=created, message="Purchase created successfully")


@router.get("/{purchase_id}", response_model=ApiResponse[PurchaseResponse])
def get_purchase(
    purchase_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("purchase:read")),
) -> ApiResponse[PurchaseResponse]:
    """Retrieve a single purchase record with items and payments."""
    purchase = PurchaseService.get_purchase(db, context.business.id, purchase_id)
    return ApiResponse(data=purchase)


@router.patch("/{purchase_id}/status", response_model=ApiResponse[PurchaseResponse])
def update_purchase_status(
    purchase_id: uuid.UUID,
    payload: PurchaseStatusUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("purchase:write")),
) -> ApiResponse[PurchaseResponse]:
    """Advance a purchase from draft/ordered to ordered/received."""
    if payload.initial_payment is not None and "purchase:payment" not in context.permissions:
        raise AuthorizationError(
            "Missing permission 'purchase:payment' to record payment"
        )

    updated = PurchaseService.update_status(
        db,
        business=context.business,
        actor_user=current_user,
        purchase_id=purchase_id,
        payload=payload,
    )
    return ApiResponse(data=updated, message="Purchase status updated successfully")


@router.post("/{purchase_id}/cancel", response_model=ApiResponse[PurchaseResponse])
def cancel_purchase(
    purchase_id: uuid.UUID,
    payload: PurchaseCancelRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("purchase:cancel")),
) -> ApiResponse[PurchaseResponse]:
    """Cancel a purchase, reversing received stock movements and posted payments."""
    cancelled = PurchaseService.cancel_purchase(
        db,
        business=context.business,
        actor_user=current_user,
        purchase_id=purchase_id,
        payload=payload,
    )
    return ApiResponse(data=cancelled, message="Purchase cancelled successfully")


@router.get(
    "/{purchase_id}/payments", response_model=ApiResponse[list[PurchasePaymentResponse]]
)
def list_purchase_payments(
    purchase_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("purchase:read")),
) -> ApiResponse[list[PurchasePaymentResponse]]:
    """List payments recorded against a specific purchase."""
    payments = PurchaseService.list_purchase_payments(
        db, context.business.id, purchase_id
    )
    return ApiResponse(data=payments)


@router.post(
    "/{purchase_id}/payments",
    response_model=ApiResponse[PurchasePaymentResponse],
    status_code=status.HTTP_201_CREATED,
)
def record_purchase_payment(
    purchase_id: uuid.UUID,
    payload: PurchasePaymentCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("purchase:payment")),
) -> ApiResponse[PurchasePaymentResponse]:
    """Record a payment against a purchase invoice."""
    payment = PurchaseService.record_payment(
        db,
        business=context.business,
        actor_user=current_user,
        purchase_id=purchase_id,
        payload=payload,
    )
    return ApiResponse(data=payment, message="Purchase payment recorded successfully")
