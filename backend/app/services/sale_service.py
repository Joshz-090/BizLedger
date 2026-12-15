"""Business service for Sales, Backend Pricing/Tax Calculation, Payments, and Inventory Integration."""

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
from app.models.sales import Sale, SaleItem, SalePayment
from app.models.user import User
from app.repositories.partner_repository import CustomerRepository
from app.repositories.product_repository import ProductRepository
from app.repositories.sale_repository import SaleRepository
from app.schemas.sales import (
    InitialPaymentInput,
    SaleCancelRequest,
    SaleCreateRequest,
    SaleDraftUpdateRequest,
    SaleItemInput,
    SaleItemResponse,
    SalePaymentCreateRequest,
    SalePaymentResponse,
    SaleResponse,
    SalesSummaryResponse,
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


def to_sale_payment_response(payment: SalePayment) -> SalePaymentResponse:
    """Serialize ORM SalePayment."""
    sale = payment.sale
    return SalePaymentResponse(
        id=payment.id,
        business_id=payment.business_id,
        sale_id=payment.sale_id,
        financial_account_id=payment.financial_account_id,
        invoice_number=sale.invoice_number if sale else None,
        customer_name=sale.customer.name if sale and sale.customer else None,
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


def to_sale_response(sale: Sale) -> SaleResponse:
    """Serialize ORM Sale with line items and payments."""
    return SaleResponse(
        id=sale.id,
        business_id=sale.business_id,
        invoice_number=sale.invoice_number,
        customer_id=sale.customer_id,
        customer_name=sale.customer.name if sale.customer else None,
        sale_date=sale.sale_date,
        due_date=sale.due_date,
        status=sale.status,
        currency=sale.currency,
        subtotal=Decimal(sale.subtotal),
        discount_amount=Decimal(sale.discount_amount),
        tax_rate=Decimal(sale.tax_rate),
        tax_amount=Decimal(sale.tax_amount),
        grand_total=Decimal(sale.grand_total),
        amount_paid=Decimal(sale.amount_paid),
        outstanding_amount=Decimal(sale.outstanding_amount),
        payment_status=sale.payment_status,
        notes=sale.notes,
        created_by_user_id=sale.created_by_user_id,
        created_by_name=(
            sale.created_by.full_name or sale.created_by.email
            if sale.created_by
            else None
        ),
        completed_at=sale.completed_at,
        cancelled_at=sale.cancelled_at,
        cancellation_reason=sale.cancellation_reason,
        items=[
            SaleItemResponse(
                id=item.id,
                product_id=item.product_id,
                product_name_snapshot=item.product_name_snapshot,
                sku_snapshot=item.sku_snapshot,
                unit_snapshot=item.unit_snapshot,
                quantity=Decimal(item.quantity),
                unit_price=Decimal(item.unit_price),
                discount_amount=Decimal(item.discount_amount),
                tax_rate=Decimal(item.tax_rate),
                tax_amount=Decimal(item.tax_amount),
                line_subtotal=Decimal(item.line_subtotal),
                line_total=Decimal(item.line_total),
                unit_cost_snapshot=Decimal(item.unit_cost_snapshot),
                cogs_amount=Decimal(item.cogs_amount),
            )
            for item in sale.items
        ],
        payments=[to_sale_payment_response(p) for p in sale.payments],
        created_at=sale.created_at,
        updated_at=sale.updated_at,
    )


class SaleService:
    """Transactional workflow service for sales, payments, and stock integration."""

    @staticmethod
    def _validate_customer(
        db: Session, business_id: uuid.UUID, customer_id: uuid.UUID | None
    ) -> None:
        if customer_id is None:
            return
        customer = CustomerRepository.get_by_id(db, business_id, customer_id)
        if customer is None:
            raise NotFoundError("Selected customer does not exist in this business")
        if not customer.is_active:
            raise ValidationDomainError("Cannot create a sale for an inactive customer")

    @staticmethod
    def _build_computed_items_and_totals(
        db: Session,
        business_id: uuid.UUID,
        item_inputs: list[SaleItemInput],
        *,
        order_discount: Decimal,
        order_tax_rate: Decimal,
    ) -> tuple[list[SaleItem], Decimal, Decimal, Decimal, Decimal]:
        """Authoritatively resolve products and recalculate all line & header Decimal totals."""
        computed_items: list[SaleItem] = []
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
                    f"Cannot sell archived product '{product.name}'"
                )

            qty = _qty(Decimal(item_in.quantity))
            if qty <= Decimal("0"):
                raise ValidationDomainError("Item quantity must be positive")

            unit_price = _money(
                Decimal(item_in.unit_price)
                if item_in.unit_price is not None
                else Decimal(product.selling_price)
            )
            line_sub = _money(qty * unit_price)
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
                SaleItem(
                    business_id=business_id,
                    product_id=product.id,
                    product_name_snapshot=product.name,
                    sku_snapshot=product.sku,
                    unit_snapshot=product.unit,
                    quantity=qty,
                    unit_price=unit_price,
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
                "Invoice discount cannot exceed net item subtotal"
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
    def _apply_stock_out_for_sale(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        sale: Sale,
    ) -> Decimal:
        """Deduct inventory deterministically ordered by product_id and compute exact COGS."""
        sorted_items = sorted(sale.items, key=lambda item: str(item.product_id))
        total_cogs = Decimal("0.00")
        for item in sorted_items:
            product = ProductRepository.get_by_id(
                db, business.id, item.product_id, for_update=True
            )
            if product is None:
                raise NotFoundError("Product not found in this business")

            unit_cost = Decimal(product.weighted_avg_cost)
            if unit_cost <= Decimal("0") and Decimal(product.purchase_cost) > Decimal("0"):
                unit_cost = Decimal(product.purchase_cost)
            unit_cost = _money(unit_cost)
            item_cogs = _money(Decimal(item.quantity) * unit_cost)
            item.unit_cost_snapshot = unit_cost
            item.cogs_amount = item_cogs
            total_cogs += item_cogs

            InventoryService.record_stock_out(
                db,
                business=business,
                actor_user=actor_user,
                product_id=item.product_id,
                quantity=Decimal(item.quantity),
                movement_type="sale",
                unit_cost=unit_cost,
                reason=f"Sale {sale.invoice_number}",
                reference_type="sale",
                reference_id=sale.id,
                idempotency_key=f"sale:{sale.id}:item:{item.id}",
                auto_commit=False,
            )
        return _money(total_cogs)

    @staticmethod
    def _post_sale_completion_journal(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        sale: Sale,
        total_cogs: Decimal,
    ) -> None:
        net_revenue = _money(Decimal(sale.grand_total) - Decimal(sale.tax_amount))
        lines: list[JournalLineSpec] = []
        if Decimal(sale.grand_total) > Decimal("0"):
            lines.append(
                JournalLineSpec(
                    account_code="1100",
                    debit_amount=Decimal(sale.grand_total),
                    description=f"Receivable for sale {sale.invoice_number}",
                    partner_type="customer" if sale.customer_id else None,
                    partner_id=sale.customer_id,
                )
            )
        if net_revenue > Decimal("0"):
            lines.append(
                JournalLineSpec(
                    account_code="4000",
                    credit_amount=net_revenue,
                    description=f"Sales revenue {sale.invoice_number}",
                )
            )
        if Decimal(sale.tax_amount) > Decimal("0"):
            lines.append(
                JournalLineSpec(
                    account_code="2100",
                    credit_amount=Decimal(sale.tax_amount),
                    description=f"Sales tax collected {sale.invoice_number}",
                )
            )
        if total_cogs > Decimal("0"):
            lines.append(
                JournalLineSpec(
                    account_code="5000",
                    debit_amount=total_cogs,
                    description=f"COGS for {sale.invoice_number}",
                )
            )
            lines.append(
                JournalLineSpec(
                    account_code="1200",
                    credit_amount=total_cogs,
                    description=f"Inventory reduction for {sale.invoice_number}",
                )
            )
        if lines:
            AccountingService.post_system_journal(
                db,
                business=business,
                actor_user=actor_user,
                entry_date=sale.sale_date,
                description=f"Completed sale {sale.invoice_number}",
                lines=lines,
                source_type="sale",
                source_id=sale.id,
                source_event="sale_completed",
            )

    @staticmethod
    def _create_payment_internal(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        sale: Sale,
        amount: Decimal,
        payment_method: str,
        financial_account_id: uuid.UUID | None,
        payment_date: datetime | None,
        reference_number: str | None,
        notes: str | None,
        idempotency_key: str | None,
    ) -> SalePayment:
        business_id = business.id
        if sale.status != "completed":
            raise ValidationDomainError(
                "Payments can only be recorded against completed sales"
            )

        if idempotency_key:
            existing = SaleRepository.get_payment_by_idempotency_key(
                db, business_id, idempotency_key
            )
            if existing is not None:
                if existing.sale_id != sale.id:
                    raise ConflictError(
                        "Payment idempotency key already used for a different sale"
                    )
                return existing

        amt = _money(Decimal(amount))
        if amt <= Decimal("0"):
            raise ValidationDomainError("Payment amount must be greater than zero")

        outstanding = _money(Decimal(sale.outstanding_amount))
        if amt > outstanding:
            raise ValidationDomainError(
                f"Payment amount ({amt}) exceeds outstanding balance ({outstanding})"
            )

        fin_acc = AccountingService.resolve_financial_account(
            db,
            business,
            payment_method=payment_method,
            financial_account_id=financial_account_id,
            for_update=True,
        )
        pay_dt = payment_date or utc_now()

        payment = SalePayment(
            business_id=business_id,
            sale_id=sale.id,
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
        SaleRepository.add(db, payment)
        db.flush()

        AccountingService.adjust_account_balance(db, fin_acc, amt)
        AccountingService.post_system_journal(
            db,
            business=business,
            actor_user=actor_user,
            entry_date=pay_dt,
            description=f"Payment received for {sale.invoice_number}",
            lines=[
                JournalLineSpec(
                    account_id=fin_acc.coa_account_id,
                    debit_amount=amt,
                    description=f"Cash/bank receipt ({fin_acc.name})",
                ),
                JournalLineSpec(
                    account_code="1100",
                    credit_amount=amt,
                    description=f"Settle AR {sale.invoice_number}",
                    partner_type="customer" if sale.customer_id else None,
                    partner_id=sale.customer_id,
                ),
            ],
            source_type="sale_payment",
            source_id=payment.id,
            source_event="payment_posted",
        )

        new_paid = _money(Decimal(sale.amount_paid) + amt)
        new_outstanding = _money(Decimal(sale.grand_total) - new_paid)
        sale.amount_paid = new_paid
        sale.outstanding_amount = new_outstanding
        sale.payment_status = "paid" if new_outstanding == Decimal("0.00") else "partial"

        db.add(
            AuditLog(
                business_id=business_id,
                actor_user_id=actor_user.id,
                action="sale.payment_recorded",
                target_type="sale",
                target_id=sale.id,
                details_json=json.dumps(
                    {
                        "invoice_number": sale.invoice_number,
                        "payment_method": payment_method,
                        "financial_account_id": str(fin_acc.id),
                        "amount": str(amt),
                        "currency": sale.currency,
                    }
                ),
            )
        )
        return payment

    @staticmethod
    def list_sales(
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
    ) -> tuple[list[SaleResponse], int]:
        sales, total = SaleRepository.list_by_business(
            db,
            business_id,
            search=search,
            customer_id=customer_id,
            status=status,
            payment_status=payment_status,
            date_from=date_from,
            date_to=date_to,
            limit=limit,
            offset=offset,
        )
        return [to_sale_response(s) for s in sales], total

    @staticmethod
    def get_sale(
        db: Session, business_id: uuid.UUID, sale_id: uuid.UUID
    ) -> SaleResponse:
        sale = SaleRepository.get_by_id(db, business_id, sale_id)
        if sale is None:
            raise NotFoundError("Sale not found")
        return to_sale_response(sale)

    @staticmethod
    def create_sale(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: SaleCreateRequest,
    ) -> SaleResponse:
        if payload.idempotency_key:
            existing = SaleRepository.get_by_idempotency_key(
                db, business.id, payload.idempotency_key
            )
            if existing is not None:
                return to_sale_response(existing)

        if payload.status == "draft" and payload.initial_payment is not None:
            raise ValidationDomainError(
                "Payments cannot be recorded on a draft sale before completion"
            )

        SaleService._validate_customer(db, business.id, payload.customer_id)
        (
            items,
            subtotal,
            total_discount,
            total_tax,
            grand_total,
        ) = SaleService._build_computed_items_and_totals(
            db,
            business.id,
            payload.items,
            order_discount=payload.discount_amount,
            order_tax_rate=payload.tax_rate,
        )

        invoice_number = SaleRepository.next_invoice_number(db, business.id)
        now = utc_now()
        sale = Sale(
            business_id=business.id,
            invoice_number=invoice_number,
            customer_id=payload.customer_id,
            sale_date=payload.sale_date or now,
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
            completed_by_user_id=actor_user.id if payload.status == "completed" else None,
            completed_at=now if payload.status == "completed" else None,
            items=items,
        )
        SaleRepository.add(db, sale)
        db.flush()

        if payload.status == "completed":
            total_cogs = SaleService._apply_stock_out_for_sale(
                db, business=business, actor_user=actor_user, sale=sale
            )
            SaleService._post_sale_completion_journal(
                db,
                business=business,
                actor_user=actor_user,
                sale=sale,
                total_cogs=total_cogs,
            )
            if payload.initial_payment is not None:
                SaleService._create_payment_internal(
                    db,
                    business=business,
                    actor_user=actor_user,
                    sale=sale,
                    amount=payload.initial_payment.amount,
                    payment_method=payload.initial_payment.payment_method,
                    financial_account_id=payload.initial_payment.financial_account_id,
                    payment_date=payload.initial_payment.payment_date,
                    reference_number=payload.initial_payment.reference_number,
                    notes=payload.initial_payment.notes,
                    idempotency_key=payload.initial_payment.idempotency_key,
                )

        db.commit()
        refreshed = SaleRepository.get_by_id(db, business.id, sale.id)
        assert refreshed is not None
        return to_sale_response(refreshed)

    @staticmethod
    def update_draft_sale(
        db: Session,
        *,
        business: Business,
        sale_id: uuid.UUID,
        payload: SaleDraftUpdateRequest,
    ) -> SaleResponse:
        sale = SaleRepository.get_by_id(db, business.id, sale_id, for_update=True)
        if sale is None:
            raise NotFoundError("Sale not found")
        if sale.status != "draft":
            raise ConflictError("Only draft sales can be edited")

        if payload.clear_customer:
            sale.customer_id = None
        elif payload.customer_id is not None:
            SaleService._validate_customer(db, business.id, payload.customer_id)
            sale.customer_id = payload.customer_id

        if payload.sale_date is not None:
            sale.sale_date = payload.sale_date
        if payload.notes is not None:
            sale.notes = payload.notes

        item_inputs = (
            payload.items
            if payload.items is not None
            else [
                SaleItemInput(
                    product_id=it.product_id,
                    quantity=Decimal(it.quantity),
                    unit_price=Decimal(it.unit_price),
                    discount_amount=Decimal(it.discount_amount),
                    tax_rate=Decimal(it.tax_rate),
                )
                for it in sale.items
            ]
        )
        # Compute new items using either supplied order_discount/tax_rate or existing values
        line_disc_existing = sum(
            (Decimal(it.discount_amount) for it in sale.items), Decimal("0.00")
        )
        existing_order_disc = max(
            Decimal("0.00"), Decimal(sale.discount_amount) - line_disc_existing
        )
        order_discount = (
            payload.discount_amount
            if payload.discount_amount is not None
            else existing_order_disc
        )
        order_tax_rate = (
            payload.tax_rate if payload.tax_rate is not None else Decimal(sale.tax_rate)
        )

        (
            new_items,
            subtotal,
            total_discount,
            total_tax,
            grand_total,
        ) = SaleService._build_computed_items_and_totals(
            db,
            business.id,
            item_inputs,
            order_discount=order_discount,
            order_tax_rate=order_tax_rate,
        )

        SaleRepository.replace_draft_items(db, business.id, sale.id)
        db.flush()
        for new_item in new_items:
            new_item.sale_id = sale.id
            db.add(new_item)

        sale.subtotal = subtotal
        sale.discount_amount = total_discount
        sale.tax_rate = Decimal(order_tax_rate).quantize(RATE_Q, rounding=ROUND_HALF_UP)
        sale.tax_amount = total_tax
        sale.grand_total = grand_total
        sale.outstanding_amount = grand_total
        sale.payment_status = "paid" if grand_total == Decimal("0.00") else "unpaid"

        db.commit()
        refreshed = SaleRepository.get_by_id(db, business.id, sale.id)
        assert refreshed is not None
        return to_sale_response(refreshed)

    @staticmethod
    def complete_sale(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        sale_id: uuid.UUID,
        initial_payment: InitialPaymentInput | None = None,
    ) -> SaleResponse:
        sale = SaleRepository.get_by_id(db, business.id, sale_id, for_update=True)
        if sale is None:
            raise NotFoundError("Sale not found")
        if sale.status == "cancelled":
            raise ConflictError("Cancelled sales cannot be completed")
        if sale.status == "completed":
            raise ConflictError("Sale is already completed")

        sale.status = "completed"
        sale.completed_by_user_id = actor_user.id
        sale.completed_at = utc_now()

        total_cogs = SaleService._apply_stock_out_for_sale(
            db, business=business, actor_user=actor_user, sale=sale
        )
        SaleService._post_sale_completion_journal(
            db,
            business=business,
            actor_user=actor_user,
            sale=sale,
            total_cogs=total_cogs,
        )
        if initial_payment is not None:
            SaleService._create_payment_internal(
                db,
                business=business,
                actor_user=actor_user,
                sale=sale,
                amount=initial_payment.amount,
                payment_method=initial_payment.payment_method,
                financial_account_id=initial_payment.financial_account_id,
                payment_date=initial_payment.payment_date,
                reference_number=initial_payment.reference_number,
                notes=initial_payment.notes,
                idempotency_key=initial_payment.idempotency_key,
            )

        db.commit()
        refreshed = SaleRepository.get_by_id(db, business.id, sale.id)
        assert refreshed is not None
        return to_sale_response(refreshed)

    @staticmethod
    def cancel_sale(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        sale_id: uuid.UUID,
        payload: SaleCancelRequest,
    ) -> SaleResponse:
        sale = SaleRepository.get_by_id(db, business.id, sale_id, for_update=True)
        if sale is None:
            raise NotFoundError("Sale not found")
        if sale.status == "cancelled":
            raise ConflictError("Sale is already cancelled")

        was_completed = sale.status == "completed"
        now = utc_now()

        if was_completed:
            # Reverse inventory atomically in deterministic product order
            sorted_items = sorted(sale.items, key=lambda item: str(item.product_id))
            for item in sorted_items:
                InventoryService.record_stock_in(
                    db,
                    business=business,
                    actor_user=actor_user,
                    product_id=item.product_id,
                    quantity=Decimal(item.quantity),
                    movement_type="sale_return",
                    unit_cost=Decimal(item.unit_cost_snapshot),
                    reason=f"Sale cancellation {sale.invoice_number}: {payload.reason}",
                    reference_type="sale_cancellation",
                    reference_id=sale.id,
                    idempotency_key=f"sale_cancel:{sale.id}:item:{item.id}",
                    auto_commit=False,
                )

            # Reverse posted payments & their financial account balances and journal entries
            for payment in sale.payments:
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
                                db, fin_acc, -Decimal(payment.amount)
                            )
                    AccountingService.reverse_journal_by_source(
                        db,
                        business=business,
                        actor_user=actor_user,
                        source_type="sale_payment",
                        source_id=payment.id,
                        source_event="payment_posted",
                        reversal_event="payment_reversed",
                        reason=f"Sale cancelled: {payload.reason}",
                    )
                    payment.status = "reversed"
                    payment.reversed_by_user_id = actor_user.id
                    payment.reversed_at = now
                    payment.reversal_reason = f"Sale cancelled: {payload.reason}"

            AccountingService.reverse_journal_by_source(
                db,
                business=business,
                actor_user=actor_user,
                source_type="sale",
                source_id=sale.id,
                source_event="sale_completed",
                reversal_event="sale_cancelled",
                reason=payload.reason,
            )

        sale.status = "cancelled"
        sale.payment_status = "void"
        sale.amount_paid = Decimal("0.00")
        sale.outstanding_amount = Decimal("0.00")
        sale.cancelled_by_user_id = actor_user.id
        sale.cancelled_at = now
        sale.cancellation_reason = payload.reason

        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="sale.cancelled",
                target_type="sale",
                target_id=sale.id,
                details_json=json.dumps(
                    {
                        "invoice_number": sale.invoice_number,
                        "reason": payload.reason,
                    }
                ),
            )
        )

        db.commit()
        refreshed = SaleRepository.get_by_id(db, business.id, sale.id)
        assert refreshed is not None
        return to_sale_response(refreshed)

    @staticmethod
    def record_payment(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        sale_id: uuid.UUID,
        payload: SalePaymentCreateRequest,
    ) -> SalePaymentResponse:
        sale = SaleRepository.get_by_id(db, business.id, sale_id, for_update=True)
        if sale is None:
            raise NotFoundError("Sale not found")

        payment = SaleService._create_payment_internal(
            db,
            business=business,
            actor_user=actor_user,
            sale=sale,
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
        _ = payment.sale
        return to_sale_payment_response(payment)

    @staticmethod
    def list_sale_payments(
        db: Session, business_id: uuid.UUID, sale_id: uuid.UUID
    ) -> list[SalePaymentResponse]:
        sale = SaleRepository.get_by_id(db, business_id, sale_id)
        if sale is None:
            raise NotFoundError("Sale not found")
        rows = SaleRepository.list_payments_for_sale(db, business_id, sale_id)
        return [to_sale_payment_response(p) for p in rows]

    @staticmethod
    def get_summary(db: Session, business: Business) -> SalesSummaryResponse:
        rows = db.execute(
            select(
                Sale.status,
                func.count(Sale.id),
                func.coalesce(func.sum(Sale.grand_total), 0),
                func.coalesce(func.sum(Sale.amount_paid), 0),
                func.coalesce(func.sum(Sale.outstanding_amount), 0),
            )
            .where(Sale.business_id == business.id)
            .group_by(Sale.status)
        ).all()

        total_count = 0
        completed_count = 0
        draft_count = 0
        cancelled_count = 0
        revenue = Decimal("0.00")
        collected = Decimal("0.00")
        outstanding = Decimal("0.00")

        for st, cnt, gt, paid, out in rows:
            c = int(cnt or 0)
            total_count += c
            if st == "completed":
                completed_count = c
                revenue = _money(Decimal(gt or 0))
                collected = _money(Decimal(paid or 0))
                outstanding = _money(Decimal(out or 0))
            elif st == "draft":
                draft_count = c
            elif st == "cancelled":
                cancelled_count = c

        recent, _ = SaleRepository.list_by_business(
            db, business.id, limit=10, offset=0
        )
        return SalesSummaryResponse(
            business_id=business.id,
            currency=business.default_currency,
            total_sales_count=total_count,
            completed_sales_count=completed_count,
            draft_sales_count=draft_count,
            cancelled_sales_count=cancelled_count,
            total_revenue=revenue,
            total_collected=collected,
            total_outstanding=outstanding,
            recent_sales=[to_sale_response(s) for s in recent],
        )
