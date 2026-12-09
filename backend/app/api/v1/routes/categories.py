"""Product category endpoints."""

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import require_permission
from app.database.session import get_db
from app.permissions.guard import BusinessContext
from app.schemas.catalog import CategoryCreateRequest, CategoryResponse, CategoryUpdateRequest
from app.schemas.common import ApiResponse
from app.services.category_service import CategoryService

router = APIRouter(prefix="/businesses/{business_id}/categories", tags=["Categories"])


@router.get("", response_model=ApiResponse[list[CategoryResponse]])
def list_categories(
    search: str | None = Query(default=None, max_length=120),
    include_archived: bool = Query(default=False),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("category:read")),
) -> ApiResponse[list[CategoryResponse]]:
    """List or search categories for the active business."""
    items = CategoryService.list_categories(
        db, context.business.id, search=search, include_archived=include_archived
    )
    return ApiResponse(data=items)


@router.post(
    "",
    response_model=ApiResponse[CategoryResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_category(
    payload: CategoryCreateRequest,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("category:write")),
) -> ApiResponse[CategoryResponse]:
    """Create a product category within the business."""
    created = CategoryService.create_category(db, context.business.id, payload)
    return ApiResponse(data=created, message="Category created successfully")


@router.patch("/{category_id}", response_model=ApiResponse[CategoryResponse])
def update_category(
    category_id: uuid.UUID,
    payload: CategoryUpdateRequest,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("category:write")),
) -> ApiResponse[CategoryResponse]:
    """Update a product category."""
    updated = CategoryService.update_category(
        db, context.business.id, category_id, payload
    )
    return ApiResponse(data=updated, message="Category updated successfully")


@router.post("/{category_id}/archive", response_model=ApiResponse[CategoryResponse])
def archive_category(
    category_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("category:write")),
) -> ApiResponse[CategoryResponse]:
    """Archive a product category."""
    updated = CategoryService.set_archived(
        db, context.business.id, category_id, archived=True
    )
    return ApiResponse(data=updated, message="Category archived")


@router.post("/{category_id}/unarchive", response_model=ApiResponse[CategoryResponse])
def unarchive_category(
    category_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("category:write")),
) -> ApiResponse[CategoryResponse]:
    """Restore an archived product category."""
    updated = CategoryService.set_archived(
        db, context.business.id, category_id, archived=False
    )
    return ApiResponse(data=updated, message="Category restored")
