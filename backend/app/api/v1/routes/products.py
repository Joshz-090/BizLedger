"""Product catalog endpoints."""

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.catalog import ProductCreateRequest, ProductResponse, ProductUpdateRequest
from app.schemas.common import ApiResponse, PaginatedMeta, PaginatedResponse
from app.services.product_service import ProductService

router = APIRouter(prefix="/businesses/{business_id}/products", tags=["Products"])


@router.get("", response_model=PaginatedResponse[ProductResponse])
def list_products(
    search: str | None = Query(default=None, max_length=120),
    category_id: uuid.UUID | None = Query(default=None),
    low_stock_only: bool = Query(default=False),
    include_archived: bool = Query(default=False),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("product:read")),
) -> PaginatedResponse[ProductResponse]:
    """Search, filter, and list products for a business."""
    items, total = ProductService.list_products(
        db,
        context.business.id,
        search=search,
        category_id=category_id,
        low_stock_only=low_stock_only,
        include_archived=include_archived,
        limit=limit,
        offset=offset,
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )


@router.post(
    "",
    response_model=ApiResponse[ProductResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_product(
    payload: ProductCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("product:write")),
) -> ApiResponse[ProductResponse]:
    """Create a product and optionally record its opening stock."""
    created = ProductService.create_product(
        db,
        business=context.business,
        actor_user=current_user,
        payload=payload,
    )
    return ApiResponse(data=created, message="Product created successfully")


@router.get("/{product_id}", response_model=ApiResponse[ProductResponse])
def get_product(
    product_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("product:read")),
) -> ApiResponse[ProductResponse]:
    """Get detailed information for a single product."""
    product = ProductService.get_product(db, context.business.id, product_id)
    return ApiResponse(data=product)


@router.patch("/{product_id}", response_model=ApiResponse[ProductResponse])
def update_product(
    product_id: uuid.UUID,
    payload: ProductUpdateRequest,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("product:write")),
) -> ApiResponse[ProductResponse]:
    """Update product details, pricing, unit, or minimum stock threshold."""
    updated = ProductService.update_product(
        db, context.business.id, product_id, payload
    )
    return ApiResponse(data=updated, message="Product updated successfully")


@router.post("/{product_id}/archive", response_model=ApiResponse[ProductResponse])
def archive_product(
    product_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("product:write")),
) -> ApiResponse[ProductResponse]:
    """Archive a product."""
    updated = ProductService.set_archived(
        db, context.business.id, product_id, archived=True
    )
    return ApiResponse(data=updated, message="Product archived")


@router.post("/{product_id}/unarchive", response_model=ApiResponse[ProductResponse])
def unarchive_product(
    product_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("product:write")),
) -> ApiResponse[ProductResponse]:
    """Restore an archived product."""
    updated = ProductService.set_archived(
        db, context.business.id, product_id, archived=False
    )
    return ApiResponse(data=updated, message="Product restored")
