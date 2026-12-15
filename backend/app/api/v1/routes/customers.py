"""Customer management endpoints."""

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.common import ApiResponse, PaginatedMeta, PaginatedResponse
from app.schemas.partners import (
    CustomerCreateRequest,
    CustomerResponse,
    CustomerUpdateRequest,
)
from app.schemas.sales import SalePaymentResponse, SaleResponse
from app.services.partner_service import CustomerService

router = APIRouter(prefix="/businesses/{business_id}/customers", tags=["Customers"])


@router.get("", response_model=PaginatedResponse[CustomerResponse])
def list_customers(
    search: str | None = Query(default=None, max_length=120),
    customer_type: str | None = Query(default=None, pattern="^(individual|organization)$"),
    include_inactive: bool = Query(default=False),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("customer:read")),
) -> PaginatedResponse[CustomerResponse]:
    """Search, filter, and list customers for a business."""
    items, total = CustomerService.list_customers(
        db,
        context.business.id,
        search=search,
        customer_type=customer_type,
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
    response_model=ApiResponse[CustomerResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_customer(
    payload: CustomerCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("customer:write")),
) -> ApiResponse[CustomerResponse]:
    """Create a business-scoped customer."""
    created = CustomerService.create_customer(
        db,
        business=context.business,
        actor_user=current_user,
        payload=payload,
    )
    return ApiResponse(data=created, message="Customer created successfully")


@router.get("/{customer_id}", response_model=ApiResponse[CustomerResponse])
def get_customer(
    customer_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("customer:read")),
) -> ApiResponse[CustomerResponse]:
    """Retrieve details for a single customer."""
    customer = CustomerService.get_customer(db, context.business.id, customer_id)
    return ApiResponse(data=customer)


@router.patch("/{customer_id}", response_model=ApiResponse[CustomerResponse])
def update_customer(
    customer_id: uuid.UUID,
    payload: CustomerUpdateRequest,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("customer:write")),
) -> ApiResponse[CustomerResponse]:
    """Update a business customer."""
    updated = CustomerService.update_customer(
        db,
        business_id=context.business.id,
        customer_id=customer_id,
        payload=payload,
    )
    return ApiResponse(data=updated, message="Customer updated successfully")


@router.get("/{customer_id}/sales", response_model=PaginatedResponse[SaleResponse])
def list_customer_sales(
    customer_id: uuid.UUID,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sale:read")),
) -> PaginatedResponse[SaleResponse]:
    """Retrieve a customer's sales history."""
    items, total = CustomerService.list_customer_sales(
        db, context.business.id, customer_id, limit=limit, offset=offset
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )


@router.get(
    "/{customer_id}/payments", response_model=PaginatedResponse[SalePaymentResponse]
)
def list_customer_payments(
    customer_id: uuid.UUID,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sale:read")),
) -> PaginatedResponse[SalePaymentResponse]:
    """Retrieve a customer's payment history."""
    items, total = CustomerService.list_customer_payments(
        db, context.business.id, customer_id, limit=limit, offset=offset
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )
