"""Phase 3 Financial Management Services: Accounts, Transfers, Income, Expenses, Debt Statements & Adjustments."""

from datetime import date, datetime, time, timedelta, timezone
from decimal import Decimal, ROUND_HALF_UP
import json
import uuid
from zoneinfo import ZoneInfo

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, joinedload

from app.core.exceptions import ConflictError, NotFoundError, ValidationDomainError
from app.database.base import utc_now
from app.models.accounting import ChartOfAccount, JournalEntry, JournalEntryLine
from app.models.business import AuditLog, Business
from app.models.finance import (
    AccountTransfer,
    CashClosing,
    ExpenseCategory,
    ExpensePayment,
    ExpenseRecord,
    FinancialAccount,
    FinancialAdjustment,
    IncomeCategory,
    IncomeRecord,
)
from app.models.partners import Customer, Supplier
from app.models.purchases import Purchase, PurchasePayment
from app.models.sales import Sale, SalePayment
from app.models.user import User
from app.schemas.finance import (
    AccountLedgerEntryResponse,
    AccountTransferCreateRequest,
    AccountTransferResponse,
    CashClosingCreateRequest,
    CashClosingPreviewResponse,
    CashClosingResponse,
    DebtAgingBucket,
    DebtAgingReportResponse,
    ExpenseCategoryCreateRequest,
    ExpenseCategoryResponse,
    ExpenseCreateRequest,
    ExpensePaymentCreateRequest,
    ExpensePaymentResponse,
    ExpenseResponse,
    ExpenseUpdateRequest,
    FinanceSummaryResponse,
    FinancialAccountCreateRequest,
    FinancialAccountResponse,
    FinancialAccountUpdateRequest,
    FinancialAdjustmentCreateRequest,
    FinancialAdjustmentResponse,
    IncomeCategoryCreateRequest,
    IncomeCategoryResponse,
    IncomeCreateRequest,
    IncomeResponse,
    IncomeUpdateRequest,
    PartnerAgingRow,
    PartnerDebtStatementLine,
    PartnerDebtStatementResponse,
)
from app.services.accounting_service import AccountingService, JournalLineSpec

MONEY_Q = Decimal("0.01")


def _money(val: Decimal) -> Decimal:
    return val.quantize(MONEY_Q, rounding=ROUND_HALF_UP)


def _next_seq_ref(
    db: Session,
    model_cls: type,
    col_attr,
    business_id: uuid.UUID,
    prefix: str,
) -> str:
    db.scalar(select(Business.id).where(Business.id == business_id).with_for_update())
    cnt = int(
        db.scalar(select(func.count(model_cls.id)).where(model_cls.business_id == business_id))
        or 0
    )
    seq = cnt + 1
    while True:
        ref = f"{prefix}-{seq:05d}"
        exists = db.scalar(
            select(model_cls.id).where(
                model_cls.business_id == business_id, col_attr == ref
            )
        )
        if exists is None:
            return ref
        seq += 1


def _to_income_response(rec: IncomeRecord) -> IncomeResponse:
    return IncomeResponse(
        id=rec.id,
        business_id=rec.business_id,
        reference_number=rec.reference_number,
        category_id=rec.category_id,
        category_name=rec.category.name if rec.category else None,
        financial_account_id=rec.financial_account_id,
        financial_account_name=(
            rec.financial_account.name if rec.financial_account else None
        ),
        description=rec.description,
        amount=Decimal(rec.amount),
        currency=rec.currency,
        income_date=rec.income_date,
        payment_method=rec.payment_method,
        external_reference=rec.external_reference,
        notes=rec.notes,
        attachment_url=rec.attachment_url,
        status=rec.status,
        journal_entry_id=rec.journal_entry_id,
        created_at=rec.created_at,
    )


def _to_expense_response(rec: ExpenseRecord) -> ExpenseResponse:
    return ExpenseResponse(
        id=rec.id,
        business_id=rec.business_id,
        reference_number=rec.reference_number,
        category_id=rec.category_id,
        category_name=rec.category.name if rec.category else None,
        financial_account_id=rec.financial_account_id,
        financial_account_name=(
            rec.financial_account.name if rec.financial_account else None
        ),
        supplier_id=rec.supplier_id,
        payee_name=rec.payee_name or (rec.supplier.name if rec.supplier else None),
        description=rec.description,
        amount=Decimal(rec.amount),
        amount_paid=Decimal(rec.amount_paid),
        outstanding_amount=Decimal(rec.outstanding_amount),
        currency=rec.currency,
        expense_date=rec.expense_date,
        due_date=rec.due_date,
        payment_method=rec.payment_method,
        payment_status=rec.payment_status,
        status=rec.status,
        external_reference=rec.external_reference,
        notes=rec.notes,
        attachment_url=rec.attachment_url,
        journal_entry_id=rec.journal_entry_id,
        payments=[
            ExpensePaymentResponse(
                id=p.id,
                expense_id=p.expense_id,
                financial_account_id=p.financial_account_id,
                amount=Decimal(p.amount),
                payment_method=p.payment_method,
                payment_date=p.payment_date,
                reference_number=p.reference_number,
                notes=p.notes,
                status=p.status,
                created_at=p.created_at,
            )
            for p in rec.payments
        ],
        created_at=rec.created_at,
    )


