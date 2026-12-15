"""Repositories for business-scoped customers and suppliers."""

import uuid

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.models.partners import Customer, Supplier


class CustomerRepository:
    """Data access methods for business customers."""

    @staticmethod
    def get_by_id(
        db: Session,
        business_id: uuid.UUID,
        customer_id: uuid.UUID,
    ) -> Customer | None:
        return db.scalar(
            select(Customer).where(
                Customer.id == customer_id,
                Customer.business_id == business_id,
            )
        )

    @staticmethod
    def find_active_by_phone(
        db: Session,
        business_id: uuid.UUID,
        phone: str,
        *,
        exclude_customer_id: uuid.UUID | None = None,
    ) -> Customer | None:
        filters = [
            Customer.business_id == business_id,
            Customer.is_active.is_(True),
            func.lower(Customer.phone) == phone.strip().lower(),
        ]
        if exclude_customer_id is not None:
            filters.append(Customer.id != exclude_customer_id)
        return db.scalar(select(Customer).where(*filters))

    @staticmethod
    def list_by_business(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        customer_type: str | None = None,
        include_inactive: bool = False,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[Customer], int]:
        filters = [Customer.business_id == business_id]
        if not include_inactive:
            filters.append(Customer.is_active.is_(True))
        if customer_type:
            filters.append(Customer.customer_type == customer_type)
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            filters.append(
                or_(
                    func.lower(Customer.name).like(term),
                    func.lower(func.coalesce(Customer.phone, "")).like(term),
                    func.lower(func.coalesce(Customer.email, "")).like(term),
                )
            )

        total = int(db.scalar(select(func.count(Customer.id)).where(*filters)) or 0)
        items = list(
            db.scalars(
                select(Customer)
                .where(*filters)
                .order_by(Customer.is_active.desc(), Customer.name.asc())
                .limit(limit)
                .offset(offset)
            ).all()
        )
        return items, total

    @staticmethod
    def add(db: Session, customer: Customer) -> Customer:
        db.add(customer)
        return customer

    @staticmethod
    def save(db: Session, customer: Customer) -> Customer:
        db.add(customer)
        return customer


class SupplierRepository:
    """Data access methods for business suppliers."""

    @staticmethod
    def get_by_id(
        db: Session,
        business_id: uuid.UUID,
        supplier_id: uuid.UUID,
    ) -> Supplier | None:
        return db.scalar(
            select(Supplier).where(
                Supplier.id == supplier_id,
                Supplier.business_id == business_id,
            )
        )

    @staticmethod
    def find_active_by_phone(
        db: Session,
        business_id: uuid.UUID,
        phone: str,
        *,
        exclude_supplier_id: uuid.UUID | None = None,
    ) -> Supplier | None:
        filters = [
            Supplier.business_id == business_id,
            Supplier.is_active.is_(True),
            func.lower(Supplier.phone) == phone.strip().lower(),
        ]
        if exclude_supplier_id is not None:
            filters.append(Supplier.id != exclude_supplier_id)
        return db.scalar(select(Supplier).where(*filters))

    @staticmethod
    def list_by_business(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        include_inactive: bool = False,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[Supplier], int]:
        filters = [Supplier.business_id == business_id]
        if not include_inactive:
            filters.append(Supplier.is_active.is_(True))
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            filters.append(
                or_(
                    func.lower(Supplier.name).like(term),
                    func.lower(func.coalesce(Supplier.contact_person, "")).like(term),
                    func.lower(func.coalesce(Supplier.phone, "")).like(term),
                    func.lower(func.coalesce(Supplier.email, "")).like(term),
                )
            )

        total = int(db.scalar(select(func.count(Supplier.id)).where(*filters)) or 0)
        items = list(
            db.scalars(
                select(Supplier)
                .where(*filters)
                .order_by(Supplier.is_active.desc(), Supplier.name.asc())
                .limit(limit)
                .offset(offset)
            ).all()
        )
        return items, total

    @staticmethod
    def add(db: Session, supplier: Supplier) -> Supplier:
        db.add(supplier)
        return supplier

    @staticmethod
    def save(db: Session, supplier: Supplier) -> Supplier:
        db.add(supplier)
        return supplier
