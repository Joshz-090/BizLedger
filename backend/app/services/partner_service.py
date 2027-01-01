"""Business services for Customer and Supplier management."""

from decimal import Decimal
import uuid

from sqlalchemy.orm import Session

from app.core.exceptions import ConflictError, NotFoundError
from app.models.business import Business
from app.models.partners import Customer, Supplier
from app.models.user import User
from app.repositories.partner_repository import CustomerRepository, SupplierRepository
from app.repositories.purchase_repository import PurchaseRepository
from app.repositories.sale_repository import SaleRepository
from app.schemas.partners import (
    CustomerCreateRequest,
    CustomerResponse,
    CustomerUpdateRequest,
    SupplierCreateRequest,
    SupplierResponse,
    SupplierUpdateRequest,
)
from app.schemas.purchases import PurchasePaymentResponse, PurchaseResponse
from app.schemas.sales import SalePaymentResponse, SaleResponse
from app.services.purchase_service import to_purchase_payment_response, to_purchase_response
from app.services.sale_service import to_sale_payment_response, to_sale_response


def to_customer_response(
    customer: Customer,
    *,
    outstanding_balance: Decimal = Decimal("0.00"),
    total_sales_count: int = 0,
    total_sales_amount: Decimal = Decimal("0.00"),
) -> CustomerResponse:
    """Map Customer ORM row and financial summary metrics to response schema."""
    return CustomerResponse(
        id=customer.id,
        business_id=customer.business_id,
        name=customer.name,
        phone=customer.phone,
        email=customer.email,
        address=customer.address,
        customer_type=customer.customer_type,
        credit_limit=(
            Decimal(customer.credit_limit).quantize(Decimal("0.01"))
            if customer.credit_limit is not None
            else None
        ),
        notes=customer.notes,
        is_active=customer.is_active,
        outstanding_balance=outstanding_balance.quantize(Decimal("0.01")),
        total_sales_count=total_sales_count,
        total_sales_amount=total_sales_amount.quantize(Decimal("0.01")),
        created_at=customer.created_at,
        updated_at=customer.updated_at,
    )


def to_supplier_response(
    supplier: Supplier,
    *,
    outstanding_balance: Decimal = Decimal("0.00"),
    total_purchases_count: int = 0,
    total_purchases_amount: Decimal = Decimal("0.00"),
) -> SupplierResponse:
    """Map Supplier ORM row and payable summary metrics to response schema."""
    return SupplierResponse(
        id=supplier.id,
        business_id=supplier.business_id,
        name=supplier.name,
        contact_person=supplier.contact_person,
        phone=supplier.phone,
        email=supplier.email,
        address=supplier.address,
        tax_id=supplier.tax_id,
        notes=supplier.notes,
        is_active=supplier.is_active,
        outstanding_balance=outstanding_balance.quantize(Decimal("0.01")),
        total_purchases_count=total_purchases_count,
        total_purchases_amount=total_purchases_amount.quantize(Decimal("0.01")),
        created_at=supplier.created_at,
        updated_at=supplier.updated_at,
    )


