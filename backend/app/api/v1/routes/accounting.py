"""Accounting API endpoints: Chart of Accounts, Journal Entries, Trial Balance, and Periods."""

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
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
    TrialBalanceResponse,
)
from app.schemas.common import ApiResponse, PaginatedMeta, PaginatedResponse
from app.services.accounting_service import AccountingService

router = APIRouter(
    prefix="/businesses/{business_id}/accounting", tags=["Accounting"]
)


@router.get("/accounts", response_model=ApiResponse[list[ChartOfAccountResponse]])
def list_coa_accounts(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("accounting:read")),
) -> ApiResponse[list[ChartOfAccountResponse]]:
    return ApiResponse(data=AccountingService.list_coa(db, context.business))


@router.post(
    "/accounts",
    response_model=ApiResponse[ChartOfAccountResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_coa_account(
    payload: ChartOfAccountCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("accounting:manage")),
) -> ApiResponse[ChartOfAccountResponse]:
    acc = AccountingService.create_coa_account(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=acc, message="Account created successfully")


@router.patch(
    "/accounts/{account_id}", response_model=ApiResponse[ChartOfAccountResponse]
)
def update_coa_account(
    account_id: uuid.UUID,
    payload: ChartOfAccountUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("accounting:manage")),
) -> ApiResponse[ChartOfAccountResponse]:
    acc = AccountingService.update_coa_account(
        db,
        business=context.business,
        actor_user=current_user,
        account_id=account_id,
        payload=payload,
    )
    return ApiResponse(data=acc, message="Account updated successfully")


@router.delete(
    "/accounts/{account_id}",
    response_model=ApiResponse[dict],
)
def delete_coa_account(
    account_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("accounting:manage")),
) -> ApiResponse[dict]:
    AccountingService.delete_coa_account(
        db, business=context.business, account_id=account_id
    )
    return ApiResponse(data={"deleted": True}, message="Account deleted")


@router.get(
    "/journal-entries", response_model=PaginatedResponse[JournalEntryResponse]
)
def list_journal_entries(
    entry_status: str | None = Query(
        default=None, alias="status", pattern="^(draft|posted|reversed)$"
    ),
    source_type: str | None = Query(default=None, max_length=50),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("accounting:read")),
) -> PaginatedResponse[JournalEntryResponse]:
    items, total = AccountingService.list_journal_entries(
        db,
        context.business.id,
        status=entry_status,
        source_type=source_type,
        limit=limit,
        offset=offset,
    )
    return PaginatedResponse(
        data=items,
        meta=PaginatedMeta(total=total, limit=limit, offset=offset),
    )


@router.post(
    "/journal-entries",
    response_model=ApiResponse[JournalEntryResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_manual_journal_entry(
    payload: JournalEntryCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("accounting:manage")),
) -> ApiResponse[JournalEntryResponse]:
    entry = AccountingService.create_manual_journal_entry(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=entry, message="Journal entry recorded")


@router.post(
    "/journal-entries/{entry_id}/post",
    response_model=ApiResponse[JournalEntryResponse],
)
def post_draft_journal_entry(
    entry_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("accounting:manage")),
) -> ApiResponse[JournalEntryResponse]:
    entry = AccountingService.post_draft_journal_entry(
        db, business=context.business, actor_user=current_user, entry_id=entry_id
    )
    return ApiResponse(data=entry, message="Journal entry posted")


@router.post(
    "/journal-entries/{entry_id}/reverse",
    response_model=ApiResponse[JournalEntryResponse],
)
def reverse_journal_entry(
    entry_id: uuid.UUID,
    payload: JournalEntryReverseRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("accounting:manage")),
) -> ApiResponse[JournalEntryResponse]:
    rev = AccountingService.reverse_manual_entry(
        db,
        business=context.business,
        actor_user=current_user,
        entry_id=entry_id,
        payload=payload,
    )
    return ApiResponse(data=rev, message="Journal entry reversed")


@router.get("/trial-balance", response_model=ApiResponse[TrialBalanceResponse])
def get_trial_balance(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("accounting:read")),
) -> ApiResponse[TrialBalanceResponse]:
    return ApiResponse(data=AccountingService.get_trial_balance(db, context.business))


@router.get("/periods", response_model=ApiResponse[list[FinancialPeriodResponse]])
def list_financial_periods(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("accounting:read")),
) -> ApiResponse[list[FinancialPeriodResponse]]:
    return ApiResponse(data=AccountingService.list_periods(db, context.business.id))


@router.post(
    "/periods",
    response_model=ApiResponse[FinancialPeriodResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_financial_period(
    payload: FinancialPeriodCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("accounting:manage")),
) -> ApiResponse[FinancialPeriodResponse]:
    period = AccountingService.create_period(
        db, business=context.business, actor_user=current_user, payload=payload
    )
    return ApiResponse(data=period, message="Financial period created")


@router.patch(
    "/periods/{period_id}/status",
    response_model=ApiResponse[FinancialPeriodResponse],
)
def update_financial_period_status(
    period_id: uuid.UUID,
    payload: FinancialPeriodStatusRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("accounting:manage")),
) -> ApiResponse[FinancialPeriodResponse]:
    period = AccountingService.update_period_status(
        db,
        business=context.business,
        actor_user=current_user,
        period_id=period_id,
        payload=payload,
    )
    return ApiResponse(data=period, message="Financial period status updated")
