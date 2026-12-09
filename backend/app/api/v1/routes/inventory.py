"""Inventory ledger, overview summary, and manual stock adjustment endpoints."""

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.common import ApiResponse, PaginatedMeta, PaginatedResponse
from app.schemas.inventory import (
    InventoryMovementResponse,
    InventorySummaryResponse,
    StockAdjustmentRequest,
)
from app.services.inventory_service import InventoryService

router = APIRouter(prefix="/businesses/{business_id}/inventory", tags=["Inventory"])


@router.get("/summary", response_model=ApiResponse[InventorySummaryResponse])
def get_inventory_summary(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("inventory:read")),
) -> ApiResponse[InventorySummaryResponse]:
    """Return live inventory totals, low-stock items, and recent movements."""
    summary = InventoryService.get_summary(db, context.business)
    return ApiResponse(data=summary)


@router.get("/movements", response_model=PaginatedResponse[InventoryMovementResponse])
def list_inventory_movements(
    product_id: uuid.UUID | None = Query(default=None),
    movement_type: str | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("inventory:read")),
) -> PaginatedResponse[InventoryMovementResponse]:
    """List append-only inventory movements for a business."""
    items, total = InventoryService.list_movements(
        db,
        context.business.id,
        product_id=product_id,
        movement_type=movement_type,
        limit=limit,
        offset=offset,
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )


@router.post(
    "/adjustments",
    response_model=ApiResponse[InventoryMovementResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_stock_adjustment(
    payload: StockAdjustmentRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("inventory:adjust")),
) -> ApiResponse[InventoryMovementResponse]:
    """Record a manual stock adjustment (in or out) with audit reason."""
    movement = InventoryService.adjust_stock(
        db,
        business=context.business,
        actor_user=current_user,
        payload=payload,
    )
    return ApiResponse(data=movement, message="Stock adjustment recorded")