class CustomerService:
    """Application workflows for business-scoped customers."""

    @staticmethod
    def list_customers(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        customer_type: str | None = None,
        include_inactive: bool = False,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[CustomerResponse], int]:
        customers, total = CustomerRepository.list_by_business(
            db,
            business_id,
            search=search,
            customer_type=customer_type,
            include_inactive=include_inactive,
            limit=limit,
            offset=offset,
        )
        aggs = SaleRepository.customer_aggregates(
            db, business_id, [c.id for c in customers]
        )
        return [
            to_customer_response(
                c,
                total_sales_count=aggs.get(c.id, (0, Decimal("0.00"), Decimal("0.00")))[0],
                total_sales_amount=aggs.get(c.id, (0, Decimal("0.00"), Decimal("0.00")))[1],
                outstanding_balance=aggs.get(c.id, (0, Decimal("0.00"), Decimal("0.00")))[2],
            )
            for c in customers
        ], total

    @staticmethod
    def get_customer(
        db: Session, business_id: uuid.UUID, customer_id: uuid.UUID
    ) -> CustomerResponse:
        customer = CustomerRepository.get_by_id(db, business_id, customer_id)
        if customer is None:
            raise NotFoundError("Customer not found")
        aggs = SaleRepository.customer_aggregates(db, business_id, [customer.id])
        cnt, amt, bal = aggs.get(
            customer.id, (0, Decimal("0.00"), Decimal("0.00"))
        )
        return to_customer_response(
            customer,
            total_sales_count=cnt,
            total_sales_amount=amt,
            outstanding_balance=bal,
        )

    @staticmethod
    def list_customer_sales(
        db: Session,
        business_id: uuid.UUID,
        customer_id: uuid.UUID,
        *,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[SaleResponse], int]:
        customer = CustomerRepository.get_by_id(db, business_id, customer_id)
        if customer is None:
            raise NotFoundError("Customer not found")
        sales, total = SaleRepository.list_by_business(
            db, business_id, customer_id=customer_id, limit=limit, offset=offset
        )
        return [to_sale_response(s) for s in sales], total

    @staticmethod
    def list_customer_payments(
        db: Session,
        business_id: uuid.UUID,
        customer_id: uuid.UUID,
        *,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[SalePaymentResponse], int]:
        customer = CustomerRepository.get_by_id(db, business_id, customer_id)
        if customer is None:
            raise NotFoundError("Customer not found")
        payments, total = SaleRepository.list_payments_for_customer(
            db, business_id, customer_id, limit=limit, offset=offset
        )
        return [to_sale_payment_response(p) for p in payments], total

    @staticmethod
    def create_customer(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: CustomerCreateRequest,
    ) -> CustomerResponse:
        if payload.phone:
            existing = CustomerRepository.find_active_by_phone(
                db, business.id, payload.phone
            )
            if existing is not None:
                raise ConflictError(
                    f"An active customer with phone '{payload.phone}' already exists"
                )

        customer = Customer(
            business_id=business.id,
            name=payload.name,
            phone=payload.phone,
            email=payload.email,
            address=payload.address,
            customer_type=payload.customer_type,
            credit_limit=payload.credit_limit,
            notes=payload.notes,
            is_active=True,
            created_by_user_id=actor_user.id,
        )
        CustomerRepository.add(db, customer)
        db.commit()
        db.refresh(customer)
        return to_customer_response(customer)

    @staticmethod
    def update_customer(
        db: Session,
        *,
        business_id: uuid.UUID,
        customer_id: uuid.UUID,
        payload: CustomerUpdateRequest,
    ) -> CustomerResponse:
        customer = CustomerRepository.get_by_id(db, business_id, customer_id)
        if customer is None:
            raise NotFoundError("Customer not found")

        updates = payload.model_dump(exclude_unset=True)
        target_active = updates.get("is_active", customer.is_active)
        target_phone = updates.get("phone", customer.phone)

        if target_active and target_phone:
            conflict = CustomerRepository.find_active_by_phone(
                db, business_id, target_phone, exclude_customer_id=customer.id
            )
            if conflict is not None:
                raise ConflictError(
                    f"An active customer with phone '{target_phone}' already exists"
                )

        for field, value in updates.items():
            setattr(customer, field, value)

        CustomerRepository.save(db, customer)
        db.commit()
        db.refresh(customer)
        return to_customer_response(customer)


