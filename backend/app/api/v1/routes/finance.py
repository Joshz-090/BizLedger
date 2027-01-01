"""Financial management endpoints: Accounts, Transfers, Income, Expenses, Debt Statements & Adjustments."""

from datetime import date, datetime
import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.common import ApiResponse, PaginatedMeta, PaginatedResponse
from app.schemas.finance import (
    AccountLedgerEntryResponse,
    AccountTransferCreateRequest,
    AccountTransferResponse,
    CashClosingCreateRequest,
    CashClosingPreviewResponse,
    CashClosingResponse,
    DebtAgingReportResponse,
    ExpenseCategoryCreateRequest,
    ExpenseCategoryResponse,
    ExpenseCreateRequest,
    ExpensePaymentCreateRequest,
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
    PartnerDebtStatementResponse,
)
from app.services.finance_service import FinanceService

router = APIRouter(prefix="/businesses/{business_id}/finance", tags=["Finance"])


@router.get("/summary", response_model=ApiResponse[FinanceSummaryResponse])
def get_finance_summary(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> ApiResponse[FinanceSummaryResponse]:
    return ApiResponse(data=FinanceService.get_summary(db, context.business))


# --- Accounts & Transfers ---


@router.get("/accounts", response_model=ApiResponse[list[FinancialAccountResponse]])
def list_financial_accounts(
    include_inactive: bool = Query(default=False),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> ApiResponse[list[FinancialAccountResponse]]:
    return ApiResponse(
        data=FinanceService.list_accounts(
            db, context.business, include_inactive=include_inactive
        )
    )


@router.post(
    "/accounts",
    response_model=ApiResponse[FinancialAccountResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_financial_account(
    payload: FinancialAccountCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("finance:manage")),
) -> ApiResponse[FinancialAccountResponse]:
    acc = FinanceService.create_account(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=acc, message="Financial account created")


@router.patch(
    "/accounts/{account_id}", response_model=ApiResponse[FinancialAccountResponse]
)
def update_financial_account(
    account_id: uuid.UUID,
    payload: FinancialAccountUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("finance:manage")),
) -> ApiResponse[FinancialAccountResponse]:
    acc = FinanceService.update_account(
        db,
        business=context.business,
        actor_user=current_user,
        account_id=account_id,
        payload=payload,
    )
    return ApiResponse(data=acc, message="Financial account updated")


@router.get(
    "/accounts/{account_id}/ledger",
    response_model=ApiResponse[list[AccountLedgerEntryResponse]],
)
def get_financial_account_ledger(
    account_id: uuid.UUID,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> ApiResponse[list[AccountLedgerEntryResponse]]:
    rows = FinanceService.get_account_ledger(
        db, context.business, account_id, limit=limit, offset=offset
    )
    return ApiResponse(data=rows)


@router.get("/transfers", response_model=PaginatedResponse[AccountTransferResponse])
def list_transfers(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> PaginatedResponse[AccountTransferResponse]:
    items, total = FinanceService.list_transfers(
        db, context.business.id, limit=limit, offset=offset
    )
    return PaginatedResponse(
        data=items, meta=PaginatedMeta(total=total, limit=limit, offset=offset)
    )


@router.post(
    "/transfers",
    response_model=ApiResponse[AccountTransferResponse],
    status_code=status.HTTP_201_CREATED,
)
def transfer_funds(
    payload: AccountTransferCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("finance:manage")),
) -> ApiResponse[AccountTransferResponse]:
    trf = FinanceService.transfer_funds(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=trf, message="Funds transferred successfully")


# --- Income ---


@router.get(
    "/income/categories", response_model=ApiResponse[list[IncomeCategoryResponse]]
)
def list_income_categories(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("income:read")),
) -> ApiResponse[list[IncomeCategoryResponse]]:
    return ApiResponse(
        data=FinanceService.list_income_categories(db, context.business)
    )


@router.post(
    "/income/categories",
    response_model=ApiResponse[IncomeCategoryResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_income_category(
    payload: IncomeCategoryCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("income:write")),
) -> ApiResponse[IncomeCategoryResponse]:
    cat = FinanceService.create_income_category(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=cat, message="Income category created")


@router.get("/income", response_model=PaginatedResponse[IncomeResponse])
def list_income_records(
    search: str | None = Query(default=None, max_length=120),
    category_id: uuid.UUID | None = Query(default=None),
    income_status: str | None = Query(
        default=None, alias="status", pattern="^(draft|posted|cancelled)$"
    ),
    date_from: datetime | None = Query(default=None),
    date_to: datetime | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("income:read")),
) -> PaginatedResponse[IncomeResponse]:
    items, total = FinanceService.list_income_records(
        db,
        context.business.id,
        search=search,
        category_id=category_id,
        status=income_status,
        date_from=date_from,
        date_to=date_to,
        limit=limit,
        offset=offset,
    )
    return PaginatedResponse(
        data=items, meta=PaginatedMeta(total=total, limit=limit, offset=offset)
    )


@router.post(
    "/income",
    response_model=ApiResponse[IncomeResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_income_record(
    payload: IncomeCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("income:write")),
) -> ApiResponse[IncomeResponse]:
    rec = FinanceService.create_income_record(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=rec, message="Income recorded")


@router.patch("/income/{income_id}", response_model=ApiResponse[IncomeResponse])
def update_income_record(
    income_id: uuid.UUID,
    payload: IncomeUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("income:write")),
) -> ApiResponse[IncomeResponse]:
    rec = FinanceService.update_income_record(
        db,
        business=context.business,
        actor_user=current_user,
        income_id=income_id,
        payload=payload,
    )
    return ApiResponse(data=rec, message="Income updated")


# --- Expenses ---


@router.get(
    "/expenses/categories", response_model=ApiResponse[list[ExpenseCategoryResponse]]
)
def list_expense_categories(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("expense:read")),
) -> ApiResponse[list[ExpenseCategoryResponse]]:
    return ApiResponse(
        data=FinanceService.list_expense_categories(db, context.business)
    )


@router.post(
    "/expenses/categories",
    response_model=ApiResponse[ExpenseCategoryResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_expense_category(
    payload: ExpenseCategoryCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("expense:write")),
) -> ApiResponse[ExpenseCategoryResponse]:
    cat = FinanceService.create_expense_category(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=cat, message="Expense category created")


@router.get("/expenses", response_model=PaginatedResponse[ExpenseResponse])
def list_expenses(
    search: str | None = Query(default=None, max_length=120),
    category_id: uuid.UUID | None = Query(default=None),
    payment_status: str | None = Query(
        default=None, pattern="^(unpaid|partial|paid|void)$"
    ),
    expense_status: str | None = Query(
        default=None, alias="status", pattern="^(draft|posted|cancelled)$"
    ),
    date_from: datetime | None = Query(default=None),
    date_to: datetime | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("expense:read")),
) -> PaginatedResponse[ExpenseResponse]:
    items, total = FinanceService.list_expenses(
        db,
        context.business.id,
        search=search,
        category_id=category_id,
        payment_status=payment_status,
        status=expense_status,
        date_from=date_from,
        date_to=date_to,
        limit=limit,
        offset=offset,
    )
    return PaginatedResponse(
        data=items, meta=PaginatedMeta(total=total, limit=limit, offset=offset)
    )


@router.post(
    "/expenses",
    response_model=ApiResponse[ExpenseResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_expense(
    payload: ExpenseCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("expense:write")),
) -> ApiResponse[ExpenseResponse]:
    rec = FinanceService.create_expense(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=rec, message="Expense recorded")


@router.patch("/expenses/{expense_id}", response_model=ApiResponse[ExpenseResponse])
def update_expense(
    expense_id: uuid.UUID,
    payload: ExpenseUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("expense:write")),
) -> ApiResponse[ExpenseResponse]:
    rec = FinanceService.update_expense(
        db,
        business=context.business,
        actor_user=current_user,
        expense_id=expense_id,
        payload=payload,
    )
    return ApiResponse(data=rec, message="Expense updated")


@router.post(
    "/expenses/{expense_id}/payments",
    response_model=ApiResponse[ExpenseResponse],
)
def record_expense_payment(
    expense_id: uuid.UUID,
    payload: ExpensePaymentCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("expense:write")),
) -> ApiResponse[ExpenseResponse]:
    rec = FinanceService.record_expense_payment(
        db,
        business=context.business,
        actor_user=current_user,
        expense_id=expense_id,
        payload=payload,
    )
    return ApiResponse(data=rec, message="Expense payment recorded")


