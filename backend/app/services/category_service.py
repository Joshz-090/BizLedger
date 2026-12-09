"""Business service for product category management."""

import uuid

from sqlalchemy.orm import Session

from app.core.exceptions import ConflictError, NotFoundError, ValidationDomainError
from app.models.catalog import ProductCategory
from app.repositories.category_repository import CategoryRepository
from app.schemas.catalog import CategoryCreateRequest, CategoryResponse, CategoryUpdateRequest


class CategoryService:
    """Application workflows for business-scoped product categories."""

    @staticmethod
    def _validate_parent_category(
        db: Session,
        business_id: uuid.UUID,
        parent_category_id: uuid.UUID | None,
        *,
        self_id: uuid.UUID | None = None,
    ) -> None:
        if parent_category_id is None:
            return
        if self_id is not None and parent_category_id == self_id:
            raise ValidationDomainError("A category cannot be its own parent")
        parent = CategoryRepository.get_by_id(db, business_id, parent_category_id)
        if parent is None:
            raise NotFoundError("Parent category not found in this business")
        if parent.is_archived:
            raise ValidationDomainError("Cannot use an archived category as parent")

    @staticmethod
    def list_categories(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        include_archived: bool = False,
    ) -> list[CategoryResponse]:
        categories = CategoryRepository.list_by_business(
            db, business_id, search=search, include_archived=include_archived
        )
        return [CategoryResponse.model_validate(c) for c in categories]

    @staticmethod
    def create_category(
        db: Session, business_id: uuid.UUID, payload: CategoryCreateRequest
    ) -> CategoryResponse:
        existing = CategoryRepository.get_active_by_name(db, business_id, payload.name)
        if existing is not None:
            raise ConflictError(f"Category '{payload.name}' already exists")

        CategoryService._validate_parent_category(
            db, business_id, payload.parent_category_id
        )

        category = ProductCategory(
            business_id=business_id,
            parent_category_id=payload.parent_category_id,
            name=payload.name,
            description=payload.description,
            is_archived=False,
        )
        CategoryRepository.save(db, category)
        db.commit()
        db.refresh(category)
        return CategoryResponse.model_validate(category)

    @staticmethod
    def update_category(
        db: Session,
        business_id: uuid.UUID,
        category_id: uuid.UUID,
        payload: CategoryUpdateRequest,
    ) -> CategoryResponse:
        category = CategoryRepository.get_by_id(db, business_id, category_id)
        if category is None:
            raise NotFoundError("Product category not found")

        fields = payload.model_fields_set
        target_archived = (
            payload.is_archived
            if "is_archived" in fields and payload.is_archived is not None
            else category.is_archived
        )
        target_name = (
            payload.name if "name" in fields and payload.name is not None else category.name
        )

        if not target_archived:
            conflict = CategoryRepository.get_active_by_name(db, business_id, target_name)
            if conflict is not None and conflict.id != category.id:
                raise ConflictError(f"Category '{target_name}' already exists")

        if "parent_category_id" in fields:
            CategoryService._validate_parent_category(
                db,
                business_id,
                payload.parent_category_id,
                self_id=category.id,
            )
            category.parent_category_id = payload.parent_category_id

        if "name" in fields and payload.name is not None:
            category.name = payload.name
        if "description" in fields:
            category.description = payload.description
        if "is_archived" in fields and payload.is_archived is not None:
            category.is_archived = payload.is_archived

        CategoryRepository.save(db, category)
        db.commit()
        db.refresh(category)
        return CategoryResponse.model_validate(category)

    @staticmethod
    def set_archived(
        db: Session,
        business_id: uuid.UUID,
        category_id: uuid.UUID,
        *,
        archived: bool,
    ) -> CategoryResponse:
        return CategoryService.update_category(
            db,
            business_id,
            category_id,
            CategoryUpdateRequest(is_archived=archived),
        )