class SupplierService:
    """Application workflows for business-scoped suppliers."""

    @staticmethod
    def list_suppliers(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        include_inactive: bool = False,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[SupplierResponse], int]:
        suppliers, total = SupplierRepository.list_by_business(
            db,
            business_id,
            search=search,
            include_inactive=include_inactive,
            limit=limit,
            offset=offset,
        )
        aggs = PurchaseRepository.supplier_aggregates(
            db, business_id, [s.id for s in suppliers]
        )
        return [
            to_supplier_response(
                s,
                total_purchases_count=aggs.get(s.id, (0, Decimal("0.00"), Decimal("0.00")))[0],
                total_purchases_amount=aggs.get(s.id, (0, Decimal("0.00"), Decimal("0.00")))[1],
                outstanding_balance=aggs.get(s.id, (0, Decimal("0.00"), Decimal("0.00")))[2],
            )
            for s in suppliers
        ], total

    @staticmethod
    def get_supplier(
        db: Session, business_id: uuid.UUID, supplier_id: uuid.UUID
    ) -> SupplierResponse:
        supplier = SupplierRepository.get_by_id(db, business_id, supplier_id)
        if supplier is None:
            raise NotFoundError("Supplier not found")
        aggs = PurchaseRepository.supplier_aggregates(db, business_id, [supplier.id])
        cnt, amt, bal = aggs.get(
            supplier.id, (0, Decimal("0.00"), Decimal("0.00"))
        )
        return to_supplier_response(
            supplier,
            total_purchases_count=cnt,
            total_purchases_amount=amt,
            outstanding_balance=bal,
        )

    @staticmethod
    def list_supplier_purchases(
        db: Session,
        business_id: uuid.UUID,
        supplier_id: uuid.UUID,
        *,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[PurchaseResponse], int]:
        supplier = SupplierRepository.get_by_id(db, business_id, supplier_id)
        if supplier is None:
            raise NotFoundError("Supplier not found")
        purchases, total = PurchaseRepository.list_by_business(
            db, business_id, supplier_id=supplier_id, limit=limit, offset=offset
        )
        return [to_purchase_response(p) for p in purchases], total

    @staticmethod
    def list_supplier_payments(
        db: Session,
        business_id: uuid.UUID,
        supplier_id: uuid.UUID,
        *,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[PurchasePaymentResponse], int]:
        supplier = SupplierRepository.get_by_id(db, business_id, supplier_id)
        if supplier is None:
            raise NotFoundError("Supplier not found")
        payments, total = PurchaseRepository.list_payments_for_supplier(
            db, business_id, supplier_id, limit=limit, offset=offset
        )
        return [to_purchase_payment_response(p) for p in payments], total

    @staticmethod
    def create_supplier(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: SupplierCreateRequest,
    ) -> SupplierResponse:
        if payload.phone:
            existing = SupplierRepository.find_active_by_phone(
                db, business.id, payload.phone
            )
            if existing is not None:
                raise ConflictError(
                    f"An active supplier with phone '{payload.phone}' already exists"
                )

        supplier = Supplier(
            business_id=business.id,
            name=payload.name,
            contact_person=payload.contact_person,
            phone=payload.phone,
            email=payload.email,
            address=payload.address,
            tax_id=payload.tax_id,
            notes=payload.notes,
            is_active=True,
            created_by_user_id=actor_user.id,
        )
        SupplierRepository.add(db, supplier)
        db.commit()
        db.refresh(supplier)
        return to_supplier_response(supplier)

    @staticmethod
    def update_supplier(
        db: Session,
        *,
        business_id: uuid.UUID,
        supplier_id: uuid.UUID,
        payload: SupplierUpdateRequest,
    ) -> SupplierResponse:
        supplier = SupplierRepository.get_by_id(db, business_id, supplier_id)
        if supplier is None:
            raise NotFoundError("Supplier not found")

        updates = payload.model_dump(exclude_unset=True)
        target_active = updates.get("is_active", supplier.is_active)
        target_phone = updates.get("phone", supplier.phone)

        if target_active and target_phone:
            conflict = SupplierRepository.find_active_by_phone(
                db, business_id, target_phone, exclude_supplier_id=supplier.id
            )
            if conflict is not None:
                raise ConflictError(
                    f"An active supplier with phone '{target_phone}' already exists"
                )

        for field, value in updates.items():
            setattr(supplier, field, value)

        SupplierRepository.save(db, supplier)
        db.commit()
        db.refresh(supplier)
        return to_supplier_response(supplier)
