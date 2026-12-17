"""Pydantic schemas for Phase 4 Analytics & Business Performance Reports."""

from datetime import date, datetime
from decimal import Decimal
import uuid

from pydantic import BaseModel

from app.schemas.finance import FinanceSummaryResponse
from app.schemas.integrations import SmsProviderBalanceSummaryResponse
from app.schemas.inventory import InventorySummaryResponse
from app.schemas.purchases import PurchasesSummaryResponse
from app.schemas.sales import SalesSummaryResponse, Field


class DateWindowInfo(BaseModel):
    preset: str
    timezone: str
    start_date: date
    end_date: date
    start_utc: datetime
    end_utc: datetime


class TrendPoint(BaseModel):
    label: str
    period_start: date
    amount: Decimal
    secondary_amount: Decimal = Decimal("0.00")
    count: int = 0


class BreakdownRow(BaseModel):
    id: str | None = None
    name: str
    amount: Decimal
    quantity: Decimal = Decimal("0.000")
    count: int = 0
    secondary_amount: Decimal = Decimal("0.00")
    percentage: Decimal = Decimal("0.00")


class DashboardAnalyticsResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    total_sales_gross: Decimal
    total_revenue_net: Decimal
    total_cogs: Decimal
    gross_profit: Decimal
    other_income: Decimal
    total_expenses: Decimal
    net_profit: Decimal
    cash_balance: Decimal
    bank_balance: Decimal
    mobile_money_balance: Decimal
    total_liquid_balance: Decimal
    customer_receivables: Decimal
    supplier_payables: Decimal
    unpaid_expenses: Decimal
    inventory_value_wac: Decimal
    sales_count: int
    average_transaction_value: Decimal
    gross_profit_margin_pct: Decimal | None = None
    net_profit_margin_pct: Decimal | None = None
    sales_growth_pct: Decimal | None = None
    expense_growth_pct: Decimal | None = None
    has_complete_cost_data: bool = True
    previous_revenue_net: Decimal = Decimal("0.00")
    previous_expenses: Decimal = Decimal("0.00")


class SalesAnalyticsResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    total_sales_gross: Decimal
    total_revenue_net: Decimal
    total_discounts: Decimal
    total_tax: Decimal
    refunds_cancelled_amount: Decimal
    transaction_count: int
    average_transaction_value: Decimal
    cash_sales_amount: Decimal
    credit_outstanding_amount: Decimal
    payment_methods: list[BreakdownRow]
    daily_trend: list[TrendPoint]
    monthly_trend: list[TrendPoint]
    top_products: list[BreakdownRow]
    by_category: list[BreakdownRow]
    by_customer: list[BreakdownRow]
    by_employee: list[BreakdownRow]


class PurchaseAnalyticsResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    total_purchases: Decimal
    amount_paid: Decimal
    outstanding_payables: Decimal
    purchase_count: int
    total_quantity_received: Decimal
    payment_methods: list[BreakdownRow]
    daily_trend: list[TrendPoint]
    by_supplier: list[BreakdownRow]
    by_product: list[BreakdownRow]
    by_category: list[BreakdownRow]
    policy_note: str = (
        "Inventory purchases increase stock assets and accounts payable; "
        "they are tracked separately from operating expenses."
    )


class ProfitAndLossResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    accounting_policy: str
    gross_sales: Decimal
    discounts: Decimal
    sales_tax_excluded: Decimal
    net_sales_revenue: Decimal
    cost_of_goods_sold: Decimal
    gross_profit: Decimal
    gross_profit_margin_pct: Decimal | None = None
    operating_expenses_total: Decimal
    operating_expenses_by_category: list[BreakdownRow]
    operating_profit: Decimal
    other_income: Decimal
    net_profit: Decimal
    net_profit_margin_pct: Decimal | None = None
    has_complete_cost_data: bool = True
    periodic_breakdown: list[TrendPoint]


class CashFlowResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    opening_cash_balance: Decimal
    cash_from_sales_and_receivables: Decimal
    other_income_received: Decimal
    total_cash_inflows: Decimal
    payments_to_suppliers: Decimal
    operating_expenses_paid: Decimal
    other_cash_outflows: Decimal
    total_cash_outflows: Decimal
    net_cash_flow: Decimal
    internal_transfers_volume: Decimal
    closing_cash_balance: Decimal
    note: str = (
        "Cash flow reflects actual money inflows and outflows across cash, bank, "
        "and mobile money accounts; it differs from accrual Profit & Loss."
    )


class InventoryProductValuationRow(BaseModel):
    product_id: uuid.UUID
    name: str
    sku: str
    unit: str
    category_name: str | None = None
    current_stock: Decimal
    weighted_avg_cost: Decimal
    selling_price: Decimal
    stock_value_wac: Decimal
    estimated_retail_value: Decimal
    units_sold_in_period: Decimal = Decimal("0.000")
    sales_revenue_in_period: Decimal = Decimal("0.00")
    cogs_in_period: Decimal = Decimal("0.00")
    gross_profit_in_period: Decimal = Decimal("0.00")
    is_low_stock: bool
    is_out_of_stock: bool


class InventoryAnalyticsResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    total_products: int
    total_stock_units: Decimal
    total_valuation_wac: Decimal
    estimated_retail_value: Decimal
    low_stock_count: int
    out_of_stock_count: int
    stock_in_qty: Decimal
    stock_out_qty: Decimal
    manual_adjustments_net_qty: Decimal
    inventory_turnover_ratio: Decimal | None = None
    by_category: list[BreakdownRow]
    fast_moving_products: list[InventoryProductValuationRow]
    slow_moving_products: list[InventoryProductValuationRow]
    low_stock_products: list[InventoryProductValuationRow]


class ExpenseAnalyticsResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    total_expenses: Decimal
    paid_expenses: Decimal
    unpaid_expenses: Decimal
    expense_count: int
    previous_period_total: Decimal
    expense_growth_pct: Decimal | None = None
    by_category: list[BreakdownRow]
    daily_trend: list[TrendPoint]
    monthly_trend: list[TrendPoint]


class CustomerAnalyticsResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    total_customers: int
    active_credit_customers: int
    total_customer_sales: Decimal
    total_receivables: Decimal
    overdue_receivables: Decimal
    collection_rate_pct: Decimal | None = None
    top_customers: list[BreakdownRow]


class SupplierAnalyticsResponse(BaseModel):
    business_id: uuid.UUID
    currency: str
    window: DateWindowInfo
    total_suppliers: int
    active_payable_suppliers: int
    total_supplier_purchases: Decimal
    total_payables: Decimal
    overdue_payables: Decimal
    top_suppliers: list[BreakdownRow]


class DashboardOverviewResponse(BaseModel):
    inventory_summary: InventorySummaryResponse
    sales_summary: SalesSummaryResponse | None = None
    purchases_summary: PurchasesSummaryResponse | None = None
    finance_summary: FinanceSummaryResponse | None = None
    dashboard_analytics: DashboardAnalyticsResponse | None = None
    sms_balances: SmsProviderBalanceSummaryResponse | None = None