class FinanceService:
    """Centralized financial accounts, transfers, income, expenses, debt statements & adjustments."""

    # --- Financial Accounts & Transfers ---

    @staticmethod
    def list_accounts(
        db: Session, business: Business, *, include_inactive: bool = False
    ) -> list[FinancialAccountResponse]:
        filters = [FinancialAccount.business_id == business.id]
        if not include_inactive:
            filters.append(FinancialAccount.is_active.is_(True))
        rows = list(
            db.scalars(
                select(FinancialAccount)
                .where(*filters)
                .order_by(FinancialAccount.is_default.desc(), FinancialAccount.name.asc())
            ).all()
        )
        if not rows:
            AccountingService.ensure_business_defaults(db, business)
            db.commit()
            rows = list(
                db.scalars(
                    select(FinancialAccount)
                    .where(*filters)
                    .order_by(FinancialAccount.is_default.desc(), FinancialAccount.name.asc())
                ).all()
            )
        return [FinancialAccountResponse.model_validate(r) for r in rows]

    @staticmethod
    def create_account(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: FinancialAccountCreateRequest,
    ) -> FinancialAccountResponse:
        coa_map = AccountingService.ensure_business_defaults(
            db, business, actor_user=actor_user
        )
        dup = db.scalar(
            select(FinancialAccount).where(
                FinancialAccount.business_id == business.id,
                FinancialAccount.is_active.is_(True),
                func.lower(FinancialAccount.name) == payload.name.lower(),
            )
        )
        if dup is not None:
            raise ConflictError(f"Active account '{payload.name}' already exists")

        coa_code = {
            "cash": "1010",
            "bank": "1020",
            "mobile_money": "1030",
            "other": "1020",
        }[payload.account_type]

        opening = _money(payload.opening_balance)
        acc = FinancialAccount(
            business_id=business.id,
            coa_account_id=coa_map[coa_code].id,
            name=payload.name,
            account_type=payload.account_type,
            currency=business.default_currency,
            opening_balance=opening,
            current_balance=opening,
            is_default=payload.is_default,
            is_active=True,
            notes=payload.notes,
            created_by_user_id=actor_user.id,
        )
        db.add(acc)
        db.flush()

        if opening > Decimal("0.00"):
            AccountingService.post_system_journal(
                db,
                business=business,
                actor_user=actor_user,
                entry_date=utc_now(),
                description=f"Opening balance for {acc.name}",
                lines=[
                    JournalLineSpec(
                        account_id=acc.coa_account_id,
                        debit_amount=opening,
                        description=f"Opening balance ({acc.name})",
                    ),
                    JournalLineSpec(
                        account_code="3000",
                        credit_amount=opening,
                        description=f"Owner capital opening ({acc.name})",
                    ),
                ],
                source_type="opening_balance",
                source_id=acc.id,
                source_event="account_opened",
            )

        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="finance.account_created",
                target_type="financial_account",
                target_id=acc.id,
                details_json=json.dumps({"name": acc.name, "opening": str(opening)}),
            )
        )
        db.commit()
        db.refresh(acc)
        return FinancialAccountResponse.model_validate(acc)

    @staticmethod
    def update_account(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        account_id: uuid.UUID,
        payload: FinancialAccountUpdateRequest,
    ) -> FinancialAccountResponse:
        acc = db.scalar(
            select(FinancialAccount).where(
                FinancialAccount.id == account_id,
                FinancialAccount.business_id == business.id,
            )
        )
        if acc is None:
            raise NotFoundError("Financial account not found")
        updates = payload.model_dump(exclude_unset=True)
        for k, v in updates.items():
            setattr(acc, k, v)
        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="finance.account_updated",
                target_type="financial_account",
                target_id=acc.id,
                details_json=json.dumps(list(updates.keys())),
            )
        )
        db.commit()
        db.refresh(acc)
        return FinancialAccountResponse.model_validate(acc)

    @staticmethod
    def get_account_ledger(
        db: Session,
        business: Business,
        account_id: uuid.UUID,
        *,
        limit: int = 50,
        offset: int = 0,
    ) -> list[AccountLedgerEntryResponse]:
        acc = db.scalar(
            select(FinancialAccount).where(
                FinancialAccount.id == account_id,
                FinancialAccount.business_id == business.id,
            )
        )
        if acc is None:
            raise NotFoundError("Financial account not found")

        rows = db.execute(
            select(JournalEntry, JournalEntryLine)
            .join(JournalEntryLine, JournalEntryLine.journal_entry_id == JournalEntry.id)
            .where(
                JournalEntry.business_id == business.id,
                JournalEntry.status.in_(["posted", "reversed"]),
                JournalEntryLine.account_id == acc.coa_account_id,
            )
            .order_by(JournalEntry.entry_date.desc(), JournalEntry.created_at.desc())
            .limit(limit)
            .offset(offset)
        ).all()

        return [
            AccountLedgerEntryResponse(
                journal_entry_id=je.id,
                entry_number=je.entry_number,
                entry_date=je.entry_date,
                description=line.description or je.description,
                source_type=je.source_type,
                debit_amount=Decimal(line.debit_amount),
                credit_amount=Decimal(line.credit_amount),
                net_effect=_money(
                    Decimal(line.debit_amount) - Decimal(line.credit_amount)
                ),
            )
            for je, line in rows
        ]

    @staticmethod
    def transfer_funds(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: AccountTransferCreateRequest,
    ) -> AccountTransferResponse:
        if payload.from_account_id == payload.to_account_id:
            raise ValidationDomainError(
                "Source and destination accounts must be different"
            )

        if payload.idempotency_key:
            existing = db.scalar(
                select(AccountTransfer)
                .options(
                    joinedload(AccountTransfer.from_account),
                    joinedload(AccountTransfer.to_account),
                )
                .where(
                    AccountTransfer.business_id == business.id,
                    AccountTransfer.idempotency_key == payload.idempotency_key,
                )
            )
            if existing is not None:
                return AccountTransferResponse(
                    id=existing.id,
                    business_id=existing.business_id,
                    transfer_number=existing.transfer_number,
                    from_account_id=existing.from_account_id,
                    from_account_name=existing.from_account.name,
                    to_account_id=existing.to_account_id,
                    to_account_name=existing.to_account.name,
                    amount=Decimal(existing.amount),
                    currency=existing.currency,
                    transfer_date=existing.transfer_date,
                    reference_number=existing.reference_number,
                    notes=existing.notes,
                    status=existing.status,
                    journal_entry_id=existing.journal_entry_id,
                    created_at=existing.created_at,
                )

        # Deterministic lock order prevents deadlocks
        ordered_ids = sorted([payload.from_account_id, payload.to_account_id], key=str)
        locked = {
            row.id: row
            for row in db.scalars(
                select(FinancialAccount)
                .where(
                    FinancialAccount.business_id == business.id,
                    FinancialAccount.id.in_(ordered_ids),
                )
                .with_for_update()
            ).all()
        }
        from_acc = locked.get(payload.from_account_id)
        to_acc = locked.get(payload.to_account_id)
        if from_acc is None or to_acc is None:
            raise NotFoundError("One or both financial accounts do not exist")
        if not from_acc.is_active or not to_acc.is_active:
            raise ValidationDomainError("Cannot transfer using an inactive account")

        amt = _money(payload.amount)
        tx_date = payload.transfer_date or utc_now()
        ref_num = _next_seq_ref(
            db, AccountTransfer, AccountTransfer.transfer_number, business.id, "TRF"
        )

        AccountingService.adjust_account_balance(db, from_acc, -amt)
        AccountingService.adjust_account_balance(db, to_acc, amt)

        je = AccountingService.post_system_journal(
            db,
            business=business,
            actor_user=actor_user,
            entry_date=tx_date,
            description=f"Internal transfer {ref_num}: {from_acc.name} -> {to_acc.name}",
            lines=[
                JournalLineSpec(
                    account_id=to_acc.coa_account_id,
                    debit_amount=amt,
                    description=f"Transfer in to {to_acc.name}",
                ),
                JournalLineSpec(
                    account_id=from_acc.coa_account_id,
                    credit_amount=amt,
                    description=f"Transfer out from {from_acc.name}",
                ),
            ],
            source_type="account_transfer",
            source_event="transfer_posted",
        )

        trf = AccountTransfer(
            business_id=business.id,
            transfer_number=ref_num,
            from_account_id=from_acc.id,
            to_account_id=to_acc.id,
            amount=amt,
            currency=business.default_currency,
            transfer_date=tx_date,
            reference_number=payload.reference_number,
            notes=payload.notes,
            status="posted",
            idempotency_key=payload.idempotency_key,
            journal_entry_id=je.id,
            created_by_user_id=actor_user.id,
        )
        db.add(trf)
        db.flush()
        je.source_id = trf.id

        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="finance.transfer_posted",
                target_type="account_transfer",
                target_id=trf.id,
                details_json=json.dumps(
                    {
                        "transfer_number": ref_num,
                        "from": from_acc.name,
                        "to": to_acc.name,
                        "amount": str(amt),
                    }
                ),
            )
        )
        db.commit()
        db.refresh(trf)
        return AccountTransferResponse(
            id=trf.id,
            business_id=trf.business_id,
            transfer_number=trf.transfer_number,
            from_account_id=from_acc.id,
            from_account_name=from_acc.name,
            to_account_id=to_acc.id,
            to_account_name=to_acc.name,
            amount=Decimal(trf.amount),
            currency=trf.currency,
            transfer_date=trf.transfer_date,
            reference_number=trf.reference_number,
            notes=trf.notes,
            status=trf.status,
            journal_entry_id=trf.journal_entry_id,
            created_at=trf.created_at,
        )

    @staticmethod
    def list_transfers(
        db: Session, business_id: uuid.UUID, *, limit: int = 50, offset: int = 0
    ) -> tuple[list[AccountTransferResponse], int]:
        total = int(
            db.scalar(
                select(func.count(AccountTransfer.id)).where(
                    AccountTransfer.business_id == business_id
                )
            )
            or 0
        )
        rows = list(
            db.scalars(
                select(AccountTransfer)
                .options(
                    joinedload(AccountTransfer.from_account),
                    joinedload(AccountTransfer.to_account),
                )
                .where(AccountTransfer.business_id == business_id)
                .order_by(AccountTransfer.transfer_date.desc())
                .limit(limit)
                .offset(offset)
            ).all()
        )
        return [
            AccountTransferResponse(
                id=t.id,
                business_id=t.business_id,
                transfer_number=t.transfer_number,
                from_account_id=t.from_account_id,
                from_account_name=t.from_account.name if t.from_account else None,
                to_account_id=t.to_account_id,
                to_account_name=t.to_account.name if t.to_account else None,
                amount=Decimal(t.amount),
                currency=t.currency,
                transfer_date=t.transfer_date,
                reference_number=t.reference_number,
                notes=t.notes,
                status=t.status,
                journal_entry_id=t.journal_entry_id,
                created_at=t.created_at,
            )
            for t in rows
        ], total

    # --- Income Management ---

    @staticmethod
    def list_income_categories(
        db: Session, business: Business
    ) -> list[IncomeCategoryResponse]:
        AccountingService.ensure_business_defaults(db, business)
        db.commit()
        rows = list(
            db.scalars(
                select(IncomeCategory)
                .where(
                    IncomeCategory.business_id == business.id,
                    IncomeCategory.is_active.is_(True),
                )
                .order_by(IncomeCategory.name.asc())
            ).all()
        )
        return [IncomeCategoryResponse.model_validate(r) for r in rows]

    @staticmethod
    def create_income_category(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: IncomeCategoryCreateRequest,
    ) -> IncomeCategoryResponse:
        coa_map = AccountingService.ensure_business_defaults(
            db, business, actor_user=actor_user
        )
        dup = db.scalar(
            select(IncomeCategory).where(
                IncomeCategory.business_id == business.id,
                IncomeCategory.is_active.is_(True),
                func.lower(IncomeCategory.name) == payload.name.strip().lower(),
            )
        )
        if dup is not None:
            raise ConflictError(f"Income category '{payload.name}' already exists")

        coa_id = payload.coa_account_id or coa_map["4100"].id
        cat = IncomeCategory(
            business_id=business.id,
            coa_account_id=coa_id,
            name=payload.name.strip(),
            description=payload.description,
            is_active=True,
        )
        db.add(cat)
        db.commit()
        db.refresh(cat)
        return IncomeCategoryResponse.model_validate(cat)

    @staticmethod
    def list_income_records(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        category_id: uuid.UUID | None = None,
        status: str | None = None,
        date_from: datetime | None = None,
        date_to: datetime | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[IncomeResponse], int]:
        filters = [IncomeRecord.business_id == business_id]
        if category_id is not None:
            filters.append(IncomeRecord.category_id == category_id)
        if status:
            filters.append(IncomeRecord.status == status)
        if date_from is not None:
            filters.append(IncomeRecord.income_date >= date_from)
        if date_to is not None:
            filters.append(IncomeRecord.income_date <= date_to)
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            filters.append(
                or_(
                    func.lower(IncomeRecord.description).like(term),
                    func.lower(IncomeRecord.reference_number).like(term),
                )
            )
        total = int(
            db.scalar(select(func.count(IncomeRecord.id)).where(*filters)) or 0
        )
        rows = list(
            db.scalars(
                select(IncomeRecord)
                .options(
                    joinedload(IncomeRecord.category),
                    joinedload(IncomeRecord.financial_account),
                )
                .where(*filters)
                .order_by(IncomeRecord.income_date.desc())
                .limit(limit)
                .offset(offset)
            ).all()
        )
        return [_to_income_response(r) for r in rows], total

    @staticmethod
    def create_income_record(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: IncomeCreateRequest,
    ) -> IncomeResponse:
        if payload.idempotency_key:
            existing = db.scalar(
                select(IncomeRecord)
                .options(
                    joinedload(IncomeRecord.category),
                    joinedload(IncomeRecord.financial_account),
                )
                .where(
                    IncomeRecord.business_id == business.id,
                    IncomeRecord.idempotency_key == payload.idempotency_key,
                )
            )
            if existing is not None:
                return _to_income_response(existing)

        cat = db.scalar(
            select(IncomeCategory).where(
                IncomeCategory.id == payload.category_id,
                IncomeCategory.business_id == business.id,
            )
        )
        if cat is None:
            raise NotFoundError("Income category not found")

        amt = _money(payload.amount)
        inc_date = payload.income_date or utc_now()
        ref_num = _next_seq_ref(
            db, IncomeRecord, IncomeRecord.reference_number, business.id, "INC"
        )

        fin_acc: FinancialAccount | None = None
        if payload.status == "posted" or payload.financial_account_id is not None:
            fin_acc = AccountingService.resolve_financial_account(
                db,
                business,
                payment_method=payload.payment_method,
                financial_account_id=payload.financial_account_id,
                for_update=True,
            )

        rec = IncomeRecord(
            business_id=business.id,
            reference_number=ref_num,
            category_id=cat.id,
            financial_account_id=fin_acc.id if fin_acc else None,
            description=payload.description.strip(),
            amount=amt,
            currency=business.default_currency,
            income_date=inc_date,
            payment_method=payload.payment_method,
            external_reference=payload.external_reference,
            notes=payload.notes,
            attachment_url=payload.attachment_url,
            status=payload.status,
            idempotency_key=payload.idempotency_key,
            created_by_user_id=actor_user.id,
        )
        db.add(rec)
        db.flush()

        if payload.status == "posted":
            assert fin_acc is not None
            AccountingService.adjust_account_balance(db, fin_acc, amt)
            je = AccountingService.post_system_journal(
                db,
                business=business,
                actor_user=actor_user,
                entry_date=inc_date,
                description=f"Income {ref_num}: {rec.description}",
                lines=[
                    JournalLineSpec(
                        account_id=fin_acc.coa_account_id,
                        debit_amount=amt,
                        description=f"Deposit to {fin_acc.name}",
                    ),
                    JournalLineSpec(
                        account_id=cat.coa_account_id,
                        credit_amount=amt,
                        description=f"Income category: {cat.name}",
                    ),
                ],
                source_type="income",
                source_id=rec.id,
                source_event="income_posted",
            )
            rec.journal_entry_id = je.id

        db.commit()
        reloaded = db.scalar(
            select(IncomeRecord)
            .options(
                joinedload(IncomeRecord.category),
                joinedload(IncomeRecord.financial_account),
            )
            .where(IncomeRecord.id == rec.id)
        )
        assert reloaded is not None
        return _to_income_response(reloaded)

    @staticmethod
    def update_income_record(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        income_id: uuid.UUID,
        payload: IncomeUpdateRequest,
    ) -> IncomeResponse:
        rec = db.scalar(
            select(IncomeRecord)
            .options(
                joinedload(IncomeRecord.category),
                joinedload(IncomeRecord.financial_account),
            )
            .where(
                IncomeRecord.id == income_id,
                IncomeRecord.business_id == business.id,
            )
            .with_for_update(of=IncomeRecord)
        )
        if rec is None:
            raise NotFoundError("Income record not found")
        if rec.status == "cancelled":
            raise ConflictError("Cancelled income records cannot be modified")

        updates = payload.model_dump(exclude_unset=True)
        new_status = updates.get("status")
        if rec.status == "posted" and new_status != "cancelled":
            raise ConflictError(
                "Posted income records cannot be edited directly; cancel to reverse"
            )

        if rec.status == "draft":
            for k in (
                "category_id",
                "financial_account_id",
                "description",
                "amount",
                "income_date",
                "payment_method",
                "external_reference",
                "notes",
            ):
                if k in updates and updates[k] is not None:
                    setattr(rec, k, updates[k])

            if new_status == "posted":
                fin_acc = AccountingService.resolve_financial_account(
                    db,
                    business,
                    payment_method=rec.payment_method,
                    financial_account_id=rec.financial_account_id,
                    for_update=True,
                )
                cat = db.scalar(
                    select(IncomeCategory).where(IncomeCategory.id == rec.category_id)
                )
                assert cat is not None
                rec.financial_account_id = fin_acc.id
                rec.status = "posted"
                amt = _money(Decimal(rec.amount))
                AccountingService.adjust_account_balance(db, fin_acc, amt)
                je = AccountingService.post_system_journal(
                    db,
                    business=business,
                    actor_user=actor_user,
                    entry_date=rec.income_date,
                    description=f"Income {rec.reference_number}: {rec.description}",
                    lines=[
                        JournalLineSpec(
                            account_id=fin_acc.coa_account_id, debit_amount=amt
                        ),
                        JournalLineSpec(
                            account_id=cat.coa_account_id, credit_amount=amt
                        ),
                    ],
                    source_type="income",
                    source_id=rec.id,
                    source_event="income_posted",
                )
                rec.journal_entry_id = je.id
            elif new_status == "cancelled":
                rec.status = "cancelled"
        elif rec.status == "posted" and new_status == "cancelled":
            if rec.financial_account_id is not None:
                fin_acc = db.scalar(
                    select(FinancialAccount)
                    .where(FinancialAccount.id == rec.financial_account_id)
                    .with_for_update()
                )
                if fin_acc is not None:
                    AccountingService.adjust_account_balance(
                        db, fin_acc, -Decimal(rec.amount)
                    )
            AccountingService.reverse_journal_by_source(
                db,
                business=business,
                actor_user=actor_user,
                source_type="income",
                source_id=rec.id,
                source_event="income_posted",
                reversal_event="income_cancelled",
                reason="Income record cancelled",
            )
            rec.status = "cancelled"

        db.commit()
        reloaded = db.scalar(
            select(IncomeRecord)
            .options(
                joinedload(IncomeRecord.category),
                joinedload(IncomeRecord.financial_account),
            )
            .where(IncomeRecord.id == rec.id)
        )
        assert reloaded is not None
        return _to_income_response(reloaded)

    # --- Expense Management ---

    @staticmethod
    def list_expense_categories(
        db: Session, business: Business
    ) -> list[ExpenseCategoryResponse]:
        AccountingService.ensure_business_defaults(db, business)
        db.commit()
        rows = list(
            db.scalars(
                select(ExpenseCategory)
                .where(
                    ExpenseCategory.business_id == business.id,
                    ExpenseCategory.is_active.is_(True),
                )
                .order_by(ExpenseCategory.name.asc())
            ).all()
        )
        return [ExpenseCategoryResponse.model_validate(r) for r in rows]

    @staticmethod
    def create_expense_category(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: ExpenseCategoryCreateRequest,
    ) -> ExpenseCategoryResponse:
        coa_map = AccountingService.ensure_business_defaults(
            db, business, actor_user=actor_user
        )
        dup = db.scalar(
            select(ExpenseCategory).where(
                ExpenseCategory.business_id == business.id,
                ExpenseCategory.is_active.is_(True),
                func.lower(ExpenseCategory.name) == payload.name.strip().lower(),
            )
        )
        if dup is not None:
            raise ConflictError(f"Expense category '{payload.name}' already exists")

        coa_id = payload.coa_account_id or coa_map["6090"].id
        cat = ExpenseCategory(
            business_id=business.id,
            coa_account_id=coa_id,
            name=payload.name.strip(),
            description=payload.description,
            is_active=True,
        )
        db.add(cat)
        db.commit()
        db.refresh(cat)
        return ExpenseCategoryResponse.model_validate(cat)

    @staticmethod
    def list_expenses(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        category_id: uuid.UUID | None = None,
        payment_status: str | None = None,
        status: str | None = None,
        date_from: datetime | None = None,
        date_to: datetime | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[ExpenseResponse], int]:
        filters = [ExpenseRecord.business_id == business_id]
        if category_id is not None:
            filters.append(ExpenseRecord.category_id == category_id)
        if payment_status:
            filters.append(ExpenseRecord.payment_status == payment_status)
        if status:
            filters.append(ExpenseRecord.status == status)
        if date_from is not None:
            filters.append(ExpenseRecord.expense_date >= date_from)
        if date_to is not None:
            filters.append(ExpenseRecord.expense_date <= date_to)
        if search and search.strip():
            term = f"%{search.strip().lower()}%"
            filters.append(
                or_(
                    func.lower(ExpenseRecord.description).like(term),
                    func.lower(ExpenseRecord.reference_number).like(term),
                    func.lower(func.coalesce(ExpenseRecord.payee_name, "")).like(term),
                )
            )
        total = int(
            db.scalar(select(func.count(ExpenseRecord.id)).where(*filters)) or 0
        )
        rows = list(
            db.scalars(
                select(ExpenseRecord)
                .options(
                    joinedload(ExpenseRecord.category),
                    joinedload(ExpenseRecord.financial_account),
                    joinedload(ExpenseRecord.supplier),
                    joinedload(ExpenseRecord.payments),
                )
                .where(*filters)
                .order_by(ExpenseRecord.expense_date.desc())
                .limit(limit)
                .offset(offset)
            )
            .unique()
            .all()
        )
        return [_to_expense_response(r) for r in rows], total

    @staticmethod
    def _post_expense_accounting(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        exp: ExpenseRecord,
        cat: ExpenseCategory,
        paid_now: Decimal,
        fin_acc: FinancialAccount | None,
    ) -> None:
        amt = _money(Decimal(exp.amount))
        je = AccountingService.post_system_journal(
            db,
            business=business,
            actor_user=actor_user,
            entry_date=exp.expense_date,
            description=f"Expense {exp.reference_number}: {exp.description}",
            lines=[
                JournalLineSpec(
                    account_id=cat.coa_account_id,
                    debit_amount=amt,
                    description=f"Expense ({cat.name})",
                ),
                JournalLineSpec(
                    account_code="2200",
                    credit_amount=amt,
                    description=f"Accrued expense {exp.reference_number}",
                ),
            ],
            source_type="expense",
            source_id=exp.id,
            source_event="expense_posted",
        )
        exp.journal_entry_id = je.id

        if paid_now > Decimal("0.00"):
            assert fin_acc is not None
            FinanceService._apply_expense_payment_internal(
                db,
                business=business,
                actor_user=actor_user,
                exp=exp,
                fin_acc=fin_acc,
                amount=paid_now,
                payment_method=exp.payment_method,
                payment_date=exp.expense_date,
                reference_number=exp.external_reference,
                notes=exp.notes,
                idempotency_key=None,
            )

    @staticmethod
    def _apply_expense_payment_internal(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        exp: ExpenseRecord,
        fin_acc: FinancialAccount,
        amount: Decimal,
        payment_method: str,
        payment_date: datetime,
        reference_number: str | None,
        notes: str | None,
        idempotency_key: str | None,
    ) -> ExpensePayment:
        if idempotency_key:
            existing = db.scalar(
                select(ExpensePayment).where(
                    ExpensePayment.business_id == business.id,
                    ExpensePayment.idempotency_key == idempotency_key,
                )
            )
            if existing is not None:
                return existing

        amt = _money(amount)
        if amt <= Decimal("0"):
            raise ValidationDomainError("Expense payment must be positive")
        if amt > Decimal(exp.outstanding_amount):
            raise ValidationDomainError(
                f"Payment ({amt}) exceeds unpaid expense balance ({exp.outstanding_amount})"
            )

        pay = ExpensePayment(
            business_id=business.id,
            expense_id=exp.id,
            financial_account_id=fin_acc.id,
            amount=amt,
            payment_method=payment_method,
            payment_date=payment_date,
            reference_number=reference_number,
            notes=notes,
            status="posted",
            idempotency_key=idempotency_key,
            recorded_by_user_id=actor_user.id,
        )
        db.add(pay)
        db.flush()

        AccountingService.adjust_account_balance(db, fin_acc, -amt)
        AccountingService.post_system_journal(
            db,
            business=business,
            actor_user=actor_user,
            entry_date=payment_date,
            description=f"Pay expense {exp.reference_number}",
            lines=[
                JournalLineSpec(
                    account_code="2200",
                    debit_amount=amt,
                    description=f"Settle expense {exp.reference_number}",
                ),
                JournalLineSpec(
                    account_id=fin_acc.coa_account_id,
                    credit_amount=amt,
                    description=f"Paid from {fin_acc.name}",
                ),
            ],
            source_type="expense_payment",
            source_id=pay.id,
            source_event="payment_posted",
        )

        exp.amount_paid = _money(Decimal(exp.amount_paid) + amt)
        exp.outstanding_amount = _money(Decimal(exp.amount) - Decimal(exp.amount_paid))
        exp.payment_status = (
            "paid" if exp.outstanding_amount == Decimal("0.00") else "partial"
        )
        return pay

    @staticmethod
    def create_expense(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: ExpenseCreateRequest,
    ) -> ExpenseResponse:
        if payload.idempotency_key:
            existing = db.scalar(
                select(ExpenseRecord)
                .options(
                    joinedload(ExpenseRecord.category),
                    joinedload(ExpenseRecord.financial_account),
                    joinedload(ExpenseRecord.supplier),
                    joinedload(ExpenseRecord.payments),
                )
                .where(
                    ExpenseRecord.business_id == business.id,
                    ExpenseRecord.idempotency_key == payload.idempotency_key,
                )
            )
            if existing is not None:
                return _to_expense_response(existing)

        cat = db.scalar(
            select(ExpenseCategory).where(
                ExpenseCategory.id == payload.category_id,
                ExpenseCategory.business_id == business.id,
            )
        )
        if cat is None:
            raise NotFoundError("Expense category not found")

        if payload.supplier_id is not None:
            sup = db.scalar(
                select(Supplier).where(
                    Supplier.id == payload.supplier_id,
                    Supplier.business_id == business.id,
                )
            )
            if sup is None:
                raise NotFoundError("Selected supplier not found in this business")

        amt = _money(payload.amount)
        exp_date = payload.expense_date or utc_now()
        ref_num = _next_seq_ref(
            db, ExpenseRecord, ExpenseRecord.reference_number, business.id, "EXP"
        )

        paid_now = Decimal("0.00")
        if payload.status == "posted":
            if payload.paid_amount is not None:
                paid_now = _money(payload.paid_amount)
            elif payload.is_paid:
                paid_now = amt
            if paid_now > amt:
                raise ValidationDomainError(
                    "Initial paid amount cannot exceed total expense amount"
                )

        fin_acc: FinancialAccount | None = None
        if paid_now > Decimal("0.00") or payload.financial_account_id is not None:
            fin_acc = AccountingService.resolve_financial_account(
                db,
                business,
                payment_method=payload.payment_method,
                financial_account_id=payload.financial_account_id,
                for_update=True,
            )

        exp = ExpenseRecord(
            business_id=business.id,
            reference_number=ref_num,
            category_id=cat.id,
            financial_account_id=fin_acc.id if fin_acc else None,
            supplier_id=payload.supplier_id,
            payee_name=payload.payee_name,
            description=payload.description.strip(),
            amount=amt,
            amount_paid=Decimal("0.00"),
            outstanding_amount=amt,
            currency=business.default_currency,
            expense_date=exp_date,
            due_date=payload.due_date,
            payment_method=payload.payment_method,
            payment_status="unpaid",
            status=payload.status,
            external_reference=payload.external_reference,
            notes=payload.notes,
            attachment_url=payload.attachment_url,
            idempotency_key=payload.idempotency_key,
            created_by_user_id=actor_user.id,
        )
        db.add(exp)
        db.flush()

        if payload.status == "posted":
            FinanceService._post_expense_accounting(
                db,
                business=business,
                actor_user=actor_user,
                exp=exp,
                cat=cat,
                paid_now=paid_now,
                fin_acc=fin_acc,
            )

        db.commit()
        reloaded = db.scalar(
            select(ExpenseRecord)
            .options(
                joinedload(ExpenseRecord.category),
                joinedload(ExpenseRecord.financial_account),
                joinedload(ExpenseRecord.supplier),
                joinedload(ExpenseRecord.payments),
            )
            .where(ExpenseRecord.id == exp.id)
        )
        assert reloaded is not None
        return _to_expense_response(reloaded)

    @staticmethod
    def update_expense(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        expense_id: uuid.UUID,
        payload: ExpenseUpdateRequest,
    ) -> ExpenseResponse:
        exp = db.scalar(
            select(ExpenseRecord)
            .options(
                joinedload(ExpenseRecord.category),
                joinedload(ExpenseRecord.financial_account),
                joinedload(ExpenseRecord.supplier),
                joinedload(ExpenseRecord.payments),
            )
            .where(
                ExpenseRecord.id == expense_id,
                ExpenseRecord.business_id == business.id,
            )
            .with_for_update(of=ExpenseRecord)
        )
        if exp is None:
            raise NotFoundError("Expense record not found")
        if exp.status == "cancelled":
            raise ConflictError("Cancelled expenses cannot be modified")

        updates = payload.model_dump(exclude_unset=True)
        new_status = updates.get("status")
        if exp.status == "posted" and new_status != "cancelled":
            raise ConflictError("Posted expenses cannot be edited; cancel to reverse")

        if exp.status == "draft":
            for k in (
                "category_id",
                "financial_account_id",
                "payee_name",
                "description",
                "amount",
                "expense_date",
                "due_date",
                "payment_method",
                "notes",
            ):
                if k in updates and updates[k] is not None:
                    setattr(exp, k, updates[k])
            exp.outstanding_amount = _money(Decimal(exp.amount))

            if new_status == "posted":
                exp.status = "posted"
                cat = db.scalar(
                    select(ExpenseCategory).where(ExpenseCategory.id == exp.category_id)
                )
                assert cat is not None
                FinanceService._post_expense_accounting(
                    db,
                    business=business,
                    actor_user=actor_user,
                    exp=exp,
                    cat=cat,
                    paid_now=Decimal("0.00"),
                    fin_acc=None,
                )
            elif new_status == "cancelled":
                exp.status = "cancelled"
                exp.payment_status = "void"
                exp.outstanding_amount = Decimal("0.00")
        elif exp.status == "posted" and new_status == "cancelled":
            for pay in exp.payments:
                if pay.status == "posted":
                    fin_acc = db.scalar(
                        select(FinancialAccount)
                        .where(FinancialAccount.id == pay.financial_account_id)
                        .with_for_update()
                    )
                    if fin_acc is not None:
                        AccountingService.adjust_account_balance(
                            db, fin_acc, Decimal(pay.amount)
                        )
                    AccountingService.reverse_journal_by_source(
                        db,
                        business=business,
                        actor_user=actor_user,
                        source_type="expense_payment",
                        source_id=pay.id,
                        source_event="payment_posted",
                        reversal_event="payment_reversed",
                        reason="Expense cancelled",
                    )
                    pay.status = "reversed"
            AccountingService.reverse_journal_by_source(
                db,
                business=business,
                actor_user=actor_user,
                source_type="expense",
                source_id=exp.id,
                source_event="expense_posted",
                reversal_event="expense_cancelled",
                reason="Expense cancelled",
            )
            exp.status = "cancelled"
            exp.payment_status = "void"
            exp.amount_paid = Decimal("0.00")
            exp.outstanding_amount = Decimal("0.00")

        db.commit()
        reloaded = db.scalar(
            select(ExpenseRecord)
            .options(
                joinedload(ExpenseRecord.category),
                joinedload(ExpenseRecord.financial_account),
                joinedload(ExpenseRecord.supplier),
                joinedload(ExpenseRecord.payments),
            )
            .where(ExpenseRecord.id == exp.id)
        )
        assert reloaded is not None
        return _to_expense_response(reloaded)

    @staticmethod
    def record_expense_payment(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        expense_id: uuid.UUID,
        payload: ExpensePaymentCreateRequest,
    ) -> ExpenseResponse:
        exp = db.scalar(
            select(ExpenseRecord)
            .options(joinedload(ExpenseRecord.payments))
            .where(
                ExpenseRecord.id == expense_id,
                ExpenseRecord.business_id == business.id,
            )
            .with_for_update(of=ExpenseRecord)
        )
        if exp is None:
            raise NotFoundError("Expense record not found")
        if exp.status != "posted":
            raise ValidationDomainError("Post the expense before recording payment")

        fin_acc = AccountingService.resolve_financial_account(
            db,
            business,
            payment_method=payload.payment_method,
            financial_account_id=payload.financial_account_id,
            for_update=True,
        )
        FinanceService._apply_expense_payment_internal(
            db,
            business=business,
            actor_user=actor_user,
            exp=exp,
            fin_acc=fin_acc,
            amount=payload.amount,
            payment_method=payload.payment_method,
            payment_date=payload.payment_date or utc_now(),
            reference_number=payload.reference_number,
            notes=payload.notes,
            idempotency_key=payload.idempotency_key,
        )
        db.commit()
        reloaded = db.scalar(
            select(ExpenseRecord)
            .options(
                joinedload(ExpenseRecord.category),
                joinedload(ExpenseRecord.financial_account),
                joinedload(ExpenseRecord.supplier),
                joinedload(ExpenseRecord.payments),
            )
            .where(ExpenseRecord.id == exp.id)
        )
        assert reloaded is not None
        return _to_expense_response(reloaded)

    # --- Debt Statements, Aging & Audited Adjustments ---

    @staticmethod
    def _ensure_utc(dt: datetime) -> datetime:
        return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)

    @staticmethod
    def _is_doc_overdue(doc_date: datetime, due_date: datetime | None, now: datetime) -> bool:
        ref_due = due_date if due_date is not None else (doc_date + timedelta(days=30))
        return FinanceService._ensure_utc(ref_due) < now

    @staticmethod
    def get_customer_statement(
        db: Session, business: Business, customer_id: uuid.UUID
    ) -> PartnerDebtStatementResponse:
        customer = db.scalar(
            select(Customer).where(
                Customer.id == customer_id, Customer.business_id == business.id
            )
        )
        if customer is None:
            raise NotFoundError("Customer not found")

        sales = list(
            db.scalars(
                select(Sale)
                .where(
                    Sale.business_id == business.id,
                    Sale.customer_id == customer.id,
                    Sale.status == "completed",
                )
                .order_by(Sale.sale_date.asc())
            ).all()
        )
        payments = list(
            db.scalars(
                select(SalePayment)
                .options(joinedload(SalePayment.sale))
                .join(Sale, Sale.id == SalePayment.sale_id)
                .where(
                    SalePayment.business_id == business.id,
                    Sale.customer_id == customer.id,
                    SalePayment.status == "posted",
                )
                .order_by(SalePayment.payment_date.asc())
            ).all()
        )
        adjustments = list(
            db.scalars(
                select(FinancialAdjustment)
                .where(
                    FinancialAdjustment.business_id == business.id,
                    FinancialAdjustment.customer_id == customer.id,
                )
                .order_by(FinancialAdjustment.adjustment_date.asc())
            ).all()
        )

        now = utc_now()
        events: list[tuple[datetime, int, str, str, str, Decimal, Decimal, bool]] = []
        total_billed = Decimal("0.00")
        total_credited = Decimal("0.00")
        overdue = Decimal("0.00")

        for s in sales:
            gt = _money(Decimal(s.grand_total))
            total_billed += gt
            is_ov = Decimal(s.outstanding_amount) > 0 and FinanceService._is_doc_overdue(
                s.sale_date, s.due_date, now
            )
            if is_ov:
                overdue += Decimal(s.outstanding_amount)
            events.append(
                (
                    FinanceService._ensure_utc(s.sale_date),
                    0,
                    "sale",
                    s.invoice_number,
                    f"Sale invoice {s.invoice_number}",
                    gt,
                    Decimal("0.00"),
                    is_ov,
                )
            )

        for p in payments:
            amt = _money(Decimal(p.amount))
            total_credited += amt
            inv = p.sale.invoice_number if p.sale else ""
            events.append(
                (
                    FinanceService._ensure_utc(p.payment_date),
                    1,
                    "payment",
                    p.reference_number or inv,
                    f"Payment ({p.payment_method}) for {inv}",
                    Decimal("0.00"),
                    amt,
                    False,
                )
            )

        for adj in adjustments:
            amt = _money(Decimal(adj.amount))
            if adj.adjustment_type == "customer_debit":
                total_billed += amt
                ch, cr = amt, Decimal("0.00")
            else:
                total_credited += amt
                ch, cr = Decimal("0.00"), amt
            events.append(
                (
                    FinanceService._ensure_utc(adj.adjustment_date),
                    2,
                    adj.adjustment_type,
                    adj.reference_number,
                    adj.reason,
                    ch,
                    cr,
                    False,
                )
            )

        events.sort(key=lambda row: (row[0], row[1]))
        running = Decimal("0.00")
        lines: list[PartnerDebtStatementLine] = []
        for dt, _, etype, ref, desc, ch, cr, is_ov in events:
            running = _money(running + ch - cr)
            lines.append(
                PartnerDebtStatementLine(
                    date=dt,
                    entry_type=etype,
                    reference=ref,
                    description=desc,
                    charge_amount=ch,
                    payment_credit_amount=cr,
                    running_balance=running,
                    is_overdue=is_ov,
                )
            )

        return PartnerDebtStatementResponse(
            business_id=business.id,
            partner_id=customer.id,
            partner_name=customer.name,
            partner_kind="customer",
            currency=business.default_currency,
            opening_balance=Decimal("0.00"),
            total_billed=_money(total_billed),
            total_paid_or_credited=_money(total_credited),
            closing_balance=_money(running),
            overdue_balance=_money(overdue),
            lines=lines,
        )

    @staticmethod
    def get_supplier_statement(
        db: Session, business: Business, supplier_id: uuid.UUID
    ) -> PartnerDebtStatementResponse:
        supplier = db.scalar(
            select(Supplier).where(
                Supplier.id == supplier_id, Supplier.business_id == business.id
            )
        )
        if supplier is None:
            raise NotFoundError("Supplier not found")

        purchases = list(
            db.scalars(
                select(Purchase)
                .where(
                    Purchase.business_id == business.id,
                    Purchase.supplier_id == supplier.id,
                    Purchase.status == "received",
                )
                .order_by(Purchase.purchase_date.asc())
            ).all()
        )
        payments = list(
            db.scalars(
                select(PurchasePayment)
                .options(joinedload(PurchasePayment.purchase))
                .join(Purchase, Purchase.id == PurchasePayment.purchase_id)
                .where(
                    PurchasePayment.business_id == business.id,
                    Purchase.supplier_id == supplier.id,
                    PurchasePayment.status == "posted",
                )
                .order_by(PurchasePayment.payment_date.asc())
            ).all()
        )
        adjustments = list(
            db.scalars(
                select(FinancialAdjustment)
                .where(
                    FinancialAdjustment.business_id == business.id,
                    FinancialAdjustment.supplier_id == supplier.id,
                )
                .order_by(FinancialAdjustment.adjustment_date.asc())
            ).all()
        )

        now = utc_now()
        events: list[tuple[datetime, int, str, str, str, Decimal, Decimal, bool]] = []
        total_billed = Decimal("0.00")
        total_credited = Decimal("0.00")
        overdue = Decimal("0.00")

        for pur in purchases:
            gt = _money(Decimal(pur.grand_total))
            total_billed += gt
            is_ov = Decimal(pur.outstanding_amount) > 0 and FinanceService._is_doc_overdue(
                pur.purchase_date, pur.due_date, now
            )
            if is_ov:
                overdue += Decimal(pur.outstanding_amount)
            events.append(
                (
                    FinanceService._ensure_utc(pur.purchase_date),
                    0,
                    "purchase",
                    pur.reference_number,
                    f"Purchase {pur.reference_number}",
                    gt,
                    Decimal("0.00"),
                    is_ov,
                )
            )

        for p in payments:
            amt = _money(Decimal(p.amount))
            total_credited += amt
            ref_doc = p.purchase.reference_number if p.purchase else ""
            events.append(
                (
                    FinanceService._ensure_utc(p.payment_date),
                    1,
                    "payment",
                    p.reference_number or ref_doc,
                    f"Payment ({p.payment_method}) for {ref_doc}",
                    Decimal("0.00"),
                    amt,
                    False,
                )
            )

        for adj in adjustments:
            amt = _money(Decimal(adj.amount))
            if adj.adjustment_type == "supplier_debit":
                total_billed += amt
                ch, cr = amt, Decimal("0.00")
            else:
                total_credited += amt
                ch, cr = Decimal("0.00"), amt
            events.append(
                (
                    FinanceService._ensure_utc(adj.adjustment_date),
                    2,
                    adj.adjustment_type,
                    adj.reference_number,
                    adj.reason,
                    ch,
                    cr,
                    False,
                )
            )

        events.sort(key=lambda row: (row[0], row[1]))
        running = Decimal("0.00")
        lines: list[PartnerDebtStatementLine] = []
        for dt, _, etype, ref, desc, ch, cr, is_ov in events:
            running = _money(running + ch - cr)
            lines.append(
                PartnerDebtStatementLine(
                    date=dt,
                    entry_type=etype,
                    reference=ref,
                    description=desc,
                    charge_amount=ch,
                    payment_credit_amount=cr,
                    running_balance=running,
                    is_overdue=is_ov,
                )
            )

        return PartnerDebtStatementResponse(
            business_id=business.id,
            partner_id=supplier.id,
            partner_name=supplier.name,
            partner_kind="supplier",
            currency=business.default_currency,
            opening_balance=Decimal("0.00"),
            total_billed=_money(total_billed),
            total_paid_or_credited=_money(total_credited),
            closing_balance=_money(running),
            overdue_balance=_money(overdue),
            lines=lines,
        )

    @staticmethod
    def _bucket_for_days(
        bucket_map: dict[str, Decimal], doc_date: datetime, due_date: datetime | None, amt: Decimal, now: datetime
    ) -> None:
        base_due = FinanceService._ensure_utc(
            due_date if due_date is not None else doc_date
        )
        days_past = (now.date() - base_due.date()).days
        if due_date is not None:
            if days_past <= 0:
                bucket_map["current"] += amt
            elif days_past <= 30:
                bucket_map["1_30"] += amt
            elif days_past <= 60:
                bucket_map["31_60"] += amt
            elif days_past <= 90:
                bucket_map["61_90"] += amt
            else:
                bucket_map["90_plus"] += amt
        else:
            if days_past <= 30:
                bucket_map["current"] += amt
            elif days_past <= 60:
                bucket_map["1_30"] += amt
            elif days_past <= 90:
                bucket_map["31_60"] += amt
            elif days_past <= 120:
                bucket_map["61_90"] += amt
            else:
                bucket_map["90_plus"] += amt

    @staticmethod
    def get_receivables_aging(
        db: Session, business: Business
    ) -> DebtAgingReportResponse:
        now = utc_now()
        rows = db.execute(
            select(Sale, Customer)
            .join(Customer, Customer.id == Sale.customer_id)
            .where(
                Sale.business_id == business.id,
                Sale.status == "completed",
                Sale.outstanding_amount > Decimal("0.00"),
            )
        ).all()

        per_partner: dict[uuid.UUID, dict] = {}
        totals = {k: Decimal("0.00") for k in ("current", "1_30", "31_60", "61_90", "90_plus")}
        for sale, cust in rows:
            amt = _money(Decimal(sale.outstanding_amount))
            entry = per_partner.setdefault(
                cust.id,
                {
                    "name": cust.name,
                    "phone": cust.phone,
                    "buckets": {
                        k: Decimal("0.00")
                        for k in ("current", "1_30", "31_60", "61_90", "90_plus")
                    },
                },
            )
            FinanceService._bucket_for_days(
                entry["buckets"], sale.sale_date, sale.due_date, amt, now
            )
            FinanceService._bucket_for_days(
                totals, sale.sale_date, sale.due_date, amt, now
            )

        def _make_bucket(b: dict[str, Decimal]) -> DebtAgingBucket:
            tot = _money(sum(b.values(), Decimal("0.00")))
            return DebtAgingBucket(
                current=_money(b["current"]),
                days_1_30=_money(b["1_30"]),
                days_31_60=_money(b["31_60"]),
                days_61_90=_money(b["61_90"]),
                days_over_90=_money(b["90_plus"]),
                total=tot,
            )

        partner_rows = [
            PartnerAgingRow(
                partner_id=pid,
                partner_name=data["name"],
                phone=data["phone"],
                buckets=_make_bucket(data["buckets"]),
            )
            for pid, data in sorted(
                per_partner.items(),
                key=lambda kv: sum(kv[1]["buckets"].values(), Decimal("0.00")),
                reverse=True,
            )
        ]

        return DebtAgingReportResponse(
            business_id=business.id,
            partner_kind="customer",
            currency=business.default_currency,
            as_of=now,
            totals=_make_bucket(totals),
            partners=partner_rows,
        )

    @staticmethod
    def get_payables_aging(
        db: Session, business: Business
    ) -> DebtAgingReportResponse:
        now = utc_now()
        rows = db.execute(
            select(Purchase, Supplier)
            .join(Supplier, Supplier.id == Purchase.supplier_id)
            .where(
                Purchase.business_id == business.id,
                Purchase.status.in_(["ordered", "received"]),
                Purchase.outstanding_amount > Decimal("0.00"),
            )
        ).all()

        per_partner: dict[uuid.UUID, dict] = {}
        totals = {k: Decimal("0.00") for k in ("current", "1_30", "31_60", "61_90", "90_plus")}
        for pur, sup in rows:
            amt = _money(Decimal(pur.outstanding_amount))
            entry = per_partner.setdefault(
                sup.id,
                {
                    "name": sup.name,
                    "phone": sup.phone,
                    "buckets": {
                        k: Decimal("0.00")
                        for k in ("current", "1_30", "31_60", "61_90", "90_plus")
                    },
                },
            )
            FinanceService._bucket_for_days(
                entry["buckets"], pur.purchase_date, pur.due_date, amt, now
            )
            FinanceService._bucket_for_days(
                totals, pur.purchase_date, pur.due_date, amt, now
            )

        def _make_bucket(b: dict[str, Decimal]) -> DebtAgingBucket:
            tot = _money(sum(b.values(), Decimal("0.00")))
            return DebtAgingBucket(
                current=_money(b["current"]),
                days_1_30=_money(b["1_30"]),
                days_31_60=_money(b["31_60"]),
                days_61_90=_money(b["61_90"]),
                days_over_90=_money(b["90_plus"]),
                total=tot,
            )

        partner_rows = [
            PartnerAgingRow(
                partner_id=pid,
                partner_name=data["name"],
                phone=data["phone"],
                buckets=_make_bucket(data["buckets"]),
            )
            for pid, data in sorted(
                per_partner.items(),
                key=lambda kv: sum(kv[1]["buckets"].values(), Decimal("0.00")),
                reverse=True,
            )
        ]

        return DebtAgingReportResponse(
            business_id=business.id,
            partner_kind="supplier",
            currency=business.default_currency,
            as_of=now,
            totals=_make_bucket(totals),
            partners=partner_rows,
        )

    @staticmethod
    def create_adjustment(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: FinancialAdjustmentCreateRequest,
    ) -> FinancialAdjustmentResponse:
        AccountingService.ensure_business_defaults(db, business, actor_user=actor_user)
        amt = _money(payload.amount)
        adj_date = payload.adjustment_date or utc_now()
        ref_num = _next_seq_ref(
            db,
            FinancialAdjustment,
            FinancialAdjustment.reference_number,
            business.id,
            "ADJ",
        )

        lines: list[JournalLineSpec] = []
        if payload.adjustment_type in {"customer_credit", "customer_debit"}:
            if payload.customer_id is None:
                raise ValidationDomainError("customer_id is required for customer adjustment")
            cust = db.scalar(
                select(Customer).where(
                    Customer.id == payload.customer_id,
                    Customer.business_id == business.id,
                )
            )
            if cust is None:
                raise NotFoundError("Customer not found")
            if payload.adjustment_type == "customer_credit":
                lines = [
                    JournalLineSpec(account_code="4100", debit_amount=amt, description=payload.reason),
                    JournalLineSpec(
                        account_code="1100",
                        credit_amount=amt,
                        description=payload.reason,
                        partner_type="customer",
                        partner_id=cust.id,
                    ),
                ]
            else:
                lines = [
                    JournalLineSpec(
                        account_code="1100",
                        debit_amount=amt,
                        description=payload.reason,
                        partner_type="customer",
                        partner_id=cust.id,
                    ),
                    JournalLineSpec(account_code="4100", credit_amount=amt, description=payload.reason),
                ]
        elif payload.adjustment_type in {"supplier_credit", "supplier_debit"}:
            if payload.supplier_id is None:
                raise ValidationDomainError("supplier_id is required for supplier adjustment")
            sup = db.scalar(
                select(Supplier).where(
                    Supplier.id == payload.supplier_id,
                    Supplier.business_id == business.id,
                )
            )
            if sup is None:
                raise NotFoundError("Supplier not found")
            if payload.adjustment_type == "supplier_credit":
                lines = [
                    JournalLineSpec(
                        account_code="2000",
                        debit_amount=amt,
                        description=payload.reason,
                        partner_type="supplier",
                        partner_id=sup.id,
                    ),
                    JournalLineSpec(account_code="4100", credit_amount=amt, description=payload.reason),
                ]
            else:
                lines = [
                    JournalLineSpec(account_code="6090", debit_amount=amt, description=payload.reason),
                    JournalLineSpec(
                        account_code="2000",
                        credit_amount=amt,
                        description=payload.reason,
                        partner_type="supplier",
                        partner_id=sup.id,
                    ),
                ]
        else:
            if payload.financial_account_id is None:
                raise ValidationDomainError(
                    "financial_account_id is required for account reconciliation"
                )
            fin_acc = db.scalar(
                select(FinancialAccount)
                .where(
                    FinancialAccount.id == payload.financial_account_id,
                    FinancialAccount.business_id == business.id,
                )
                .with_for_update()
            )
            if fin_acc is None:
                raise NotFoundError("Financial account not found")
            if payload.adjustment_type == "account_reconciliation_in":
                AccountingService.adjust_account_balance(db, fin_acc, amt)
                lines = [
                    JournalLineSpec(account_id=fin_acc.coa_account_id, debit_amount=amt, description=payload.reason),
                    JournalLineSpec(account_code="3000", credit_amount=amt, description=payload.reason),
                ]
            else:
                AccountingService.adjust_account_balance(db, fin_acc, -amt)
                lines = [
                    JournalLineSpec(account_code="6090", debit_amount=amt, description=payload.reason),
                    JournalLineSpec(account_id=fin_acc.coa_account_id, credit_amount=amt, description=payload.reason),
                ]

        je = AccountingService.post_system_journal(
            db,
            business=business,
            actor_user=actor_user,
            entry_date=adj_date,
            description=f"Adjustment {ref_num}: {payload.reason}",
            lines=lines,
            source_type="adjustment",
            source_event="adjustment_posted",
        )
        adj = FinancialAdjustment(
            business_id=business.id,
            reference_number=ref_num,
            adjustment_type=payload.adjustment_type,
            customer_id=payload.customer_id,
            supplier_id=payload.supplier_id,
            financial_account_id=payload.financial_account_id,
            amount=amt,
            adjustment_date=adj_date,
            reason=payload.reason,
            notes=payload.notes,
            journal_entry_id=je.id,
            created_by_user_id=actor_user.id,
        )
        db.add(adj)
        db.flush()
        je.source_id = adj.id
        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="finance.adjustment_created",
                target_type="financial_adjustment",
                target_id=adj.id,
                details_json=json.dumps(
                    {"ref": ref_num, "type": adj.adjustment_type, "amount": str(amt)}
                ),
            )
        )
        db.commit()
        db.refresh(adj)
        return FinancialAdjustmentResponse.model_validate(adj)

    @staticmethod
    def get_summary(db: Session, business: Business) -> FinanceSummaryResponse:
        accounts = FinanceService.list_accounts(db, business, include_inactive=False)
        cash_bal = sum(
            (a.current_balance for a in accounts if a.account_type == "cash"),
            Decimal("0.00"),
        )
        bank_bal = sum(
            (a.current_balance for a in accounts if a.account_type == "bank"),
            Decimal("0.00"),
        )
        momo_bal = sum(
            (a.current_balance for a in accounts if a.account_type == "mobile_money"),
            Decimal("0.00"),
        )
        total_cash_bank = sum(
            (a.current_balance for a in accounts), Decimal("0.00")
        )

        receivables = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(Sale.outstanding_amount), 0)).where(
                    Sale.business_id == business.id, Sale.status == "completed"
                )
            )
            or 0
        )
        payables = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(Purchase.outstanding_amount), 0)).where(
                    Purchase.business_id == business.id,
                    Purchase.status.in_(["ordered", "received"]),
                )
            )
            or 0
        )
        exp_row = db.execute(
            select(
                func.coalesce(func.sum(ExpenseRecord.outstanding_amount), 0),
                func.coalesce(func.sum(ExpenseRecord.amount), 0),
            ).where(
                ExpenseRecord.business_id == business.id,
                ExpenseRecord.status == "posted",
            )
        ).one()
        unpaid_expenses = Decimal(exp_row[0] or 0)
        total_expenses = Decimal(exp_row[1] or 0)
        other_income = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(IncomeRecord.amount), 0)).where(
                    IncomeRecord.business_id == business.id,
                    IncomeRecord.status == "posted",
                )
            )
            or 0
        )

        return FinanceSummaryResponse(
            business_id=business.id,
            currency=business.default_currency,
            total_cash_and_bank=_money(total_cash_bank),
            cash_balance=_money(cash_bal),
            bank_balance=_money(bank_bal),
            mobile_money_balance=_money(momo_bal),
            total_receivables=_money(receivables),
            total_payables=_money(payables),
            unpaid_expenses_total=_money(unpaid_expenses),
            total_other_income=_money(other_income),
            total_operating_expenses=_money(total_expenses),
            accounts=accounts,
        )

    @staticmethod
    def _resolve_cash_closing_account(
        db: Session,
        business: Business,
        financial_account_id: uuid.UUID | None,
        *,
        for_update: bool = False,
    ) -> FinancialAccount:
        if financial_account_id is not None:
            stmt = select(FinancialAccount).where(
                FinancialAccount.id == financial_account_id,
                FinancialAccount.business_id == business.id,
            )
            if for_update:
                stmt = stmt.with_for_update()
            acc = db.scalar(stmt)
            if acc is None:
                raise NotFoundError("Financial account not found")
            if not acc.is_active:
                raise ValidationDomainError("Financial account is inactive")
            return acc

        has_any = db.scalar(
            select(FinancialAccount.id)
            .where(FinancialAccount.business_id == business.id)
            .limit(1)
        )
        if has_any is None:
            AccountingService.ensure_business_defaults(db, business)
            if not for_update:
                db.commit()
        stmt = (
            select(FinancialAccount)
            .where(
                FinancialAccount.business_id == business.id,
                FinancialAccount.is_active.is_(True),
            )
            .order_by(
                (FinancialAccount.account_type == "cash").desc(),
                FinancialAccount.is_default.desc(),
                FinancialAccount.created_at.asc(),
            )
        )
        if for_update:
            stmt = stmt.with_for_update()
        acc = db.scalars(stmt).first()
        if acc is None:
            raise NotFoundError("No active financial account found")
        return acc

    @staticmethod
    def _day_cash_totals(
        db: Session,
        business: Business,
        acc: FinancialAccount,
        closing_date: date,
    ) -> tuple[Decimal, Decimal, Decimal]:
        try:
            tz = ZoneInfo(business.timezone or "Africa/Addis_Ababa")
        except Exception:
            tz = ZoneInfo("UTC")

        start_utc = datetime.combine(closing_date, time.min, tzinfo=tz).astimezone(
            timezone.utc
        )
        end_utc = datetime.combine(
            closing_date + timedelta(days=1), time.min, tzinfo=tz
        ).astimezone(timezone.utc)

        sale_in = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(SalePayment.amount), 0)).where(
                    SalePayment.business_id == business.id,
                    SalePayment.financial_account_id == acc.id,
                    SalePayment.status == "posted",
                    SalePayment.payment_date >= start_utc,
                    SalePayment.payment_date < end_utc,
                )
            )
            or 0
        )
        inc_in = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(IncomeRecord.amount), 0)).where(
                    IncomeRecord.business_id == business.id,
                    IncomeRecord.financial_account_id == acc.id,
                    IncomeRecord.status == "posted",
                    IncomeRecord.income_date >= start_utc,
                    IncomeRecord.income_date < end_utc,
                )
            )
            or 0
        )
        trf_in = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(AccountTransfer.amount), 0)).where(
                    AccountTransfer.business_id == business.id,
                    AccountTransfer.to_account_id == acc.id,
                    AccountTransfer.status == "posted",
                    AccountTransfer.transfer_date >= start_utc,
                    AccountTransfer.transfer_date < end_utc,
                )
            )
            or 0
        )
        adj_in = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(FinancialAdjustment.amount), 0)).where(
                    FinancialAdjustment.business_id == business.id,
                    FinancialAdjustment.financial_account_id == acc.id,
                    FinancialAdjustment.adjustment_type == "account_reconciliation_in",
                    FinancialAdjustment.adjustment_date >= start_utc,
                    FinancialAdjustment.adjustment_date < end_utc,
                )
            )
            or 0
        )

        pur_out = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(PurchasePayment.amount), 0)).where(
                    PurchasePayment.business_id == business.id,
                    PurchasePayment.financial_account_id == acc.id,
                    PurchasePayment.status == "posted",
                    PurchasePayment.payment_date >= start_utc,
                    PurchasePayment.payment_date < end_utc,
                )
            )
            or 0
        )
        exp_out = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(ExpensePayment.amount), 0)).where(
                    ExpensePayment.business_id == business.id,
                    ExpensePayment.financial_account_id == acc.id,
                    ExpensePayment.status == "posted",
                    ExpensePayment.payment_date >= start_utc,
                    ExpensePayment.payment_date < end_utc,
                )
            )
            or 0
        )
        trf_out = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(AccountTransfer.amount), 0)).where(
                    AccountTransfer.business_id == business.id,
                    AccountTransfer.from_account_id == acc.id,
                    AccountTransfer.status == "posted",
                    AccountTransfer.transfer_date >= start_utc,
                    AccountTransfer.transfer_date < end_utc,
                )
            )
            or 0
        )
        adj_out = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(FinancialAdjustment.amount), 0)).where(
                    FinancialAdjustment.business_id == business.id,
                    FinancialAdjustment.financial_account_id == acc.id,
                    FinancialAdjustment.adjustment_type == "account_reconciliation_out",
                    FinancialAdjustment.adjustment_date >= start_utc,
                    FinancialAdjustment.adjustment_date < end_utc,
                )
            )
            or 0
        )

        inflows = _money(sale_in + inc_in + trf_in + adj_in)
        outflows = _money(pur_out + exp_out + trf_out + adj_out)
        expected = _money(Decimal(acc.current_balance))
        opening = _money(expected - inflows + outflows)
        return opening, inflows, outflows

    @staticmethod
    def _to_cash_closing_response(
        row: CashClosing, currency: str
    ) -> CashClosingResponse:
        return CashClosingResponse(
            id=row.id,
            business_id=row.business_id,
            reference_number=row.reference_number,
            financial_account_id=row.financial_account_id,
            financial_account_name=(
                row.financial_account.name if row.financial_account else None
            ),
            closing_date=row.closing_date,
            opening_balance=Decimal(row.opening_balance),
            cash_inflows_today=Decimal(row.cash_inflows_today),
            cash_outflows_today=Decimal(row.cash_outflows_today),
            expected_balance=Decimal(row.expected_balance),
            counted_balance=Decimal(row.counted_balance),
            variance_amount=Decimal(row.variance_amount),
            currency=currency,
            notes=row.notes,
            status=row.status,
            journal_entry_id=row.journal_entry_id,
            closed_by_user_id=row.closed_by_user_id,
            closed_by_name=(
                row.closed_by.full_name or row.closed_by.email
                if row.closed_by
                else None
            ),
            closed_at=row.closed_at,
            created_at=row.created_at,
        )

    @staticmethod
    def preview_cash_closing(
        db: Session,
        business: Business,
        *,
        financial_account_id: uuid.UUID | None = None,
        closing_date: date | None = None,
    ) -> CashClosingPreviewResponse:
        try:
            tz = ZoneInfo(business.timezone or "Africa/Addis_Ababa")
        except Exception:
            tz = ZoneInfo("UTC")

        target_date = closing_date or utc_now().astimezone(tz).date()
        acc = FinanceService._resolve_cash_closing_account(
            db, business, financial_account_id
        )
        opening, inflows, outflows = FinanceService._day_cash_totals(
            db, business, acc, target_date
        )
        latest = db.scalar(
            select(CashClosing)
            .where(
                CashClosing.business_id == business.id,
                CashClosing.financial_account_id == acc.id,
                CashClosing.closing_date == target_date,
            )
            .order_by(CashClosing.closed_at.desc())
            .limit(1)
        )
        return CashClosingPreviewResponse(
            business_id=business.id,
            financial_account_id=acc.id,
            financial_account_name=acc.name,
            account_type=acc.account_type,
            currency=acc.currency or business.default_currency,
            closing_date=target_date,
            opening_balance=opening,
            cash_inflows_today=inflows,
            cash_outflows_today=outflows,
            expected_balance=_money(Decimal(acc.current_balance)),
            already_closed_today=latest is not None,
            last_closing_at=latest.closed_at if latest else None,
        )

    @staticmethod
    def list_cash_closings(
        db: Session,
        business: Business,
        *,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[CashClosingResponse], int]:
        total = int(
            db.scalar(
                select(func.count(CashClosing.id)).where(
                    CashClosing.business_id == business.id
                )
            )
            or 0
        )
        rows = list(
            db.scalars(
                select(CashClosing)
                .options(
                    joinedload(CashClosing.financial_account),
                    joinedload(CashClosing.closed_by),
                )
                .where(CashClosing.business_id == business.id)
                .order_by(CashClosing.closing_date.desc(), CashClosing.closed_at.desc())
                .limit(limit)
                .offset(offset)
            ).all()
        )
        return [
            FinanceService._to_cash_closing_response(r, business.default_currency)
            for r in rows
        ], total

    @staticmethod
    def create_cash_closing(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: CashClosingCreateRequest,
    ) -> CashClosingResponse:
        if payload.idempotency_key:
            existing = db.scalar(
                select(CashClosing)
                .options(
                    joinedload(CashClosing.financial_account),
                    joinedload(CashClosing.closed_by),
                )
                .where(
                    CashClosing.business_id == business.id,
                    CashClosing.idempotency_key == payload.idempotency_key,
                )
            )
            if existing is not None:
                return FinanceService._to_cash_closing_response(
                    existing, business.default_currency
                )

        try:
            tz = ZoneInfo(business.timezone or "Africa/Addis_Ababa")
        except Exception:
            tz = ZoneInfo("UTC")

        target_date = payload.closing_date or utc_now().astimezone(tz).date()
        acc = FinanceService._resolve_cash_closing_account(
            db, business, payload.financial_account_id, for_update=True
        )
        opening, inflows, outflows = FinanceService._day_cash_totals(
            db, business, acc, target_date
        )
        expected = _money(Decimal(acc.current_balance))
        counted = _money(payload.counted_balance)
        variance = _money(counted - expected)
        ref_num = _next_seq_ref(
            db, CashClosing, CashClosing.reference_number, business.id, "CLS"
        )
        now_utc = utc_now()

        journal_entry_id: uuid.UUID | None = None
        if variance != Decimal("0.00"):
            AccountingService.adjust_account_balance(db, acc, variance)
            abs_var = abs(variance)
            if variance > Decimal("0.00"):
                lines = [
                    JournalLineSpec(
                        account_id=acc.coa_account_id,
                        debit_amount=abs_var,
                        description=f"Cash overage at closing ({acc.name})",
                    ),
                    JournalLineSpec(
                        account_code="4100",
                        credit_amount=abs_var,
                        description=f"Cash overage at closing {ref_num}",
                    ),
                ]
            else:
                lines = [
                    JournalLineSpec(
                        account_code="6090",
                        debit_amount=abs_var,
                        description=f"Cash shortage at closing {ref_num}",
                    ),
                    JournalLineSpec(
                        account_id=acc.coa_account_id,
                        credit_amount=abs_var,
                        description=f"Cash shortage at closing ({acc.name})",
                    ),
                ]

            je = AccountingService.post_system_journal(
                db,
                business=business,
                actor_user=actor_user,
                entry_date=now_utc,
                description=f"End-of-day cash closing {ref_num} ({acc.name})",
                lines=lines,
                source_type="cash_closing",
                source_event="cash_closing_variance",
            )
            journal_entry_id = je.id

        closing = CashClosing(
            business_id=business.id,
            reference_number=ref_num,
            financial_account_id=acc.id,
            closing_date=target_date,
            opening_balance=opening,
            cash_inflows_today=inflows,
            cash_outflows_today=outflows,
            expected_balance=expected,
            counted_balance=counted,
            variance_amount=variance,
            notes=payload.notes,
            status="completed",
            idempotency_key=payload.idempotency_key,
            journal_entry_id=journal_entry_id,
            closed_by_user_id=actor_user.id,
            closed_at=now_utc,
        )
        db.add(closing)
        db.flush()

        if journal_entry_id is not None:
            je_row = db.scalar(
                select(JournalEntry).where(JournalEntry.id == journal_entry_id)
            )
            if je_row is not None:
                je_row.source_id = closing.id

        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="finance.cash_closing_completed",
                target_type="cash_closing",
                target_id=closing.id,
                details_json=json.dumps(
                    {
                        "ref": ref_num,
                        "account": acc.name,
                        "expected": str(expected),
                        "counted": str(counted),
                        "variance": str(variance),
                    }
                ),
            )
        )
        db.commit()
        reloaded = db.scalar(
            select(CashClosing)
            .options(
                joinedload(CashClosing.financial_account),
                joinedload(CashClosing.closed_by),
            )
            .where(CashClosing.id == closing.id)
        )
        assert reloaded is not None
        return FinanceService._to_cash_closing_response(
            reloaded, business.default_currency
        )
