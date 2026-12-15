"""Repository for business-scoped sales, sale items, and sale payments."""

from datetime import datetime
from decimal import Decimal
import uuid

from sqlalchemy import delete, func, or_, select
from sqlalchemy.orm import Session, joinedload

from app.models.business import Business
from app.models.sales import Sale, SaleItem, SalePayment


class SaleRepository:
    """Data access methods for sales and payments."""

    @staticmethod
    def get_by_id(
        db: Session,
        business_id: uuid.UUID,
        sale_id: uuid.UUID,
        *,
        for_update: bool = False,
    ) -> Sale | None:
        stmt = (
            select(Sale)
            .options(
                joinedload(Sale.customer),
                joinedload(Sale.created_by),
                joinedload(Sale.items),
                joinedload(Sale.payments).joinedload(SalePayment.recorded_by),
            )
            .where(Sale.id == sale_id, Sale.business_id == business_id)
        )
        if for_update:
            stmt = stmt.with_for_update(of=Sale)
        return db.scalar(stmt)

    @staticmethod
    def get_by_idempotency_key(
        db: Session,
        business_id: uuid.UUID,
        idempotency_key: str,
    ) -> Sale | None:
        return db.scalar(
            select(Sale)
            .options(
                joinedload(Sale.customer),
                joinedload(Sale.created_by),
                joinedload(Sale.items),
                joinedload(Sale.payments).joinedload(SalePayment.recorded_by),
            )
            .where(
                Sale.business_id == business_id,
                Sale.idempotency_key == idempotency_key,
            )
        )

    @staticmethod
    def get_payment_by_idempotency_key(
        db: Session,
        business_id: uuid.UUID,
        idempotency_key: str,
    ) -> SalePayment | None:
        return db.scalar(
            select(SalePayment)
            .options(joinedload(SalePayment.recorded_by), joinedload(SalePayment.sale))
            .where(
                SalePayment.business_id == business_id,
                SalePayment.idempotency_key == idempotency_key,
            )
        )

    @staticmethod
    def next_invoice_number(db: Session, business_id: uuid.UUID) -> str:
        """Generate sequential business-scoped invoice number under business row lock."""
        db.scalar(
            select(Business.id)
            .where(Business.id == business_id)
            .with_for_update()
        )
        existing_count = int(
            db.scalar(
                select(func.count(Sale.id)).where(Sale.business_id == business_id)
            )
            or 0
        )
        candidate_seq = existing_count + 1
        while True:
            invoice = f"INV-{candidate_seq:05d}"
            exists = db.scalar(
                select(Sale.id).where(
                    Sale.business_id == business_id,
                    Sale.invoice_number == invoice,
                )
            )
            if exists is None:
                return invoice
            candidate_seq += 1

    @staticmethod
    def list_by_business(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        customer_id: uuid.UUID | None = None,
        status: str | None = None,
        payment_status: str | None = None,
        date_from: datetime | None = None,
        date_to: datetime | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[Sale], int]:
        filters = [Sale.business_id == business_id]
        if customer_id is not None:
            filters.append(Sale.customer_id == customer_id)
        if status:
            filters.append(Sale.status == status)
        if payment_status:
            filters.append(Sale.payment_status == payment_status)
        if date_from is not None:
            filters.append(Sale.sale_date >= date_from)
        if date_to is not None:
            filters.append(Sale.sale_date <= date_to)
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            filters.append(
                or_(
                    func.lower(Sale.invoice_number).like(term),
                    func.lower(func.coalesce(Sale.notes, "")).like(term),
                )
            )

        total = int(db.scalar(select(func.count(Sale.id)).where(*filters)) or 0)
        items = list(
            db.scalars(
                select(Sale)
                .options(
                    joinedload(Sale.customer),
                    joinedload(Sale.created_by),
                    joinedload(Sale.items),
                    joinedload(Sale.payments).joinedload(SalePayment.recorded_by),
                )
                .where(*filters)
                .order_by(Sale.sale_date.desc(), Sale.created_at.desc())
                .limit(limit)
                .offset(offset)
            )
            .unique()
            .all()
        )
        return items, total

    @staticmethod
    def list_payments_for_sale(
        db: Session, business_id: uuid.UUID, sale_id: uuid.UUID
    ) -> list[SalePayment]:
        return list(
            db.scalars(
                select(SalePayment)
                .options(
                    joinedload(SalePayment.recorded_by),
                    joinedload(SalePayment.sale).joinedload(Sale.customer),
                )
                .where(
                    SalePayment.business_id == business_id,
                    SalePayment.sale_id == sale_id,
                )
                .order_by(SalePayment.payment_date.desc(), SalePayment.created_at.desc())
            ).all()
        )

    @staticmethod
    def list_payments_for_customer(
        db: Session,
        business_id: uuid.UUID,
        customer_id: uuid.UUID,
        *,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[SalePayment], int]:
        filters = [
            SalePayment.business_id == business_id,
            Sale.business_id == business_id,
            Sale.customer_id == customer_id,
        ]
        total = int(
            db.scalar(
                select(func.count(SalePayment.id))
                .join(Sale, Sale.id == SalePayment.sale_id)
                .where(*filters)
            )
            or 0
        )
        rows = list(
            db.scalars(
                select(SalePayment)
                .join(Sale, Sale.id == SalePayment.sale_id)
                .options(
                    joinedload(SalePayment.recorded_by),
                    joinedload(SalePayment.sale).joinedload(Sale.customer),
                )
                .where(*filters)
                .order_by(SalePayment.payment_date.desc(), SalePayment.created_at.desc())
                .limit(limit)
                .offset(offset)
            ).all()
        )
        return rows, total

    @staticmethod
    def customer_aggregates(
        db: Session, business_id: uuid.UUID, customer_ids: list[uuid.UUID] | None = None
    ) -> dict[uuid.UUID, tuple[int, Decimal, Decimal]]:
        """Return {customer_id: (completed_count, total_sales_amount, outstanding_balance)}."""
        filters = [
            Sale.business_id == business_id,
            Sale.customer_id.is_not(None),
            Sale.status == "completed",
        ]
        if customer_ids is not None:
            if not customer_ids:
                return {}
            filters.append(Sale.customer_id.in_(customer_ids))

        rows = db.execute(
            select(
                Sale.customer_id,
                func.count(Sale.id),
                func.coalesce(func.sum(Sale.grand_total), 0),
                func.coalesce(func.sum(Sale.outstanding_amount), 0),
            )
            .where(*filters)
            .group_by(Sale.customer_id)
        ).all()
        result: dict[uuid.UUID, tuple[int, Decimal, Decimal]] = {}
        for cust_id, cnt, total_amt, outstanding in rows:
            if cust_id is not None:
                result[cust_id] = (
                    int(cnt or 0),
                    Decimal(total_amt or 0).quantize(Decimal("0.01")),
                    Decimal(outstanding or 0).quantize(Decimal("0.01")),
                )
        return result

    @staticmethod
    def replace_draft_items(
        db: Session, business_id: uuid.UUID, sale_id: uuid.UUID
    ) -> None:
        db.execute(
            delete(SaleItem).where(
                SaleItem.business_id == business_id,
                SaleItem.sale_id == sale_id,
            )
        )

    @staticmethod
    def add(db: Session, entity: object) -> None:
        db.add(entity)
