"""Repository for business-scoped products."""

import uuid

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, joinedload

from app.models.catalog import Product


class ProductRepository:
    """Data access methods for products."""

    @staticmethod
    def get_by_id(
        db: Session,
        business_id: uuid.UUID,
        product_id: uuid.UUID,
        *,
        for_update: bool = False,
    ) -> Product | None:
        stmt = (
            select(Product)
            .options(joinedload(Product.category))
            .where(
                Product.id == product_id,
                Product.business_id == business_id,
            )
        )
        if for_update:
            stmt = stmt.with_for_update(of=Product)
        return db.scalar(stmt)

    @staticmethod
    def get_by_sku(
        db: Session, business_id: uuid.UUID, sku: str
    ) -> Product | None:
        stmt = select(Product).where(
            Product.business_id == business_id,
            func.lower(Product.sku) == sku.strip().lower(),
        )
        return db.scalar(stmt)

    @staticmethod
    def list_by_business(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        category_id: uuid.UUID | None = None,
        low_stock_only: bool = False,
        include_archived: bool = False,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[Product], int]:
        filters = [Product.business_id == business_id]
        if not include_archived:
            filters.append(Product.is_archived.is_(False))
        if category_id is not None:
            filters.append(Product.category_id == category_id)
        if low_stock_only:
            filters.append(Product.current_stock <= Product.min_stock_threshold)
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            filters.append(
                or_(
                    func.lower(Product.name).like(term),
                    func.lower(Product.sku).like(term),
                    func.lower(func.coalesce(Product.barcode, "")).like(term),
                )
            )

        count_stmt = select(func.count(Product.id)).where(*filters)
        total = int(db.scalar(count_stmt) or 0)

        stmt = (
            select(Product)
            .options(joinedload(Product.category))
            .where(*filters)
            .order_by(Product.is_archived.asc(), Product.name.asc())
            .limit(limit)
            .offset(offset)
        )
        items = list(db.scalars(stmt).unique().all())
        return items, total

    @staticmethod
    def list_all_for_summary(db: Session, business_id: uuid.UUID) -> list[Product]:
        stmt = (
            select(Product)
            .options(joinedload(Product.category))
            .where(Product.business_id == business_id)
            .order_by(Product.name.asc())
        )
        return list(db.scalars(stmt).unique().all())

    @staticmethod
    def save(db: Session, product: Product) -> Product:
        db.add(product)
        db.flush()
        return product
