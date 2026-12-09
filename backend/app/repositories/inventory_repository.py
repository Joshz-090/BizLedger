"""Repository for append-only inventory movements."""

import uuid

from sqlalchemy import func, select
from sqlalchemy.orm import Session, joinedload

from app.models.inventory import InventoryMovement


class InventoryRepository:
    """Data access methods for inventory_movements."""

    @staticmethod
    def get_by_idempotency_key(
        db: Session, business_id: uuid.UUID, idempotency_key: str
    ) -> InventoryMovement | None:
        stmt = (
            select(InventoryMovement)
            .options(
                joinedload(InventoryMovement.product),
                joinedload(InventoryMovement.performed_by),
            )
            .where(
                InventoryMovement.business_id == business_id,
                InventoryMovement.idempotency_key == idempotency_key,
            )
        )
        return db.scalar(stmt)

    @staticmethod
    def list_by_business(
        db: Session,
        business_id: uuid.UUID,
        *,
        product_id: uuid.UUID | None = None,
        movement_type: str | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[InventoryMovement], int]:
        filters = [InventoryMovement.business_id == business_id]
        if product_id is not None:
            filters.append(InventoryMovement.product_id == product_id)
        if movement_type is not None:
            filters.append(InventoryMovement.movement_type == movement_type)

        count_stmt = select(func.count(InventoryMovement.id)).where(*filters)
        total = int(db.scalar(count_stmt) or 0)

        stmt = (
            select(InventoryMovement)
            .options(
                joinedload(InventoryMovement.product),
                joinedload(InventoryMovement.performed_by),
            )
            .where(*filters)
            .order_by(InventoryMovement.created_at.desc(), InventoryMovement.id.desc())
            .limit(limit)
            .offset(offset)
        )
        items = list(db.scalars(stmt).unique().all())
        return items, total

    @staticmethod
    def add(db: Session, movement: InventoryMovement) -> InventoryMovement:
        db.add(movement)
        db.flush()
        return movement
