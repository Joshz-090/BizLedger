"""Phase 4 Business Analytics & Financial Reporting endpoints."""

from datetime import date
import uuid

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.api.dependencies import require_permission
from app.database.session import get_db
from app.permissions.guard import BusinessContext
from app.schemas.analytics import (
    CashFlowResponse,
    CustomerAnalyticsResponse,
    DashboardAnalyticsResponse,
    ExpenseAnalyticsResponse,
    InventoryAnalyticsResponse,
    ProfitAndLossResponse,
    PurchaseAnalyticsResponse,
    SalesAnalyticsResponse,
    SupplierAnalyticsResponse,
)
from app.schemas.common import ApiResponse
from app.services.analytics_service import AnalyticsService

router = APIRouter(
    prefix="/businesses/{business_id}/analytics", tags=["Analytics"]
)


@router.get("/dashboard", response_model=ApiResponse[DashboardAnalyticsResponse])
def get_dashboard_analytics(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[DashboardAnalyticsResponse]:
    return ApiResponse(
        data=AnalyticsService.get_dashboard(
            db, context.business, preset=preset, start_date=start_date, end_date=end_date
        )
    )


@router.get("/sales", response_model=ApiResponse[SalesAnalyticsResponse])
def get_sales_analytics(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    product_id: uuid.UUID | None = Query(default=None),
    category_id: uuid.UUID | None = Query(default=None),
    customer_id: uuid.UUID | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[SalesAnalyticsResponse]:
    return ApiResponse(
        data=AnalyticsService.get_sales_analytics(
            db,
            context.business,
            preset=preset,
            start_date=start_date,
            end_date=end_date,
            product_id=product_id,
            category_id=category_id,
            customer_id=customer_id,
        )
    )


@router.get("/purchases", response_model=ApiResponse[PurchaseAnalyticsResponse])
def get_purchase_analytics(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    supplier_id: uuid.UUID | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[PurchaseAnalyticsResponse]:
    return ApiResponse(
        data=AnalyticsService.get_purchase_analytics(
            db,
            context.business,
            preset=preset,
            start_date=start_date,
            end_date=end_date,
            supplier_id=supplier_id,
        )
    )


@router.get(
    "/profit-and-loss", response_model=ApiResponse[ProfitAndLossResponse]
)
def get_profit_and_loss(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[ProfitAndLossResponse]:
    return ApiResponse(
        data=AnalyticsService.get_profit_and_loss(
            db, context.business, preset=preset, start_date=start_date, end_date=end_date
        )
    )


@router.get("/cash-flow", response_model=ApiResponse[CashFlowResponse])
def get_cash_flow(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[CashFlowResponse]:
    return ApiResponse(
        data=AnalyticsService.get_cash_flow(
            db, context.business, preset=preset, start_date=start_date, end_date=end_date
        )
    )


@router.get("/inventory", response_model=ApiResponse[InventoryAnalyticsResponse])
def get_inventory_analytics(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[InventoryAnalyticsResponse]:
    return ApiResponse(
        data=AnalyticsService.get_inventory_analytics(
            db, context.business, preset=preset, start_date=start_date, end_date=end_date
        )
    )


@router.get("/expenses", response_model=ApiResponse[ExpenseAnalyticsResponse])
def get_expense_analytics(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[ExpenseAnalyticsResponse]:
    return ApiResponse(
        data=AnalyticsService.get_expense_analytics(
            db, context.business, preset=preset, start_date=start_date, end_date=end_date
        )
    )


@router.get("/customers", response_model=ApiResponse[CustomerAnalyticsResponse])
def get_customer_analytics(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[CustomerAnalyticsResponse]:
    return ApiResponse(
        data=AnalyticsService.get_customer_analytics(
            db, context.business, preset=preset, start_date=start_date, end_date=end_date
        )
    )


@router.get("/suppliers", response_model=ApiResponse[SupplierAnalyticsResponse])
def get_supplier_analytics(
    preset: str = Query(
        default="this_month",
        pattern="^(today|yesterday|this_week|last_week|this_month|last_month|this_year|custom)$",
    ),
    start_date: date | None = Query(default=None),
    end_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("analytics:read")),
) -> ApiResponse[SupplierAnalyticsResponse]:
    return ApiResponse(
        data=AnalyticsService.get_supplier_analytics(
            db, context.business, preset=preset, start_date=start_date, end_date=end_date
        )
    )