# --- Receivables, Payables & Audited Adjustments ---


@router.get(
    "/receivables/statement/{customer_id}",
    response_model=ApiResponse[PartnerDebtStatementResponse],
)
def get_customer_debt_statement(
    customer_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> ApiResponse[PartnerDebtStatementResponse]:
    return ApiResponse(
        data=FinanceService.get_customer_statement(db, context.business, customer_id)
    )


@router.get("/receivables/aging", response_model=ApiResponse[DebtAgingReportResponse])
def get_receivables_aging(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> ApiResponse[DebtAgingReportResponse]:
    return ApiResponse(data=FinanceService.get_receivables_aging(db, context.business))


@router.get(
    "/payables/statement/{supplier_id}",
    response_model=ApiResponse[PartnerDebtStatementResponse],
)
def get_supplier_debt_statement(
    supplier_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> ApiResponse[PartnerDebtStatementResponse]:
    return ApiResponse(
        data=FinanceService.get_supplier_statement(db, context.business, supplier_id)
    )


@router.get("/payables/aging", response_model=ApiResponse[DebtAgingReportResponse])
def get_payables_aging(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> ApiResponse[DebtAgingReportResponse]:
    return ApiResponse(data=FinanceService.get_payables_aging(db, context.business))


@router.post(
    "/adjustments",
    response_model=ApiResponse[FinancialAdjustmentResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_financial_adjustment(
    payload: FinancialAdjustmentCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("finance:manage")),
) -> ApiResponse[FinancialAdjustmentResponse]:
    adj = FinanceService.create_adjustment(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=adj, message="Financial adjustment recorded")


# --- End-of-Day Cash Register Reconciliation ---


@router.get(
    "/cash-closings/preview",
    response_model=ApiResponse[CashClosingPreviewResponse],
)
def preview_cash_closing(
    financial_account_id: uuid.UUID | None = Query(default=None),
    closing_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> ApiResponse[CashClosingPreviewResponse]:
    return ApiResponse(
        data=FinanceService.preview_cash_closing(
            db,
            context.business,
            financial_account_id=financial_account_id,
            closing_date=closing_date,
        )
    )


@router.get(
    "/cash-closings",
    response_model=PaginatedResponse[CashClosingResponse],
)
def list_cash_closings(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("finance:read")),
) -> PaginatedResponse[CashClosingResponse]:
    items, total = FinanceService.list_cash_closings(
        db, context.business, limit=limit, offset=offset
    )
    return PaginatedResponse(
        data=items, meta=PaginatedMeta(total=total, limit=limit, offset=offset)
    )


@router.post(
    "/cash-closings",
    response_model=ApiResponse[CashClosingResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_cash_closing(
    payload: CashClosingCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("finance:manage")),
) -> ApiResponse[CashClosingResponse]:
    closing = FinanceService.create_cash_closing(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=closing, message="Cash closing completed")
