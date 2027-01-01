"""Repository for business-scoped purchases, purchase items, and purchase payments."""

from datetime import datetime
from decimal import Decimal
import uuid

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, joinedload

from app.models.business import Business
from app.models.purchases import Purchase, PurchasePayment


class PurchaseRepository:
    """Data access methods for purchases and supplier payments."""

    @staticmethod
    def get_by_id(
        db: Session,
        business_id: uuid.UUID,
        purchase_id: uuid.UUID,
        *,
        for_update: bool = False,
    ) -> Purchase | None:
        stmt = (
            select(Purchase)
            .options(
                joinedload(Purchase.supplier),
                joinedload(Purchase.created_by),
                joinedload(Purchase.items),
                joinedload(Purchase.payments).joinedload(PurchasePayment.recorded_by),
            )
            .where(Purchase.id == purchase_id, Purchase.business_id == business_id)
        )
        if for_update:
            stmt = stmt.with_for_update(of=Purchase)
        return db.scalar(stmt)

    @staticmethod
    def get_by_idempotency_key(
        db: Session, business_id: uuid.UUID, idempotency_key: str
    ) -> Purchase | None:
        return db.scalar(
            select(Purchase)
            .options(
                joinedload(Purchase.supplier),
                joinedload(Purchase.created_by),
                joinedload(Purchase.items),
                joinedload(Purchase.payments).joinedload(PurchasePayment.recorded_by),
            )
            .where(
                Purchase.business_id == business_id,
                Purchase.idempotency_key == idempotency_key,
            )
        )

    @staticmethod
    def get_payment_by_idempotency_key(
        db: Session, business_id: uuid.UUID, idempotency_key: str
    ) -> PurchasePayment | None:
        return db.scalar(
            select(PurchasePayment)
            .options(
                joinedload(PurchasePayment.recorded_by),
                joinedload(PurchasePayment.purchase).joinedload(Purchase.supplier),
            )
            .where(
                PurchasePayment.business_id == business_id,
                PurchasePayment.idempotency_key == idempotency_key,
            )
        )

    @staticmethod
    def next_reference_number(db: Session, business_id: uuid.UUID) -> str:
        """Generate sequential business-scoped purchase reference under business row lock."""
        db.scalar(
            select(Business.id).where(Business.id == business_id).with_for_update()
        )
        existing_count = int(
            db.scalar(
                select(func.count(Purchase.id)).where(
                    Purchase.business_id == business_id
                )
            )
            or 0
        )
        seq = existing_count + 1
        while True:
            ref = f"PUR-{seq:05d}"
            exists = db.scalar(
                select(Purchase.id).where(
                    Purchase.business_id == business_id,
                    Purchase.reference_number == ref,
                )
            )
            if exists is None:
                return ref
            seq += 1

    @staticmethod
    def list_by_business(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        supplier_id: uuid.UUID | None = None,
        status: str | None = None,
        payment_status: str | None = None,
        date_from: datetime | None = None,
        date_to: datetime | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[Purchase], int]:
        filters = [Purchase.business_id == business_id]
        if supplier_id is not None:
            filters.append(Purchase.supplier_id == supplier_id)
        if status:
            filters.append(Purchase.status == status)
        if payment_status:
            filters.append(Purchase.payment_status == payment_status)
        if date_from is not None:
            filters.append(Purchase.purchase_date >= date_from)
        if date_to is not None:
            filters.append(Purchase.purchase_date <= date_to)
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            filters.append(
                or_(
                    func.lower(Purchase.reference_number).like(term),
                    func.lower(func.coalesce(Purchase.notes, "")).like(term),
                )
            )

        total = int(db.scalar(select(func.count(Purchase.id)).where(*filters)) or 0)
        items = list(
            db.scalars(
                select(Purchase)
                .options(
                    joinedload(Purchase.supplier),
                    joinedload(Purchase.created_by),
                    joinedload(Purchase.items),
                    joinedload(Purchase.payments).joinedload(
                        PurchasePayment.recorded_by
                    ),
                )
                .where(*filters)
                .order_by(Purchase.purchase_date.desc(), Purchase.created_at.desc())
                .limit(limit)
                .offset(offset)
            )
            .unique()
            .all()
        )
        return items, total

    @staticmethod
    def list_payments_for_purchase(
        db: Session, business_id: uuid.UUID, purchase_id: uuid.UUID
    ) -> list[PurchasePayment]:
        return list(
            db.scalars(
                select(PurchasePayment)
                .options(
                    joinedload(PurchasePayment.recorded_by),
                    joinedload(PurchasePayment.purchase).joinedload(Purchase.supplier),
                )
                .where(
                    PurchasePayment.business_id == business_id,
                    PurchasePayment.purchase_id == purchase_id,
                )
                .order_by(
                    PurchasePayment.payment_date.desc(),
                    PurchasePayment.created_at.desc(),
                )
            ).all()
        )

    @staticmethod
    def list_payments_for_supplier(
        db: Session,
        business_id: uuid.UUID,
        supplier_id: uuid.UUID,
        *,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[PurchasePayment], int]:
        filters = [
            PurchasePayment.business_id == business_id,
            Purchase.business_id == business_id,
            Purchase.supplier_id == supplier_id,
        ]
        total = int(
            db.scalar(
                select(func.count(PurchasePayment.id))
                .join(Purchase, Purchase.id == PurchasePayment.purchase_id)
                .where(*filters)
            )
            or 0
        )
        rows = list(
            db.scalars(
                select(PurchasePayment)
                .join(Purchase, Purchase.id == PurchasePayment.purchase_id)
                .options(
                    joinedload(PurchasePayment.recorded_by),
                    joinedload(PurchasePayment.purchase).joinedload(Purchase.supplier),
                )
                .where(*filters)
                .order_by(
                    PurchasePayment.payment_date.desc(),
                    PurchasePayment.created_at.desc(),
                )
                .limit(limit)
                .offset(offset)
            ).all()
        )
        return rows, total

    @staticmethod
    def supplier_aggregates(
        db: Session, business_id: uuid.UUID, supplier_ids: list[uuid.UUID] | None = None
    ) -> dict[uuid.UUID, tuple[int, Decimal, Decimal]]:
        """Return {supplier_id: (received_count, total_purchases_amount, outstanding_payable)}."""
        filters = [
            Purchase.business_id == business_id,
            Purchase.status == "received",
            Purchase.supplier_id.is_not(None),
        ]
        if supplier_ids is not None:
            if not supplier_ids:
                return {}
            filters.append(Purchase.supplier_id.in_(supplier_ids))

        rows = db.execute(
            select(
                Purchase.supplier_id,
                func.count(Purchase.id),
                func.coalesce(func.sum(Purchase.grand_total), 0),
                func.coalesce(func.sum(Purchase.outstanding_amount), 0),
            )
            .where(*filters)
            .group_by(Purchase.supplier_id)
        ).all()
        result: dict[uuid.UUID, tuple[int, Decimal, Decimal]] = {}
        for sup_id, cnt, total_amt, outstanding in rows:
            result[sup_id] = (
                int(cnt or 0),
                Decimal(total_amt or 0).quantize(Decimal("0.01")),
                Decimal(outstanding or 0).quantize(Decimal("0.01")),
            )
        return result

    @staticmethod
    def add(db: Session, entity: object) -> None:
        db.add(entity)
