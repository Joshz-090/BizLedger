"""Business service for Purchases, Payments, Lifecycle Transitions, and Stock Integration."""

from datetime import datetime
from decimal import Decimal, ROUND_HALF_UP
import json
import uuid

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.exceptions import ConflictError, NotFoundError, ValidationDomainError
from app.database.base import utc_now
from app.models.business import AuditLog, Business
from app.models.finance import FinancialAccount
from app.models.purchases import Purchase, PurchaseItem, PurchasePayment
from app.models.user import User
from app.repositories.partner_repository import SupplierRepository
from app.repositories.product_repository import ProductRepository
from app.repositories.purchase_repository import PurchaseRepository
from app.schemas.purchases import (
    PurchaseCancelRequest,
    PurchaseCreateRequest,
    PurchaseItemInput,
    PurchaseItemResponse,
    PurchasePaymentCreateRequest,
    PurchasePaymentResponse,
    PurchaseResponse,
    PurchasesSummaryResponse,
    PurchaseStatusUpdateRequest,
)
from app.services.accounting_service import AccountingService, JournalLineSpec
from app.services.inventory_service import InventoryService

MONEY_Q = Decimal("0.01")
QTY_Q = Decimal("0.001")
RATE_Q = Decimal("0.0001")


def _money(val: Decimal) -> Decimal:
    return val.quantize(MONEY_Q, rounding=ROUND_HALF_UP)


def _qty(val: Decimal) -> Decimal:
    return val.quantize(QTY_Q, rounding=ROUND_HALF_UP)


def to_purchase_payment_response(payment: PurchasePayment) -> PurchasePaymentResponse:
    """Serialize ORM PurchasePayment."""
    purchase = payment.purchase
    return PurchasePaymentResponse(
        id=payment.id,
        business_id=payment.business_id,
        purchase_id=payment.purchase_id,
        financial_account_id=payment.financial_account_id,
        reference_number_doc=purchase.reference_number if purchase else None,
        supplier_name=purchase.supplier.name if purchase and purchase.supplier else None,
        amount=Decimal(payment.amount),
        payment_method=payment.payment_method,
        payment_date=payment.payment_date,
        reference_number=payment.reference_number,
        notes=payment.notes,
        status=payment.status,
        idempotency_key=payment.idempotency_key,
        recorded_by_user_id=payment.recorded_by_user_id,
        recorded_by_name=(
            payment.recorded_by.full_name or payment.recorded_by.email
            if payment.recorded_by
            else None
        ),
        reversed_at=payment.reversed_at,
        reversal_reason=payment.reversal_reason,
        created_at=payment.created_at,
    )


def to_purchase_response(purchase: Purchase) -> PurchaseResponse:
    """Serialize ORM Purchase with items and payments."""
    return PurchaseResponse(
        id=purchase.id,
        business_id=purchase.business_id,
        reference_number=purchase.reference_number,
        supplier_id=purchase.supplier_id,
        supplier_name=purchase.supplier.name if purchase.supplier else None,
        purchase_date=purchase.purchase_date,
        due_date=purchase.due_date,
        status=purchase.status,
        currency=purchase.currency,
        subtotal=Decimal(purchase.subtotal),
        discount_amount=Decimal(purchase.discount_amount),
        tax_rate=Decimal(purchase.tax_rate),
        tax_amount=Decimal(purchase.tax_amount),
        grand_total=Decimal(purchase.grand_total),
        amount_paid=Decimal(purchase.amount_paid),
        outstanding_amount=Decimal(purchase.outstanding_amount),
        payment_status=purchase.payment_status,
        notes=purchase.notes,
        created_by_user_id=purchase.created_by_user_id,
        created_by_name=(
            purchase.created_by.full_name or purchase.created_by.email
            if purchase.created_by
            else None
        ),
        ordered_at=purchase.ordered_at,
        received_at=purchase.received_at,
        cancelled_at=purchase.cancelled_at,
        cancellation_reason=purchase.cancellation_reason,
        items=[
            PurchaseItemResponse(
                id=it.id,
                product_id=it.product_id,
                product_name_snapshot=it.product_name_snapshot,
                sku_snapshot=it.sku_snapshot,
                unit_snapshot=it.unit_snapshot,
                quantity=Decimal(it.quantity),
                unit_cost=Decimal(it.unit_cost),
                discount_amount=Decimal(it.discount_amount),
                tax_rate=Decimal(it.tax_rate),
                tax_amount=Decimal(it.tax_amount),
                line_subtotal=Decimal(it.line_subtotal),
                line_total=Decimal(it.line_total),
            )
            for it in purchase.items
        ],
        payments=[to_purchase_payment_response(p) for p in purchase.payments],
        created_at=purchase.created_at,
        updated_at=purchase.updated_at,
    )


