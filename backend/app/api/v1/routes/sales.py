"""Sales and sale payment endpoints."""

from datetime import datetime
import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.common import ApiResponse, PaginatedMeta, PaginatedResponse
from app.schemas.sales import (
    SaleCancelRequest,
    SaleCompleteRequest,
    SaleCreateRequest,
    SaleDraftUpdateRequest,
    SalePaymentCreateRequest,
    SalePaymentResponse,
    SaleResponse,
    SalesSummaryResponse,
)
from app.services.sale_service import SaleService

router = APIRouter(prefix="/businesses/{business_id}/sales", tags=["Sales"])


@router.get("/summary", response_model=ApiResponse[SalesSummaryResponse])
def get_sales_summary(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sale:read")),
) -> ApiResponse[SalesSummaryResponse]:
    """Return sales metrics and recent sales for the active business."""
    summary = SaleService.get_summary(db, context.business)
    return ApiResponse(data=summary)


@router.get("", response_model=PaginatedResponse[SaleResponse])
def list_sales(
    search: str | None = Query(default=None, max_length=120),
    customer_id: uuid.UUID | None = Query(default=None),
    sale_status: str | None = Query(
        default=None, alias="status", pattern="^(draft|completed|cancelled)$"
    ),
    payment_status: str | None = Query(
        default=None, pattern="^(unpaid|partial|paid|void)$"
    ),
    date_from: datetime | None = Query(default=None),
    date_to: datetime | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sale:read")),
) -> PaginatedResponse[SaleResponse]:
    """List and filter sales invoices for the active business."""
    items, total = SaleService.list_sales(
        db,
        context.business.id,
        search=search,
        customer_id=customer_id,
        status=sale_status,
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
    response_model=ApiResponse[SaleResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_sale(
    payload: SaleCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sale:write")),
) -> ApiResponse[SaleResponse]:
    """Create a draft or completed sale with backend-calculated totals."""
    if payload.initial_payment is not None and "sale:payment" not in context.permissions:
        from app.core.exceptions import AuthorizationError

        raise AuthorizationError("Missing permission 'sale:payment' to record payment")

    created = SaleService.create_sale(
        db,
        business=context.business,
        actor_user=current_user,
        payload=payload,
    )
    return ApiResponse(data=created, message="Sale created successfully")


@router.get("/{sale_id}", response_model=ApiResponse[SaleResponse])
def get_sale(
    sale_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sale:read")),
) -> ApiResponse[SaleResponse]:
    """Retrieve a single sale invoice with line items and payments."""
    sale = SaleService.get_sale(db, context.business.id, sale_id)
    return ApiResponse(data=sale)


@router.patch("/{sale_id}", response_model=ApiResponse[SaleResponse])
def update_draft_sale(
    sale_id: uuid.UUID,
    payload: SaleDraftUpdateRequest,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sale:write")),
) -> ApiResponse[SaleResponse]:
    """Edit a draft sale before completion."""
    updated = SaleService.update_draft_sale(
        db,
        business=context.business,
        sale_id=sale_id,
        payload=payload,
    )
    return ApiResponse(data=updated, message="Draft sale updated successfully")


@router.post("/{sale_id}/complete", response_model=ApiResponse[SaleResponse])
def complete_sale(
    sale_id: uuid.UUID,
    payload: SaleCompleteRequest | None = None,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sale:write")),
) -> ApiResponse[SaleResponse]:
    """Complete a draft sale and deduct stock atomically."""
    initial_payment = payload.initial_payment if payload else None
    if initial_payment is not None and "sale:payment" not in context.permissions:
        from app.core.exceptions import AuthorizationError

        raise AuthorizationError("Missing permission 'sale:payment' to record payment")

    completed = SaleService.complete_sale(
        db,
        business=context.business,
        actor_user=current_user,
        sale_id=sale_id,
        initial_payment=initial_payment,
    )
    return ApiResponse(data=completed, message="Sale completed successfully")


@router.post("/{sale_id}/cancel", response_model=ApiResponse[SaleResponse])
def cancel_sale(
    sale_id: uuid.UUID,
    payload: SaleCancelRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sale:cancel")),
) -> ApiResponse[SaleResponse]:
    """Cancel a sale, reversing stock movements and posted payments."""
    cancelled = SaleService.cancel_sale(
        db,
        business=context.business,
        actor_user=current_user,
        sale_id=sale_id,
        payload=payload,
    )
    return ApiResponse(data=cancelled, message="Sale cancelled successfully")


@router.get("/{sale_id}/payments", response_model=ApiResponse[list[SalePaymentResponse]])
def list_sale_payments(
    sale_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sale:read")),
) -> ApiResponse[list[SalePaymentResponse]]:
    """List payments recorded against a specific sale."""
    payments = SaleService.list_sale_payments(db, context.business.id, sale_id)
    return ApiResponse(data=payments)


@router.post(
    "/{sale_id}/payments",
    response_model=ApiResponse[SalePaymentResponse],
    status_code=status.HTTP_201_CREATED,
)
def record_sale_payment(
    sale_id: uuid.UUID,
    payload: SalePaymentCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sale:payment")),
) -> ApiResponse[SalePaymentResponse]:
    """Record a payment against a completed sale with overpayment and idempotency guards."""
    payment = SaleService.record_payment(
        db,
        business=context.business,
        actor_user=current_user,
        sale_id=sale_id,
        payload=payload,
    )
    return ApiResponse(data=payment, message="Sale payment recorded successfully")
