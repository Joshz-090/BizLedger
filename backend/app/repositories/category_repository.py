"""Repository for business-scoped product categories."""

import uuid

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models.catalog import ProductCategory


class CategoryRepository:
    """Data access methods for product_categories."""

    @staticmethod
    def get_by_id(
        db: Session, business_id: uuid.UUID, category_id: uuid.UUID
    ) -> ProductCategory | None:
        stmt = select(ProductCategory).where(
            ProductCategory.id == category_id,
            ProductCategory.business_id == business_id,
        )
        return db.scalar(stmt)

    @staticmethod
    def get_active_by_name(
        db: Session, business_id: uuid.UUID, name: str
    ) -> ProductCategory | None:
        stmt = select(ProductCategory).where(
            ProductCategory.business_id == business_id,
            ProductCategory.is_archived.is_(False),
            func.lower(ProductCategory.name) == name.strip().lower(),
        )
        return db.scalar(stmt)

    @staticmethod
    def list_by_business(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        include_archived: bool = False,
    ) -> list[ProductCategory]:
        stmt = select(ProductCategory).where(ProductCategory.business_id == business_id)
        if not include_archived:
            stmt = stmt.where(ProductCategory.is_archived.is_(False))
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            stmt = stmt.where(func.lower(ProductCategory.name).like(term))
        stmt = stmt.order_by(ProductCategory.is_archived.asc(), ProductCategory.name.asc())
        return list(db.scalars(stmt).all())

    @staticmethod
    def save(db: Session, category: ProductCategory) -> ProductCategory:
        db.add(category)
        db.flush()
        return category
