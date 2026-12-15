"""Supplier management endpoints."""

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.common import ApiResponse, PaginatedMeta, PaginatedResponse
from app.schemas.partners import (
    SupplierCreateRequest,
    SupplierResponse,
    SupplierUpdateRequest,
)
from app.schemas.purchases import PurchasePaymentResponse, PurchaseResponse
from app.services.partner_service import SupplierService

router = APIRouter(prefix="/businesses/{business_id}/suppliers", tags=["Suppliers"])


@router.get("", response_model=PaginatedResponse[SupplierResponse])
def list_suppliers(
    search: str | None = Query(default=None, max_length=120),
    include_inactive: bool = Query(default=False),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("supplier:read")),
) -> PaginatedResponse[SupplierResponse]:
    """Search, filter, and list suppliers for a business."""
    items, total = SupplierService.list_suppliers(
        db,
        context.business.id,
        search=search,
        include_inactive=include_inactive,
        limit=limit,
        offset=offset,
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )


@router.post(
    "",
    response_model=ApiResponse[SupplierResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_supplier(
    payload: SupplierCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("supplier:write")),
) -> ApiResponse[SupplierResponse]:
    """Create a business-scoped supplier."""
    created = SupplierService.create_supplier(
        db,
        business=context.business,
        actor_user=current_user,
        payload=payload,
    )
    return ApiResponse(data=created, message="Supplier created successfully")


@router.get("/{supplier_id}", response_model=ApiResponse[SupplierResponse])
def get_supplier(
    supplier_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("supplier:read")),
) -> ApiResponse[SupplierResponse]:
    """Retrieve details for a single supplier."""
    supplier = SupplierService.get_supplier(db, context.business.id, supplier_id)
    return ApiResponse(data=supplier)


@router.patch("/{supplier_id}", response_model=ApiResponse[SupplierResponse])
def update_supplier(
    supplier_id: uuid.UUID,
    payload: SupplierUpdateRequest,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("supplier:write")),
) -> ApiResponse[SupplierResponse]:
    """Update a business supplier."""
    updated = SupplierService.update_supplier(
        db,
        business_id=context.business.id,
        supplier_id=supplier_id,
        payload=payload,
    )
    return ApiResponse(data=updated, message="Supplier updated successfully")


@router.get("/{supplier_id}/purchases", response_model=PaginatedResponse[PurchaseResponse])
def list_supplier_purchases(
    supplier_id: uuid.UUID,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("purchase:read")),
) -> PaginatedResponse[PurchaseResponse]:
    """Retrieve a supplier's purchase history."""
    items, total = SupplierService.list_supplier_purchases(
        db, context.business.id, supplier_id, limit=limit, offset=offset
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )


@router.get(
    "/{supplier_id}/payments",
    response_model=PaginatedResponse[PurchasePaymentResponse],
)
def list_supplier_payments(
    supplier_id: uuid.UUID,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("purchase:read")),
) -> PaginatedResponse[PurchasePaymentResponse]:
    """Retrieve a supplier's payment history."""
    items, total = SupplierService.list_supplier_payments(
        db, context.business.id, supplier_id, limit=limit, offset=offset
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )
