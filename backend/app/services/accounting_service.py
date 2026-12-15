"""Double-entry accounting engine, Chart of Accounts, Journal Entries, and Financial Periods."""

from dataclasses import dataclass
from datetime import datetime
from decimal import Decimal, ROUND_HALF_UP
import json
import uuid
from zoneinfo import ZoneInfo

from sqlalchemy import func, select
from sqlalchemy.orm import Session, joinedload

from app.core.exceptions import (
    AuthorizationError,
    ConflictError,
    NotFoundError,
    ValidationDomainError,
)
from app.database.base import utc_now
from app.models.accounting import (
    ChartOfAccount,
    FinancialPeriod,
    JournalEntry,
    JournalEntryLine,
)
from app.models.business import AuditLog, Business
from app.models.finance import (
    ExpenseCategory,
    FinancialAccount,
    IncomeCategory,
)
from app.models.user import User
from app.schemas.accounting import (
    ChartOfAccountCreateRequest,
    ChartOfAccountResponse,
    ChartOfAccountUpdateRequest,
    FinancialPeriodCreateRequest,
    FinancialPeriodResponse,
    FinancialPeriodStatusRequest,
    JournalEntryCreateRequest,
    JournalEntryResponse,
    JournalEntryReverseRequest,
    JournalLineResponse,
    TrialBalanceResponse,
    TrialBalanceRowResponse,
)

MONEY_Q = Decimal("0.01")


def _money(val: Decimal) -> Decimal:
    return val.quantize(MONEY_Q, rounding=ROUND_HALF_UP)


def normal_balance_for_type(account_type: str) -> str:
    return "debit" if account_type in {"asset", "cogs", "expense"} else "credit"


@dataclass(frozen=True)
class _DefaultCoA:
    code: str
    name: str
    account_type: str
    description: str


DEFAULT_COA_ACCOUNTS: tuple[_DefaultCoA, ...] = (
    _DefaultCoA("1010", "Cash on Hand", "asset", "Physical cash drawer and petty cash"),
    _DefaultCoA("1020", "Bank Account", "asset", "Business bank deposits and transfers"),
    _DefaultCoA("1030", "Mobile Money", "asset", "Telebirr, CBE Birr, and mobile wallets"),
    _DefaultCoA("1100", "Accounts Receivable", "asset", "Customer credit balances owed"),
    _DefaultCoA("1200", "Inventory", "asset", "Stock on hand valued at weighted average cost"),
    _DefaultCoA("2000", "Accounts Payable", "liability", "Supplier balances payable"),
    _DefaultCoA("2100", "Tax Payable", "liability", "VAT / sales taxes collected payable"),
    _DefaultCoA("2200", "Other Liabilities", "liability", "Accrued unpaid expenses and liabilities"),
    _DefaultCoA("3000", "Owner Capital", "equity", "Owner initial funding and opening balances"),
    _DefaultCoA("3100", "Retained Earnings", "equity", "Accumulated net profit"),
    _DefaultCoA("4000", "Sales Revenue", "revenue", "Net revenue from goods and services sold"),
    _DefaultCoA("4100", "Other Operating Revenue", "revenue", "Non-sale operating income"),
    _DefaultCoA("5000", "Cost of Goods Sold", "cogs", "Cost of inventory delivered to customers"),
    _DefaultCoA("6010", "Rent", "expense", "Shop, warehouse, and office rent"),
    _DefaultCoA("6020", "Salaries", "expense", "Staff wages and salaries"),
    _DefaultCoA("6030", "Utilities", "expense", "Electricity, water, internet, and telecom"),
    _DefaultCoA("6040", "Transportation", "expense", "Delivery, fuel, and logistics"),
    _DefaultCoA("6050", "Marketing", "expense", "Advertising and promotions"),
    _DefaultCoA("6060", "Maintenance", "expense", "Repairs and equipment upkeep"),
    _DefaultCoA("6090", "Other Expenses", "expense", "Office supplies, fees, and miscellaneous expenses"),
)

DEFAULT_INCOME_CATEGORIES: tuple[tuple[str, str], ...] = (
    ("Service Fees", "4100"),
    ("Commission Income", "4100"),
    ("Rental Income", "4100"),
    ("Other Operating Income", "4100"),
)

DEFAULT_EXPENSE_CATEGORIES: tuple[tuple[str, str], ...] = (
    ("Rent", "6010"),
    ("Salaries", "6020"),
    ("Electricity", "6030"),
    ("Water", "6030"),
    ("Internet", "6030"),
    ("Transportation", "6040"),
    ("Marketing", "6050"),
    ("Maintenance", "6060"),
    ("Office Supplies", "6090"),
    ("Taxes and Fees", "6090"),
    ("Other", "6090"),
)


@dataclass(frozen=True)
class JournalLineSpec:
    account_code: str | None = None
    account_id: uuid.UUID | None = None
    debit_amount: Decimal = Decimal("0.00")
    credit_amount: Decimal = Decimal("0.00")
    description: str | None = None
    partner_type: str | None = None
    partner_id: uuid.UUID | None = None


def to_coa_response(
    account: ChartOfAccount, *, balance: Decimal = Decimal("0.00")
) -> ChartOfAccountResponse:
    return ChartOfAccountResponse(
        id=account.id,
        business_id=account.business_id,
        code=account.code,
        name=account.name,
        account_type=account.account_type,
        normal_balance=account.normal_balance,
        description=account.description,
        is_system=account.is_system,
        is_active=account.is_active,
        balance=_money(balance),
        created_at=account.created_at,
        updated_at=account.updated_at,
    )


def to_journal_entry_response(entry: JournalEntry) -> JournalEntryResponse:
    return JournalEntryResponse(
        id=entry.id,
        business_id=entry.business_id,
        entry_number=entry.entry_number,
        entry_date=entry.entry_date,
        description=entry.description,
        status=entry.status,
        source_type=entry.source_type,
        source_id=entry.source_id,
        source_event=entry.source_event,
        reversed_entry_id=entry.reversed_entry_id,
        financial_period_id=entry.financial_period_id,
        total_debit=Decimal(entry.total_debit),
        total_credit=Decimal(entry.total_credit),
        created_by_user_id=entry.created_by_user_id,
        posted_at=entry.posted_at,
        lines=[
            JournalLineResponse(
                id=line.id,
                account_id=line.account_id,
                account_code=line.account.code if line.account else None,
                account_name=line.account.name if line.account else None,
                description=line.description,
                debit_amount=Decimal(line.debit_amount),
                credit_amount=Decimal(line.credit_amount),
                partner_type=line.partner_type,
                partner_id=line.partner_id,
            )
            for line in entry.lines
        ],
        created_at=entry.created_at,
    )


class AccountingService:
    """Core double-entry ledger, CoA, financial account lookup, and period locking."""

    @staticmethod
    def ensure_business_defaults(
        db: Session,
        business: Business,
        *,
        actor_user: User | None = None,
    ) -> dict[str, ChartOfAccount]:
        """Idempotently seed default CoA, financial accounts, and income/expense categories."""
        existing_coa = {
            row.code: row
            for row in db.scalars(
                select(ChartOfAccount).where(
                    ChartOfAccount.business_id == business.id
                )
            ).all()
        }
        existing_accounts = list(
            db.scalars(
                select(FinancialAccount).where(
                    FinancialAccount.business_id == business.id
                )
            ).all()
        )
        existing_inc_cats = {
            row.name.lower(): row
            for row in db.scalars(
                select(IncomeCategory).where(
                    IncomeCategory.business_id == business.id
                )
            ).all()
        }
        existing_exp_cats = {
            row.name.lower(): row
            for row in db.scalars(
                select(ExpenseCategory).where(
                    ExpenseCategory.business_id == business.id
                )
            ).all()
        }

        needs_coa = len(existing_coa) < len(DEFAULT_COA_ACCOUNTS)
        needs_fin = len(existing_accounts) == 0
        needs_cats = len(existing_inc_cats) == 0 or len(existing_exp_cats) == 0

        if not (needs_coa or needs_fin or needs_cats):
            return existing_coa

        db.scalar(
            select(Business.id).where(Business.id == business.id).with_for_update()
        )

        # Re-read under lock
        existing_coa = {
            row.code: row
            for row in db.scalars(
                select(ChartOfAccount).where(
                    ChartOfAccount.business_id == business.id
                )
            ).all()
        }
        for spec in DEFAULT_COA_ACCOUNTS:
            if spec.code not in existing_coa:
                acc = ChartOfAccount(
                    business_id=business.id,
                    code=spec.code,
                    name=spec.name,
                    account_type=spec.account_type,
                    normal_balance=normal_balance_for_type(spec.account_type),
                    description=spec.description,
                    is_system=True,
                    is_active=True,
                )
                db.add(acc)
                existing_coa[spec.code] = acc
        db.flush()

        existing_accounts = list(
            db.scalars(
                select(FinancialAccount).where(
                    FinancialAccount.business_id == business.id
                )
            ).all()
        )
        if not existing_accounts:
            actor_id = actor_user.id if actor_user else business.owner_user_id
            db.add_all(
                [
                    FinancialAccount(
                        business_id=business.id,
                        coa_account_id=existing_coa["1010"].id,
                        name="Cash Drawer",
                        account_type="cash",
                        currency=business.default_currency,
                        is_default=True,
                        is_active=True,
                        created_by_user_id=actor_id,
                    ),
                    FinancialAccount(
                        business_id=business.id,
                        coa_account_id=existing_coa["1020"].id,
                        name="Main Bank Account",
                        account_type="bank",
                        currency=business.default_currency,
                        is_default=True,
                        is_active=True,
                        created_by_user_id=actor_id,
                    ),
                    FinancialAccount(
                        business_id=business.id,
                        coa_account_id=existing_coa["1030"].id,
                        name="Mobile Money Wallet",
                        account_type="mobile_money",
                        currency=business.default_currency,
                        is_default=True,
                        is_active=True,
                        created_by_user_id=actor_id,
                    ),
                ]
            )
            db.flush()

        existing_inc_cats = {
            row.name.lower(): row
            for row in db.scalars(
                select(IncomeCategory).where(
                    IncomeCategory.business_id == business.id
                )
            ).all()
        }
        for cat_name, coa_code in DEFAULT_INCOME_CATEGORIES:
            if cat_name.lower() not in existing_inc_cats:
                db.add(
                    IncomeCategory(
                        business_id=business.id,
                        coa_account_id=existing_coa[coa_code].id,
                        name=cat_name,
                        is_active=True,
                    )
                )

        existing_exp_cats = {
            row.name.lower(): row
            for row in db.scalars(
                select(ExpenseCategory).where(
                    ExpenseCategory.business_id == business.id
                )
            ).all()
        }
        for cat_name, coa_code in DEFAULT_EXPENSE_CATEGORIES:
            if cat_name.lower() not in existing_exp_cats:
                db.add(
                    ExpenseCategory(
                        business_id=business.id,
                        coa_account_id=existing_coa[coa_code].id,
                        name=cat_name,
                        is_active=True,
                    )
                )
        db.flush()
        return existing_coa

    @staticmethod
    def resolve_financial_account(
        db: Session,
        business: Business,
        *,
        payment_method: str,
        financial_account_id: uuid.UUID | None = None,
        for_update: bool = True,
    ) -> FinancialAccount:
        AccountingService.ensure_business_defaults(db, business)
        if financial_account_id is not None:
            stmt = select(FinancialAccount).where(
                FinancialAccount.id == financial_account_id,
                FinancialAccount.business_id == business.id,
            )
            if for_update:
                stmt = stmt.with_for_update()
            acc = db.scalar(stmt)
            if acc is None:
                raise NotFoundError("Selected financial account does not exist")
            if not acc.is_active:
                raise ValidationDomainError("Selected financial account is inactive")
            return acc

        target_type = {
            "cash": "cash",
            "bank_transfer": "bank",
            "mobile_money": "mobile_money",
            "other": "cash",
        }.get(payment_method, "cash")

        stmt = (
            select(FinancialAccount)
            .where(
                FinancialAccount.business_id == business.id,
                FinancialAccount.is_active.is_(True),
                FinancialAccount.account_type == target_type,
            )
            .order_by(FinancialAccount.is_default.desc(), FinancialAccount.created_at.asc())
        )
        if for_update:
            stmt = stmt.with_for_update()
        acc = db.scalar(stmt)
        if acc is None:
            # Fallback to any active cash/other account
            fallback_stmt = (
                select(FinancialAccount)
                .where(
                    FinancialAccount.business_id == business.id,
                    FinancialAccount.is_active.is_(True),
                )
                .order_by(
                    FinancialAccount.is_default.desc(),
                    FinancialAccount.created_at.asc(),
                )
            )
            if for_update:
                fallback_stmt = fallback_stmt.with_for_update()
            acc = db.scalar(fallback_stmt)
        if acc is None:
            raise ValidationDomainError(
                "No active financial account configured for this business"
            )
        return acc

    @staticmethod
    def adjust_account_balance(
        db: Session, account: FinancialAccount, delta: Decimal
    ) -> None:
        account.current_balance = _money(Decimal(account.current_balance) + delta)
        db.add(account)

    @staticmethod
    def resolve_and_check_period(
        db: Session,
        business: Business,
        tx_date: datetime,
        *,
        allow_closed_override: bool = False,
    ) -> FinancialPeriod | None:
        try:
            tz = ZoneInfo(business.timezone or "Africa/Addis_Ababa")
        except Exception:
            tz = ZoneInfo("UTC")

        dt = tx_date if tx_date.tzinfo else tx_date.replace(tzinfo=ZoneInfo("UTC"))
        local_date = dt.astimezone(tz).date()

        periods = list(
            db.scalars(
                select(FinancialPeriod)
                .where(
                    FinancialPeriod.business_id == business.id,
                    FinancialPeriod.start_date <= local_date,
                    FinancialPeriod.end_date >= local_date,
                )
                .order_by(FinancialPeriod.period_type.asc())
            ).all()
        )
        for p in periods:
            if p.status == "locked":
                raise ConflictError(
                    f"Financial period '{p.name}' ({p.start_date} to {p.end_date}) is locked"
                )
            if p.status == "closed" and not allow_closed_override:
                raise ConflictError(
                    f"Financial period '{p.name}' is closed. Reopen or adjust with accounting authority."
                )
        return periods[0] if periods else None

    @staticmethod
    def _next_entry_number(db: Session, business_id: uuid.UUID) -> str:
        db.scalar(
            select(Business.id).where(Business.id == business_id).with_for_update()
        )
        cnt = int(
            db.scalar(
                select(func.count(JournalEntry.id)).where(
                    JournalEntry.business_id == business_id
                )
            )
            or 0
        )
        seq = cnt + 1
        while True:
            num = f"JE-{seq:05d}"
            exists = db.scalar(
                select(JournalEntry.id).where(
                    JournalEntry.business_id == business_id,
                    JournalEntry.entry_number == num,
                )
            )
            if exists is None:
                return num
            seq += 1

    @staticmethod
    def post_system_journal(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        entry_date: datetime,
        description: str,
        lines: list[JournalLineSpec],
        source_type: str | None = None,
        source_id: uuid.UUID | None = None,
        source_event: str | None = None,
        idempotency_key: str | None = None,
        allow_closed_override: bool = False,
    ) -> JournalEntry:
        """Validate double-entry balance and post an immutable journal entry idempotently."""
        if idempotency_key:
            existing = db.scalar(
                select(JournalEntry)
                .options(joinedload(JournalEntry.lines))
                .where(
                    JournalEntry.business_id == business.id,
                    JournalEntry.idempotency_key == idempotency_key,
                )
            )
            if existing is not None:
                return existing

        if source_type and source_id and source_event:
            existing_src = db.scalar(
                select(JournalEntry)
                .options(joinedload(JournalEntry.lines))
                .where(
                    JournalEntry.business_id == business.id,
                    JournalEntry.source_type == source_type,
                    JournalEntry.source_id == source_id,
                    JournalEntry.source_event == source_event,
                )
            )
            if existing_src is not None:
                return existing_src

        coa_map = AccountingService.ensure_business_defaults(
            db, business, actor_user=actor_user
        )
        coa_by_id = {
            row.id: row
            for row in db.scalars(
                select(ChartOfAccount).where(
                    ChartOfAccount.business_id == business.id
                )
            ).all()
        }

        period = AccountingService.resolve_and_check_period(
            db, business, entry_date, allow_closed_override=allow_closed_override
        )

        total_debit = Decimal("0.00")
        total_credit = Decimal("0.00")
        orm_lines: list[JournalEntryLine] = []

        for spec in lines:
            dr = _money(Decimal(spec.debit_amount))
            cr = _money(Decimal(spec.credit_amount))
            if dr == Decimal("0.00") and cr == Decimal("0.00"):
                continue
            if dr > Decimal("0.00") and cr > Decimal("0.00"):
                raise ValidationDomainError(
                    "A single journal line cannot have both debit and credit amounts"
                )
            if dr < Decimal("0.00") or cr < Decimal("0.00"):
                raise ValidationDomainError("Journal amounts cannot be negative")

            acc: ChartOfAccount | None = None
            if spec.account_id is not None:
                acc = coa_by_id.get(spec.account_id)
            elif spec.account_code is not None:
                acc = coa_map.get(spec.account_code)
            if acc is None:
                raise NotFoundError(
                    f"Chart of Accounts entry not found ({spec.account_code or spec.account_id})"
                )

            total_debit += dr
            total_credit += cr
            orm_lines.append(
                JournalEntryLine(
                    business_id=business.id,
                    account_id=acc.id,
                    description=spec.description,
                    debit_amount=dr,
                    credit_amount=cr,
                    partner_type=spec.partner_type,
                    partner_id=spec.partner_id,
                )
            )

        total_debit = _money(total_debit)
        total_credit = _money(total_credit)
        if not orm_lines or total_debit <= Decimal("0.00"):
            raise ValidationDomainError("Journal entry must have non-zero balanced lines")
        if total_debit != total_credit:
            raise ValidationDomainError(
                f"Unbalanced journal entry rejected: DR {total_debit} != CR {total_credit}"
            )

        now = utc_now()
        entry_number = AccountingService._next_entry_number(db, business.id)
        entry = JournalEntry(
            business_id=business.id,
            entry_number=entry_number,
            entry_date=entry_date,
            description=description[:300],
            status="posted",
            source_type=source_type,
            source_id=source_id,
            source_event=source_event,
            financial_period_id=period.id if period else None,
            idempotency_key=idempotency_key,
            total_debit=total_debit,
            total_credit=total_credit,
            created_by_user_id=actor_user.id,
            posted_by_user_id=actor_user.id,
            posted_at=now,
            lines=orm_lines,
        )
        db.add(entry)
        db.flush()
        return entry

    @staticmethod
    def reverse_journal_by_source(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        source_type: str,
        source_id: uuid.UUID,
        source_event: str,
        reversal_event: str,
        reason: str,
    ) -> JournalEntry | None:
        original = db.scalar(
            select(JournalEntry)
            .options(joinedload(JournalEntry.lines))
            .where(
                JournalEntry.business_id == business.id,
                JournalEntry.source_type == source_type,
                JournalEntry.source_id == source_id,
                JournalEntry.source_event == source_event,
            )
            .with_for_update(of=JournalEntry)
        )
        if original is None or original.status == "reversed":
            return None

        return AccountingService._create_reversal_entry(
            db,
            business=business,
            actor_user=actor_user,
            original=original,
            reason=reason,
            reversal_event=reversal_event,
        )

    @staticmethod
    def _create_reversal_entry(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        original: JournalEntry,
        reason: str,
        reversal_event: str | None = None,
    ) -> JournalEntry:
        AccountingService.resolve_and_check_period(
            db, business, utc_now(), allow_closed_override=True
        )
        rev_lines = [
            JournalLineSpec(
                account_id=line.account_id,
                debit_amount=Decimal(line.credit_amount),
                credit_amount=Decimal(line.debit_amount),
                description=f"Reversal: {line.description or original.description}"[:250],
                partner_type=line.partner_type,
                partner_id=line.partner_id,
            )
            for line in original.lines
        ]
        rev = AccountingService.post_system_journal(
            db,
            business=business,
            actor_user=actor_user,
            entry_date=utc_now(),
            description=f"Reversal of {original.entry_number}: {reason}",
            lines=rev_lines,
            source_type=original.source_type,
            source_id=original.source_id,
            source_event=reversal_event,
            allow_closed_override=True,
        )
        rev.reversed_entry_id = original.id
        original.status = "reversed"
        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="accounting.journal_reversed",
                target_type="journal_entry",
                target_id=original.id,
                details_json=json.dumps(
                    {
                        "original_entry": original.entry_number,
                        "reversal_entry": rev.entry_number,
                        "reason": reason,
                    }
                ),
            )
        )
        return rev

    @staticmethod
    def list_coa(db: Session, business: Business) -> list[ChartOfAccountResponse]:
        AccountingService.ensure_business_defaults(db, business)
        db.commit()

        accounts = list(
            db.scalars(
                select(ChartOfAccount)
                .where(ChartOfAccount.business_id == business.id)
                .order_by(ChartOfAccount.code.asc())
            ).all()
        )
        agg_rows = db.execute(
            select(
                JournalEntryLine.account_id,
                func.coalesce(func.sum(JournalEntryLine.debit_amount), 0),
                func.coalesce(func.sum(JournalEntryLine.credit_amount), 0),
            )
            .join(JournalEntry, JournalEntry.id == JournalEntryLine.journal_entry_id)
            .where(
                JournalEntryLine.business_id == business.id,
                JournalEntry.status.in_(["posted", "reversed"]),
            )
            .group_by(JournalEntryLine.account_id)
        ).all()
        totals = {acc_id: (Decimal(dr or 0), Decimal(cr or 0)) for acc_id, dr, cr in agg_rows}

        result: list[ChartOfAccountResponse] = []
        for acc in accounts:
            dr, cr = totals.get(acc.id, (Decimal("0.00"), Decimal("0.00")))
            bal = (dr - cr) if acc.normal_balance == "debit" else (cr - dr)
            result.append(to_coa_response(acc, balance=bal))
        return result

    @staticmethod
    def create_coa_account(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: ChartOfAccountCreateRequest,
    ) -> ChartOfAccountResponse:
        AccountingService.ensure_business_defaults(db, business, actor_user=actor_user)
        existing = db.scalar(
            select(ChartOfAccount).where(
                ChartOfAccount.business_id == business.id,
                func.lower(ChartOfAccount.code) == payload.code.lower(),
            )
        )
        if existing is not None:
            raise ConflictError(f"Account code '{payload.code}' already exists")

        acc = ChartOfAccount(
            business_id=business.id,
            code=payload.code,
            name=payload.name,
            account_type=payload.account_type,
            normal_balance=normal_balance_for_type(payload.account_type),
            description=payload.description,
            is_system=False,
            is_active=True,
        )
        db.add(acc)
        db.flush()
        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="accounting.coa_created",
                target_type="chart_of_account",
                target_id=acc.id,
                details_json=json.dumps({"code": acc.code, "name": acc.name}),
            )
        )
        db.commit()
        db.refresh(acc)
        return to_coa_response(acc)

    @staticmethod
    def update_coa_account(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        account_id: uuid.UUID,
        payload: ChartOfAccountUpdateRequest,
    ) -> ChartOfAccountResponse:
        acc = db.scalar(
            select(ChartOfAccount).where(
                ChartOfAccount.id == account_id,
                ChartOfAccount.business_id == business.id,
            )
        )
        if acc is None:
            raise NotFoundError("Account not found")

        updates = payload.model_dump(exclude_unset=True)
        if updates.get("is_active") is False and acc.is_system:
            raise ValidationDomainError("System accounts cannot be deactivated")

        for k, v in updates.items():
            setattr(acc, k, v)
        db.commit()
        db.refresh(acc)
        return to_coa_response(acc)

    @staticmethod
    def delete_coa_account(
        db: Session,
        *,
        business: Business,
        account_id: uuid.UUID,
    ) -> None:
        acc = db.scalar(
            select(ChartOfAccount).where(
                ChartOfAccount.id == account_id,
                ChartOfAccount.business_id == business.id,
            )
        )
        if acc is None:
            raise NotFoundError("Account not found")
        if acc.is_system:
            raise ConflictError("System accounts cannot be deleted")

        in_lines = db.scalar(
            select(JournalEntryLine.id).where(
                JournalEntryLine.business_id == business.id,
                JournalEntryLine.account_id == acc.id,
            )
        )
        if in_lines is not None:
            raise ConflictError(
                "Account is referenced by journal transactions and cannot be deleted"
            )
        db.delete(acc)
        db.commit()

    @staticmethod
    def list_journal_entries(
        db: Session,
        business_id: uuid.UUID,
        *,
        status: str | None = None,
        source_type: str | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[JournalEntryResponse], int]:
        filters = [JournalEntry.business_id == business_id]
        if status:
            filters.append(JournalEntry.status == status)
        if source_type:
            filters.append(JournalEntry.source_type == source_type)

        total = int(db.scalar(select(func.count(JournalEntry.id)).where(*filters)) or 0)
        rows = list(
            db.scalars(
                select(JournalEntry)
                .options(joinedload(JournalEntry.lines).joinedload(JournalEntryLine.account))
                .where(*filters)
                .order_by(JournalEntry.entry_date.desc(), JournalEntry.created_at.desc())
                .limit(limit)
                .offset(offset)
            )
            .unique()
            .all()
        )
        return [to_journal_entry_response(e) for e in rows], total

    @staticmethod
    def create_manual_journal_entry(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: JournalEntryCreateRequest,
    ) -> JournalEntryResponse:
        if payload.idempotency_key:
            existing = db.scalar(
                select(JournalEntry)
                .options(joinedload(JournalEntry.lines).joinedload(JournalEntryLine.account))
                .where(
                    JournalEntry.business_id == business.id,
                    JournalEntry.idempotency_key == payload.idempotency_key,
                )
            )
            if existing is not None:
                return to_journal_entry_response(existing)

        entry_date = payload.entry_date or utc_now()
        if payload.status == "draft":
            coa_ids = {
                row.id
                for row in db.scalars(
                    select(ChartOfAccount).where(
                        ChartOfAccount.business_id == business.id
                    )
                ).all()
            }
            total_dr = Decimal("0.00")
            total_cr = Decimal("0.00")
            orm_lines: list[JournalEntryLine] = []
            for li in payload.lines:
                if li.account_id not in coa_ids:
                    raise NotFoundError(f"Account {li.account_id} not found")
                dr = _money(li.debit_amount)
                cr = _money(li.credit_amount)
                if (dr > 0 and cr > 0) or (dr == 0 and cr == 0):
                    raise ValidationDomainError(
                        "Each line must have either a positive debit or positive credit"
                    )
                total_dr += dr
                total_cr += cr
                orm_lines.append(
                    JournalEntryLine(
                        business_id=business.id,
                        account_id=li.account_id,
                        description=li.description,
                        debit_amount=dr,
                        credit_amount=cr,
                    )
                )
            entry = JournalEntry(
                business_id=business.id,
                entry_number=AccountingService._next_entry_number(db, business.id),
                entry_date=entry_date,
                description=payload.description,
                status="draft",
                source_type="manual",
                idempotency_key=payload.idempotency_key,
                total_debit=_money(total_dr),
                total_credit=_money(total_cr),
                created_by_user_id=actor_user.id,
                lines=orm_lines,
            )
            db.add(entry)
            db.commit()
        else:
            specs = [
                JournalLineSpec(
                    account_id=li.account_id,
                    debit_amount=li.debit_amount,
                    credit_amount=li.credit_amount,
                    description=li.description,
                )
                for li in payload.lines
            ]
            entry = AccountingService.post_system_journal(
                db,
                business=business,
                actor_user=actor_user,
                entry_date=entry_date,
                description=payload.description,
                lines=specs,
                source_type="manual",
                idempotency_key=payload.idempotency_key,
            )
            db.commit()

        reloaded = db.scalar(
            select(JournalEntry)
            .options(joinedload(JournalEntry.lines).joinedload(JournalEntryLine.account))
            .where(JournalEntry.id == entry.id)
        )
        assert reloaded is not None
        return to_journal_entry_response(reloaded)

    @staticmethod
    def post_draft_journal_entry(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        entry_id: uuid.UUID,
    ) -> JournalEntryResponse:
        entry = db.scalar(
            select(JournalEntry)
            .options(joinedload(JournalEntry.lines).joinedload(JournalEntryLine.account))
            .where(JournalEntry.id == entry_id, JournalEntry.business_id == business.id)
            .with_for_update(of=JournalEntry)
        )
        if entry is None:
            raise NotFoundError("Journal entry not found")
        if entry.status != "draft":
            raise ConflictError("Only draft journal entries can be posted")

        period = AccountingService.resolve_and_check_period(
            db, business, entry.entry_date
        )
        if Decimal(entry.total_debit) <= Decimal("0.00") or Decimal(
            entry.total_debit
        ) != Decimal(entry.total_credit):
            raise ValidationDomainError(
                "Cannot post unbalanced or zero-total journal entry"
            )

        entry.status = "posted"
        entry.financial_period_id = period.id if period else None
        entry.posted_by_user_id = actor_user.id
        entry.posted_at = utc_now()
        db.commit()
        db.refresh(entry)
        return to_journal_entry_response(entry)

    @staticmethod
    def reverse_manual_entry(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        entry_id: uuid.UUID,
        payload: JournalEntryReverseRequest,
    ) -> JournalEntryResponse:
        original = db.scalar(
            select(JournalEntry)
            .options(joinedload(JournalEntry.lines).joinedload(JournalEntryLine.account))
            .where(JournalEntry.id == entry_id, JournalEntry.business_id == business.id)
            .with_for_update(of=JournalEntry)
        )
        if original is None:
            raise NotFoundError("Journal entry not found")
        if original.status == "draft":
            raise ValidationDomainError("Draft entries do not need reversal")
        if original.status == "reversed":
            raise ConflictError("Journal entry is already reversed")

        rev = AccountingService._create_reversal_entry(
            db,
            business=business,
            actor_user=actor_user,
            original=original,
            reason=payload.reason,
        )
        db.commit()
        reloaded = db.scalar(
            select(JournalEntry)
            .options(joinedload(JournalEntry.lines).joinedload(JournalEntryLine.account))
            .where(JournalEntry.id == rev.id)
        )
        assert reloaded is not None
        return to_journal_entry_response(reloaded)

    @staticmethod
    def get_trial_balance(db: Session, business: Business) -> TrialBalanceResponse:
        AccountingService.ensure_business_defaults(db, business)
        db.commit()
        coa_rows = AccountingService.list_coa(db, business)
        agg_rows = db.execute(
            select(
                JournalEntryLine.account_id,
                func.coalesce(func.sum(JournalEntryLine.debit_amount), 0),
                func.coalesce(func.sum(JournalEntryLine.credit_amount), 0),
            )
            .join(JournalEntry, JournalEntry.id == JournalEntryLine.journal_entry_id)
            .where(
                JournalEntryLine.business_id == business.id,
                JournalEntry.status.in_(["posted", "reversed"]),
            )
            .group_by(JournalEntryLine.account_id)
        ).all()
        totals = {acc_id: (_money(Decimal(dr or 0)), _money(Decimal(cr or 0))) for acc_id, dr, cr in agg_rows}

        rows: list[TrialBalanceRowResponse] = []
        grand_dr = Decimal("0.00")
        grand_cr = Decimal("0.00")
        for acc in coa_rows:
            dr, cr = totals.get(acc.id, (Decimal("0.00"), Decimal("0.00")))
            grand_dr += dr
            grand_cr += cr
            rows.append(
                TrialBalanceRowResponse(
                    account_id=acc.id,
                    code=acc.code,
                    name=acc.name,
                    account_type=acc.account_type,
                    normal_balance=acc.normal_balance,
                    total_debit=dr,
                    total_credit=cr,
                    net_balance=acc.balance,
                )
            )
        grand_dr = _money(grand_dr)
        grand_cr = _money(grand_cr)
        return TrialBalanceResponse(
            business_id=business.id,
            currency=business.default_currency,
            total_debit=grand_dr,
            total_credit=grand_cr,
            is_balanced=grand_dr == grand_cr,
            rows=rows,
        )

    @staticmethod
    def list_periods(
        db: Session, business_id: uuid.UUID
    ) -> list[FinancialPeriodResponse]:
        rows = list(
            db.scalars(
                select(FinancialPeriod)
                .where(FinancialPeriod.business_id == business_id)
                .order_by(FinancialPeriod.start_date.desc())
            ).all()
        )
        return [FinancialPeriodResponse.model_validate(p) for p in rows]

    @staticmethod
    def create_period(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: FinancialPeriodCreateRequest,
    ) -> FinancialPeriodResponse:
        if payload.end_date < payload.start_date:
            raise ValidationDomainError("Period end date cannot precede start date")

        existing = db.scalar(
            select(FinancialPeriod).where(
                FinancialPeriod.business_id == business.id,
                FinancialPeriod.period_type == payload.period_type,
                FinancialPeriod.start_date == payload.start_date,
                FinancialPeriod.end_date == payload.end_date,
            )
        )
        if existing is not None:
            raise ConflictError("A financial period for these exact dates already exists")

        period = FinancialPeriod(
            business_id=business.id,
            name=payload.name.strip(),
            period_type=payload.period_type,
            start_date=payload.start_date,
            end_date=payload.end_date,
            status="open",
            notes=payload.notes,
        )
        db.add(period)
        db.flush()
        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="accounting.period_created",
                target_type="financial_period",
                target_id=period.id,
                details_json=json.dumps({"name": period.name, "status": period.status}),
            )
        )
        db.commit()
        db.refresh(period)
        return FinancialPeriodResponse.model_validate(period)

    @staticmethod
    def update_period_status(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        period_id: uuid.UUID,
        payload: FinancialPeriodStatusRequest,
    ) -> FinancialPeriodResponse:
        period = db.scalar(
            select(FinancialPeriod)
            .where(
                FinancialPeriod.id == period_id,
                FinancialPeriod.business_id == business.id,
            )
            .with_for_update()
        )
        if period is None:
            raise NotFoundError("Financial period not found")
        if period.status == "locked" and payload.status != "locked":
            raise AuthorizationError("Locked financial periods cannot be reopened")

        period.status = payload.status
        if payload.notes is not None:
            period.notes = payload.notes
        if payload.status in {"closed", "locked"}:
            period.closed_by_user_id = actor_user.id
            period.closed_at = utc_now()

        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor_user.id,
                action="accounting.period_status_changed",
                target_type="financial_period",
                target_id=period.id,
                details_json=json.dumps({"name": period.name, "status": period.status}),
            )
        )
        db.commit()
        db.refresh(period)
        return FinancialPeriodResponse.model_validate(period)