class PurchaseService:
    """Transactional workflow service for inventory purchases and supplier payments."""

    @staticmethod
    def _validate_supplier(
        db: Session, business_id: uuid.UUID, supplier_id: uuid.UUID | None
    ) -> None:
        if supplier_id is None:
            return
        supplier = SupplierRepository.get_by_id(db, business_id, supplier_id)
        if supplier is None:
            raise NotFoundError("Selected supplier does not exist in this business")
        if not supplier.is_active:
            raise ValidationDomainError(
                "Cannot create a purchase for an inactive supplier"
            )

    @staticmethod
    def _build_computed_items_and_totals(
        db: Session,
        business_id: uuid.UUID,
        item_inputs: list[PurchaseItemInput],
        *,
        order_discount: Decimal,
        order_tax_rate: Decimal,
    ) -> tuple[list[PurchaseItem], Decimal, Decimal, Decimal, Decimal]:
        computed_items: list[PurchaseItem] = []
        subtotal = Decimal("0.00")
        line_discounts_sum = Decimal("0.00")
        line_taxes_sum = Decimal("0.00")

        for item_in in item_inputs:
            product = ProductRepository.get_by_id(db, business_id, item_in.product_id)
            if product is None:
                raise NotFoundError(
                    f"Product {item_in.product_id} does not exist in this business"
                )
            if product.is_archived:
                raise ValidationDomainError(
                    f"Cannot purchase archived product '{product.name}'"
                )

            qty = _qty(Decimal(item_in.quantity))
            if qty <= Decimal("0"):
                raise ValidationDomainError("Item quantity must be positive")

            unit_cost = _money(
                Decimal(item_in.unit_cost)
                if item_in.unit_cost is not None
                else Decimal(product.purchase_cost)
            )
            line_sub = _money(qty * unit_cost)
            line_disc = _money(Decimal(item_in.discount_amount))
            if line_disc > line_sub:
                raise ValidationDomainError(
                    f"Line discount cannot exceed line subtotal for '{product.name}'"
                )

            taxable_line = line_sub - line_disc
            line_tax_rate = Decimal(item_in.tax_rate).quantize(
                RATE_Q, rounding=ROUND_HALF_UP
            )
            line_tax = _money(taxable_line * (line_tax_rate / Decimal("100")))
            line_total = _money(taxable_line + line_tax)

            subtotal += line_sub
            line_discounts_sum += line_disc
            line_taxes_sum += line_tax

            computed_items.append(
                PurchaseItem(
                    business_id=business_id,
                    product_id=product.id,
                    product_name_snapshot=product.name,
                    sku_snapshot=product.sku,
                    unit_snapshot=product.unit,
                    quantity=qty,
                    unit_cost=unit_cost,
                    discount_amount=line_disc,
                    tax_rate=line_tax_rate,
                    tax_amount=line_tax,
                    line_subtotal=line_sub,
                    line_total=line_total,
                )
            )

        subtotal = _money(subtotal)
        order_disc = _money(order_discount)
        net_after_line_disc = subtotal - line_discounts_sum
        if order_disc > net_after_line_disc:
            raise ValidationDomainError(
                "Purchase discount cannot exceed net item subtotal"
            )

        total_discount = _money(line_discounts_sum + order_disc)
        taxable_order_base = _money(net_after_line_disc - order_disc)
        header_tax_rate = Decimal(order_tax_rate).quantize(
            RATE_Q, rounding=ROUND_HALF_UP
        )
        header_tax = (
            _money(taxable_order_base * (header_tax_rate / Decimal("100")))
            if header_tax_rate > Decimal("0")
            else Decimal("0.00")
        )
        total_tax = _money(line_taxes_sum + header_tax)
        grand_total = _money(subtotal - total_discount + total_tax)

        return computed_items, subtotal, total_discount, total_tax, grand_total

    @staticmethod
    def _apply_stock_in_for_purchase(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        purchase: Purchase,
    ) -> None:
        """Increase inventory deterministically ordered by product_id on purchase receipt."""
        sorted_items = sorted(purchase.items, key=lambda item: str(item.product_id))
        for item in sorted_items:
            InventoryService.record_stock_in(
                db,
                business=business,
                actor_user=actor_user,
                product_id=item.product_id,
                quantity=Decimal(item.quantity),
                movement_type="purchase",
                unit_cost=Decimal(item.unit_cost),
                reason=f"Purchase received {purchase.reference_number}",
                reference_type="purchase",
                reference_id=purchase.id,
                idempotency_key=f"purchase:{purchase.id}:item:{item.id}",
                auto_commit=False,
            )

    @staticmethod
    def _post_purchase_received_journal(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        purchase: Purchase,
    ) -> None:
        inventory_cost = _money(
            Decimal(purchase.grand_total) - Decimal(purchase.tax_amount)
        )
        lines: list[JournalLineSpec] = []
        if inventory_cost > Decimal("0"):
            lines.append(
                JournalLineSpec(
                    account_code="1200",
                    debit_amount=inventory_cost,
                    description=f"Inventory received {purchase.reference_number}",
                )
            )
        if Decimal(purchase.tax_amount) > Decimal("0"):
            lines.append(
                JournalLineSpec(
                    account_code="2100",
                    debit_amount=Decimal(purchase.tax_amount),
                    description=f"Purchase input tax {purchase.reference_number}",
                )
            )
        if Decimal(purchase.grand_total) > Decimal("0"):
            lines.append(
                JournalLineSpec(
                    account_code="2000",
                    credit_amount=Decimal(purchase.grand_total),
                    description=f"Payable for purchase {purchase.reference_number}",
                    partner_type="supplier",
                    partner_id=purchase.supplier_id,
                )
            )
        if lines:
            AccountingService.post_system_journal(
                db,
                business=business,
                actor_user=actor_user,
                entry_date=purchase.purchase_date,
                description=f"Received purchase {purchase.reference_number}",
                lines=lines,
                source_type="purchase",
                source_id=purchase.id,
                source_event="purchase_received",
            )

    @staticmethod
    def _create_payment_internal(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        purchase: Purchase,
        amount: Decimal,
        payment_method: str,
        financial_account_id: uuid.UUID | None,
        payment_date: datetime | None,
        reference_number: str | None,
        notes: str | None,
        idempotency_key: str | None,
    ) -> PurchasePayment:
        business_id = business.id
        if purchase.status == "cancelled":
            raise ValidationDomainError(
                "Cannot record payment on a cancelled purchase"
            )
        if purchase.status == "draft":
            raise ValidationDomainError(
                "Order or receive the purchase before recording payments"
            )

        if idempotency_key:
            existing = PurchaseRepository.get_payment_by_idempotency_key(
                db, business_id, idempotency_key
            )
            if existing is not None:
                if existing.purchase_id != purchase.id:
                    raise ConflictError(
                        "Payment idempotency key already used for a different purchase"
                    )
                return existing

        amt = _money(Decimal(amount))
        if amt <= Decimal("0"):
            raise ValidationDomainError("Payment amount must be greater than zero")

        outstanding = _money(Decimal(purchase.outstanding_amount))
        if amt > outstanding:
            raise ValidationDomainError(
                f"Payment amount ({amt}) exceeds outstanding payable ({outstanding})"
            )

        fin_acc = AccountingService.resolve_financial_account(
            db,
            business,
            payment_method=payment_method,
            financial_account_id=financial_account_id,
            for_update=True,
        )
        pay_dt = payment_date or utc_now()

        payment = PurchasePayment(
            business_id=business_id,
            purchase_id=purchase.id,
            financial_account_id=fin_acc.id,
            amount=amt,
            payment_method=payment_method,
            payment_date=pay_dt,
            reference_number=reference_number,
            notes=notes,
            status="posted",
            idempotency_key=idempotency_key,
            recorded_by_user_id=actor_user.id,
        )
        PurchaseRepository.add(db, payment)
        db.flush()

        AccountingService.adjust_account_balance(db, fin_acc, -amt)
        AccountingService.post_system_journal(
            db,
            business=business,
            actor_user=actor_user,
            entry_date=pay_dt,
            description=f"Supplier payment for {purchase.reference_number}",
            lines=[
                JournalLineSpec(
                    account_code="2000",
                    debit_amount=amt,
                    description=f"Settle AP {purchase.reference_number}",
                    partner_type="supplier",
                    partner_id=purchase.supplier_id,
                ),
                JournalLineSpec(
                    account_id=fin_acc.coa_account_id,
                    credit_amount=amt,
                    description=f"Cash/bank payment ({fin_acc.name})",
                ),
            ],
            source_type="purchase_payment",
            source_id=payment.id,
            source_event="payment_posted",
        )

        new_paid = _money(Decimal(purchase.amount_paid) + amt)
        new_outstanding = _money(Decimal(purchase.grand_total) - new_paid)
        purchase.amount_paid = new_paid
        purchase.outstanding_amount = new_outstanding
        purchase.payment_status = (
            "paid" if new_outstanding == Decimal("0.00") else "partial"
        )

        db.add(
            AuditLog(
                business_id=business_id,
                actor_user_id=actor_user.id,
                action="purchase.payment_recorded",
                target_type="purchase",
                target_id=purchase.id,
                details_json=json.dumps(
                    {
                        "reference_number": purchase.reference_number,
                        "payment_method": payment_method,
                        "financial_account_id": str(fin_acc.id),
                        "amount": str(amt),
                        "currency": purchase.currency,
                    }
                ),
            )
        )
        return payment

    @staticmethod
    def list_purchases(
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
    ) -> tuple[list[PurchaseResponse], int]:
        purchases, total = PurchaseRepository.list_by_business(
            db,
            business_id,
            search=search,
            supplier_id=supplier_id,
            status=status,
            payment_status=payment_status,
            date_from=date_from,
            date_to=date_to,
            limit=limit,
            offset=offset,
        )
        return [to_purchase_response(p) for p in purchases], total

    @staticmethod
    def get_purchase(
        db: Session, business_id: uuid.UUID, purchase_id: uuid.UUID
    ) -> PurchaseResponse:
        purchase = PurchaseRepository.get_by_id(db, business_id, purchase_id)
        if purchase is None:
            raise NotFoundError("Purchase not found")
        return to_purchase_response(purchase)

    @staticmethod
    def create_purchase(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: PurchaseCreateRequest,
    ) -> PurchaseResponse:
        if payload.idempotency_key:
            existing = PurchaseRepository.get_by_idempotency_key(
                db, business.id, payload.idempotency_key
            )
            if existing is not None:
                return to_purchase_response(existing)

        if payload.status == "draft" and payload.initial_payment is not None:
            raise ValidationDomainError(
                "Payments cannot be recorded on a draft purchase"
            )

        PurchaseService._validate_supplier(db, business.id, payload.supplier_id)
        (
            items,
            subtotal,
            total_discount,
            total_tax,
            grand_total,
        ) = PurchaseService._build_computed_items_and_totals(
            db,
            business.id,
            payload.items,
            order_discount=payload.discount_amount,
            order_tax_rate=payload.tax_rate,
        )

        ref_num = PurchaseRepository.next_reference_number(db, business.id)
        now = utc_now()
        purchase = Purchase(
            business_id=business.id,
            reference_number=ref_num,
            supplier_id=payload.supplier_id,
            purchase_date=payload.purchase_date or now,
            due_date=payload.due_date,
            status=payload.status,
            currency=business.default_currency,
            subtotal=subtotal,
            discount_amount=total_discount,
            tax_rate=Decimal(payload.tax_rate).quantize(RATE_Q, rounding=ROUND_HALF_UP),
            tax_amount=total_tax,
            grand_total=grand_total,
            amount_paid=Decimal("0.00"),
            outstanding_amount=grand_total,
            payment_status="paid" if grand_total == Decimal("0.00") else "unpaid",
            notes=payload.notes,
            idempotency_key=payload.idempotency_key,
            created_by_user_id=actor_user.id,
            ordered_at=now if payload.status in {"ordered", "received"} else None,
            received_by_user_id=actor_user.id if payload.status == "received" else None,
            received_at=now if payload.status == "received" else None,
            items=items,
        )
        PurchaseRepository.add(db, purchase)
        db.flush()

        if payload.status == "received":
            PurchaseService._apply_stock_in_for_purchase(
                db, business=business, actor_user=actor_user, purchase=purchase
            )
            PurchaseService._post_purchase_received_journal(
                db, business=business, actor_user=actor_user, purchase=purchase
            )

        if payload.initial_payment is not None:
            PurchaseService._create_payment_internal(
                db,
                business=business,
                actor_user=actor_user,
                purchase=purchase,
                amount=payload.initial_payment.amount,
                payment_method=payload.initial_payment.payment_method,
                financial_account_id=payload.initial_payment.financial_account_id,
                payment_date=payload.initial_payment.payment_date,
                reference_number=payload.initial_payment.reference_number,
                notes=payload.initial_payment.notes,
                idempotency_key=payload.initial_payment.idempotency_key,
            )

        db.commit()
        refreshed = PurchaseRepository.get_by_id(db, business.id, purchase.id)
        assert refreshed is not None
        return to_purchase_response(refreshed)

    @staticmethod
    def update_status(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        purchase_id: uuid.UUID,
        payload: PurchaseStatusUpdateRequest,
    ) -> PurchaseResponse:
        purchase = PurchaseRepository.get_by_id(
            db, business.id, purchase_id, for_update=True
        )
        if purchase is None:
            raise NotFoundError("Purchase not found")

        if purchase.status == "cancelled":
            raise ConflictError("Cancelled purchases cannot change status")
        if purchase.status == "received":
            raise ConflictError("Purchase has already been received")
        if purchase.status == "ordered" and payload.status == "ordered":
            raise ConflictError("Purchase is already marked ordered")

        now = utc_now()
        if payload.status == "ordered":
            purchase.status = "ordered"
            purchase.ordered_at = now
        elif payload.status == "received":
            purchase.status = "received"
            if purchase.ordered_at is None:
                purchase.ordered_at = now
            purchase.received_by_user_id = actor_user.id
            purchase.received_at = now
            PurchaseService._apply_stock_in_for_purchase(
                db, business=business, actor_user=actor_user, purchase=purchase
            )
            PurchaseService._post_purchase_received_journal(
                db, business=business, actor_user=actor_user, purchase=purchase
            )

        if payload.initial_payment is not None:
            PurchaseService._create_payment_internal(
                db,
                business=business,
                actor_user=actor_user,
                purchase=purchase,
                amount=payload.initial_payment.amount,
                payment_method=payload.initial_payment.payment_method,
                financial_account_id=payload.initial_payment.financial_account_id,
                payment_date=payload.initial_payment.payment_date,
                reference_number=payload.initial_payment.reference_number,
                notes=payload.initial_payment.notes,
                idempotency_key=payload.initial_payment.idempotency_key,
            )

        db.commit()
        refreshed = PurchaseRepository.get_by_id(db, business.id, purchase.id)
        assert refreshed is not None
        return to_purchase_response(refreshed)

    @staticmethod
    def cancel_purchase(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        purchase_id: uuid.UUID,
        payload: PurchaseCancelRequest,
    ) -> PurchaseResponse:
        purchase = PurchaseRepository.get_by_id(
            db, business.id, purchase_id, for_update=True
        )
        if purchase is None:
            raise NotFoundError("Purchase not found")
        if purchase.status == "cancelled":
            raise ConflictError("Purchase is already cancelled")

        was_received = purchase.status == "received"
        now = utc_now()

        if was_received:
            sorted_items = sorted(purchase.items, key=lambda item: str(item.product_id))
            for item in sorted_items:
                InventoryService.record_stock_out(
                    db,
                    business=business,
                    actor_user=actor_user,
                    product_id=item.product_id,
                    quantity=Decimal(item.quantity),
                    movement_type="purchase_return",
                    unit_cost=Decimal(item.unit_cost),
                    reason=f"Purchase cancellation {purchase.reference_number}: {payload.reason}",
                    reference_type="purchase_cancellation",
                    reference_id=purchase.id,
                    idempotency_key=f"purchase_cancel:{purchase.id}:item:{item.id}",
                    auto_commit=False,
                )
            AccountingService.reverse_journal_by_source(
                db,
                business=business,
                actor_user=actor_user,
                source_type="purchase",
                source_id=purchase.id,
                source_event="purchase_received",
                reversal_event="purchase_cancelled",
                reason=payload.reason,
            )

        for payment in purchase.payments:
            if payment.status == "posted":
                if payment.financial_account_id is not None:
                    fin_acc = db.scalar(
                        select(FinancialAccount)
                        .where(
                            FinancialAccount.id == payment.financial_account_id,
                            FinancialAccount.business_id == business.id,
                        )
                        .with_for_update()
                    )
                    if fin_acc is not None:
                        AccountingService.adjust_account_balance(
                            db, fin_acc, Decimal(payment.amount)
                        )
                AccountingService.reverse_journal_by_source(
                    db,
                    business=business,
                    actor_user=actor_user,
                    source_type="purchase_payment",
                    source_id=payment.id,
                    source_event="payment_posted",
                    reversal_event="payment_reversed",
                    reason=f"Purchase cancelled: {payload.reason}",
                )
                payment.status = "reversed"
                payment.reversed_by_user_id = actor_user.id
                payment.reversed_at = now
                payment.reversal_reason = f"Purchase cancelled: {payload.reason}"

        purchase.status = "cancelled"
        purchase.payment_status = "void"
        purchase.amount_paid = Decimal("0.00")
        purchase.outstanding_amount = Decimal("0.00")
        purchase.cancelled_by_user_id = actor_user.id
        purchase.cancelled_at = now
        purchase.cancellation_reason = payload.reason

        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="purchase.cancelled",
                target_type="purchase",
                target_id=purchase.id,
                details_json=json.dumps(
                    {
                        "reference_number": purchase.reference_number,
                        "reason": payload.reason,
                    }
                ),
            )
        )

        db.commit()
        refreshed = PurchaseRepository.get_by_id(db, business.id, purchase.id)
        assert refreshed is not None
        return to_purchase_response(refreshed)

    @staticmethod
    def record_payment(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        purchase_id: uuid.UUID,
        payload: PurchasePaymentCreateRequest,
    ) -> PurchasePaymentResponse:
        purchase = PurchaseRepository.get_by_id(
            db, business.id, purchase_id, for_update=True
        )
        if purchase is None:
            raise NotFoundError("Purchase not found")

        payment = PurchaseService._create_payment_internal(
            db,
            business=business,
            actor_user=actor_user,
            purchase=purchase,
            amount=payload.amount,
            payment_method=payload.payment_method,
            financial_account_id=payload.financial_account_id,
            payment_date=payload.payment_date,
            reference_number=payload.reference_number,
            notes=payload.notes,
            idempotency_key=payload.idempotency_key,
        )
        db.commit()
        db.refresh(payment)
        _ = payment.recorded_by
        _ = payment.purchase
        return to_purchase_payment_response(payment)

    @staticmethod
    def list_purchase_payments(
        db: Session, business_id: uuid.UUID, purchase_id: uuid.UUID
    ) -> list[PurchasePaymentResponse]:
        purchase = PurchaseRepository.get_by_id(db, business_id, purchase_id)
        if purchase is None:
            raise NotFoundError("Purchase not found")
        rows = PurchaseRepository.list_payments_for_purchase(
            db, business_id, purchase_id
        )
        return [to_purchase_payment_response(p) for p in rows]

    @staticmethod
    def get_summary(db: Session, business: Business) -> PurchasesSummaryResponse:
        rows = db.execute(
            select(
                Purchase.status,
                func.count(Purchase.id),
                func.coalesce(func.sum(Purchase.grand_total), 0),
                func.coalesce(func.sum(Purchase.amount_paid), 0),
                func.coalesce(func.sum(Purchase.outstanding_amount), 0),
            )
            .where(Purchase.business_id == business.id)
            .group_by(Purchase.status)
        ).all()

        total_count = 0
        received_count = 0
        ordered_count = 0
        draft_count = 0
        purchased_val = Decimal("0.00")
        paid_val = Decimal("0.00")
        outstanding_val = Decimal("0.00")

        for st, cnt, gt, paid, out in rows:
            c = int(cnt or 0)
            total_count += c
            if st == "received":
                received_count = c
                purchased_val += Decimal(gt or 0)
                paid_val += Decimal(paid or 0)
                outstanding_val += Decimal(out or 0)
            elif st == "ordered":
                ordered_count = c
                paid_val += Decimal(paid or 0)
                outstanding_val += Decimal(out or 0)
            elif st == "draft":
                draft_count = c

        recent, _ = PurchaseRepository.list_by_business(
            db, business.id, limit=10, offset=0
        )
        return PurchasesSummaryResponse(
            business_id=business.id,
            currency=business.default_currency,
            total_purchases_count=total_count,
            received_purchases_count=received_count,
            ordered_purchases_count=ordered_count,
            draft_purchases_count=draft_count,
            total_purchased_value=_money(purchased_val),
            total_paid=_money(paid_val),
            total_outstanding=_money(outstanding_val),
            recent_purchases=[to_purchase_response(p) for p in recent],
        )
