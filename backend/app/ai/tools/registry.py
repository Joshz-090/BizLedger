"""Read-only Business Intelligence tools strictly enforcing RBAC, tenant isolation & Pydantic schemas."""

from collections.abc import Callable
from dataclasses import dataclass
from decimal import Decimal
import json
from typing import Any
import uuid

from pydantic import BaseModel, ValidationError
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.ai.providers.base import AIToolSpec
from app.ai.security import sanitize_tool_payload
from app.ai.tools.schemas import (
    CustomerDebtToolInput,
    EmptyFilterInput,
    PeriodToolInput,
    ProductHistoryToolInput,
    ProposeBusinessActionToolInput,
    RankedPeriodToolInput,
    SupplierDebtToolInput,
)
from app.models.user import User
from app.schemas.ai import AIActionProposalCreateRequest
from app.core.exceptions import AuthorizationError, NotFoundError, ValidationDomainError
from app.models.catalog import Product
from app.models.partners import Customer, Supplier
from app.permissions.guard import BusinessContext
from app.services.analytics_service import AnalyticsService
from app.services.finance_service import FinanceService
from app.services.inventory_service import InventoryService

ToolHandler = Callable[[Session, BusinessContext, BaseModel], dict[str, Any]]


@dataclass(frozen=True)
class RegisteredAITool:
    name: str
    description: str
    required_permissions: tuple[str, ...]
    input_model: type[BaseModel]
    handler: ToolHandler

    def to_spec(self) -> AIToolSpec:
        return AIToolSpec(
            name=self.name,
            description=self.description,
            parameters_schema=self.input_model.model_json_schema(),
        )


def _dump(model_or_dict: Any) -> dict[str, Any]:
    if hasattr(model_or_dict, "model_dump"):
        raw = model_or_dict.model_dump(mode="json")
    else:
        raw = model_or_dict
    return sanitize_tool_payload(raw)


def _window_kwargs(inp: PeriodToolInput) -> dict[str, Any]:
    return {
        "preset": inp.preset,
        "start_date": inp.start_date,
        "end_date": inp.end_date,
    }


# ---------------------------------------------------------------------------
# Sales Tools
# ---------------------------------------------------------------------------


def _get_sales_summary(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    data = AnalyticsService.get_sales_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": data.currency,
            "window": data.window,
            "total_sales_gross": data.total_sales_gross,
            "total_revenue_net": data.total_revenue_net,
            "total_discounts": data.total_discounts,
            "total_tax": data.total_tax,
            "refunds_cancelled_amount": data.refunds_cancelled_amount,
            "transaction_count": data.transaction_count,
            "average_transaction_value": data.average_transaction_value,
            "cash_sales_amount": data.cash_sales_amount,
            "credit_outstanding_amount": data.credit_outstanding_amount,
            "payment_methods": data.payment_methods,
        }
    )


def _get_sales_by_period(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    data = AnalyticsService.get_sales_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": data.currency,
            "window": data.window,
            "daily_trend": data.daily_trend[-20:],
            "monthly_trend": data.monthly_trend[-12:],
        }
    )


def _get_top_selling_products(
    db: Session, ctx: BusinessContext, inp: RankedPeriodToolInput
) -> dict[str, Any]:
    data = AnalyticsService.get_sales_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": data.currency,
            "window": data.window,
            "top_products": data.top_products[: inp.limit],
        }
    )


def _get_sales_by_category(
    db: Session, ctx: BusinessContext, inp: RankedPeriodToolInput
) -> dict[str, Any]:
    data = AnalyticsService.get_sales_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": data.currency,
            "window": data.window,
            "by_category": data.by_category[: inp.limit],
        }
    )


def _get_sales_by_customer(
    db: Session, ctx: BusinessContext, inp: RankedPeriodToolInput
) -> dict[str, Any]:
    data = AnalyticsService.get_sales_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": data.currency,
            "window": data.window,
            "by_customer": data.by_customer[: inp.limit],
        }
    )


def _compare_sales_periods(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    dash = AnalyticsService.get_dashboard(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": dash.currency,
            "window": dash.window,
            "current_net_revenue": dash.total_revenue_net,
            "previous_net_revenue": dash.previous_revenue_net,
            "sales_growth_pct": dash.sales_growth_pct,
            "sales_count": dash.sales_count,
        }
    )


# ---------------------------------------------------------------------------
# Financial Tools
# ---------------------------------------------------------------------------


def _get_revenue_summary(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    dash = AnalyticsService.get_dashboard(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": dash.currency,
            "window": dash.window,
            "total_sales_gross": dash.total_sales_gross,
            "total_revenue_net": dash.total_revenue_net,
            "other_income": dash.other_income,
            "sales_count": dash.sales_count,
            "average_transaction_value": dash.average_transaction_value,
        }
    )


def _get_expense_summary(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    data = AnalyticsService.get_expense_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(data)


def _get_profit_and_loss(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    data = AnalyticsService.get_profit_and_loss(db, ctx.business, **_window_kwargs(inp))
    return _dump(data)


def _get_cash_flow(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    data = AnalyticsService.get_cash_flow(db, ctx.business, **_window_kwargs(inp))
    return _dump(data)


def _get_financial_account_balances(
    db: Session, ctx: BusinessContext, _inp: EmptyFilterInput
) -> dict[str, Any]:
    summary = FinanceService.get_summary(db, ctx.business)
    return _dump(
        {
            "currency": summary.currency,
            "total_cash_and_bank": summary.total_cash_and_bank,
            "cash_balance": summary.cash_balance,
            "bank_balance": summary.bank_balance,
            "mobile_money_balance": summary.mobile_money_balance,
            "accounts": [
                {
                    "id": str(a.id),
                    "name": a.name,
                    "account_type": a.account_type,
                    "current_balance": str(a.current_balance),
                    "is_default": a.is_default,
                }
                for a in summary.accounts[:20]
            ],
        }
    )


# ---------------------------------------------------------------------------
# Debt Tools
# ---------------------------------------------------------------------------


def _get_customer_receivables(
    db: Session, ctx: BusinessContext, inp: CustomerDebtToolInput
) -> dict[str, Any]:
    aging = FinanceService.get_receivables_aging(db, ctx.business)
    return _dump(
        {
            "currency": aging.currency,
            "total_receivables": aging.totals.total,
            "overdue_receivables": (
                aging.totals.days_1_30
                + aging.totals.days_31_60
                + aging.totals.days_61_90
                + aging.totals.days_over_90
            ),
            "totals_by_bucket": aging.totals,
            "partners": [
                {
                    "partner_id": str(p.partner_id),
                    "partner_name": p.partner_name,
                    "total": str(p.buckets.total),
                    "current": str(p.buckets.current),
                    "days_1_30": str(p.buckets.days_1_30),
                    "days_31_60": str(p.buckets.days_31_60),
                    "days_61_90": str(p.buckets.days_61_90),
                    "days_over_90": str(p.buckets.days_over_90),
                }
                for p in aging.partners[: inp.limit]
            ],
        }
    )


def _get_customer_debt_details(
    db: Session, ctx: BusinessContext, inp: CustomerDebtToolInput
) -> dict[str, Any]:
    if inp.customer_id is None:
        top_debtors = list(
            db.scalars(
                select(Customer)
                .where(
                    Customer.business_id == ctx.business.id,
                    Customer.current_balance > Decimal("0"),
                )
                .order_by(Customer.current_balance.desc())
                .limit(inp.limit)
            ).all()
        )
        return _dump(
            {
                "currency": ctx.business.default_currency,
                "customers": [
                    {
                        "id": str(c.id),
                        "name": c.name,
                        "current_balance": str(c.current_balance),
                    }
                    for c in top_debtors
                ],
            }
        )
    stmt = FinanceService.get_customer_statement(db, ctx.business, inp.customer_id)
    return _dump(
        {
            "partner_name": stmt.partner_name,
            "currency": stmt.currency,
            "total_billed": stmt.total_billed,
            "total_paid_or_credited": stmt.total_paid_or_credited,
            "closing_balance": stmt.closing_balance,
            "overdue_balance": stmt.overdue_balance,
            "recent_lines": stmt.lines[-inp.limit :],
        }
    )


def _get_supplier_payables(
    db: Session, ctx: BusinessContext, inp: SupplierDebtToolInput
) -> dict[str, Any]:
    aging = FinanceService.get_payables_aging(db, ctx.business)
    return _dump(
        {
            "currency": aging.currency,
            "total_payables": aging.totals.total,
            "overdue_payables": (
                aging.totals.days_1_30
                + aging.totals.days_31_60
                + aging.totals.days_61_90
                + aging.totals.days_over_90
            ),
            "totals_by_bucket": aging.totals,
            "partners": [
                {
                    "partner_id": str(p.partner_id),
                    "partner_name": p.partner_name,
                    "total": str(p.buckets.total),
                    "current": str(p.buckets.current),
                    "days_1_30": str(p.buckets.days_1_30),
                    "days_31_60": str(p.buckets.days_31_60),
                    "days_61_90": str(p.buckets.days_61_90),
                    "days_over_90": str(p.buckets.days_over_90),
                }
                for p in aging.partners[: inp.limit]
            ],
        }
    )


def _get_supplier_debt_details(
    db: Session, ctx: BusinessContext, inp: SupplierDebtToolInput
) -> dict[str, Any]:
    if inp.supplier_id is None:
        top_creditors = list(
            db.scalars(
                select(Supplier)
                .where(
                    Supplier.business_id == ctx.business.id,
                    Supplier.current_balance > Decimal("0"),
                )
                .order_by(Supplier.current_balance.desc())
                .limit(inp.limit)
            ).all()
        )
        return _dump(
            {
                "currency": ctx.business.default_currency,
                "suppliers": [
                    {
                        "id": str(s.id),
                        "name": s.name,
                        "current_balance": str(s.current_balance),
                    }
                    for s in top_creditors
                ],
            }
        )
    stmt = FinanceService.get_supplier_statement(db, ctx.business, inp.supplier_id)
    return _dump(
        {
            "partner_name": stmt.partner_name,
            "currency": stmt.currency,
            "total_billed": stmt.total_billed,
            "total_paid_or_credited": stmt.total_paid_or_credited,
            "closing_balance": stmt.closing_balance,
            "overdue_balance": stmt.overdue_balance,
            "recent_lines": stmt.lines[-inp.limit :],
        }
    )


def _get_overdue_balances(
    db: Session, ctx: BusinessContext, inp: EmptyFilterInput
) -> dict[str, Any]:
    ar = FinanceService.get_receivables_aging(db, ctx.business)
    ap = FinanceService.get_payables_aging(db, ctx.business)
    ar_overdue = [
        {
            "customer": p.partner_name,
            "overdue_amount": str(
                p.buckets.days_1_30
                + p.buckets.days_31_60
                + p.buckets.days_61_90
                + p.buckets.days_over_90
            ),
        }
        for p in ar.partners
        if (p.buckets.days_1_30 + p.buckets.days_31_60 + p.buckets.days_61_90 + p.buckets.days_over_90)
        > Decimal("0")
    ]
    ap_overdue = [
        {
            "supplier": p.partner_name,
            "overdue_amount": str(
                p.buckets.days_1_30
                + p.buckets.days_31_60
                + p.buckets.days_61_90
                + p.buckets.days_over_90
            ),
        }
        for p in ap.partners
        if (p.buckets.days_1_30 + p.buckets.days_31_60 + p.buckets.days_61_90 + p.buckets.days_over_90)
        > Decimal("0")
    ]
    return _dump(
        {
            "currency": ctx.business.default_currency,
            "overdue_receivables": ar_overdue[: inp.limit],
            "overdue_payables": ap_overdue[: inp.limit],
        }
    )


# ---------------------------------------------------------------------------
# Inventory Tools
# ---------------------------------------------------------------------------


def _get_inventory_summary(db: Session, ctx: BusinessContext, _inp: EmptyFilterInput) -> dict[str, Any]:
    summary = InventoryService.get_summary(db, ctx.business)
    return _dump(
        {
            "currency": summary.currency,
            "total_products": summary.total_products,
            "archived_products": summary.archived_products,
            "total_stock_quantity": summary.total_stock_quantity,
            "low_stock_count": summary.low_stock_count,
            "out_of_stock_count": summary.out_of_stock_count,
        }
    )


def _get_low_stock_products(db: Session, ctx: BusinessContext, inp: EmptyFilterInput) -> dict[str, Any]:
    rows = list(
        db.scalars(
            select(Product)
            .where(
                Product.business_id == ctx.business.id,
                Product.is_archived.is_(False),
                Product.current_stock <= Product.min_stock_threshold,
            )
            .order_by(Product.current_stock.asc())
            .limit(inp.limit)
        ).all()
    )
    return _dump(
        {
            "items": [
                {
                    "id": str(p.id),
                    "name": p.name,
                    "sku": p.sku,
                    "unit": p.unit,
                    "current_stock": str(p.current_stock),
                    "minimum_stock": str(p.min_stock_threshold),
                }
                for p in rows
            ]
        }
    )


def _get_out_of_stock_products(
    db: Session, ctx: BusinessContext, inp: EmptyFilterInput
) -> dict[str, Any]:
    rows = list(
        db.scalars(
            select(Product)
            .where(
                Product.business_id == ctx.business.id,
                Product.is_archived.is_(False),
                Product.current_stock <= Decimal("0"),
            )
            .order_by(Product.name.asc())
            .limit(inp.limit)
        ).all()
    )
    return _dump(
        {
            "items": [
                {
                    "id": str(p.id),
                    "name": p.name,
                    "sku": p.sku,
                    "unit": p.unit,
                    "current_stock": str(p.current_stock),
                }
                for p in rows
            ]
        }
    )


def _get_product_stock_history(
    db: Session, ctx: BusinessContext, inp: ProductHistoryToolInput
) -> dict[str, Any]:
    product = db.scalar(
        select(Product).where(
            Product.id == inp.product_id, Product.business_id == ctx.business.id
        )
    )
    if product is None:
        raise NotFoundError("Product not found in active business")
    items, total = InventoryService.list_movements(
        db, ctx.business.id, product_id=product.id, limit=inp.limit, offset=0
    )
    return _dump(
        {
            "product_name": product.name,
            "current_stock": str(product.current_stock),
            "total_movements": total,
            "movements": [
                {
                    "movement_type": m.movement_type,
                    "quantity_delta": str(m.quantity_delta),
                    "quantity_after": str(m.quantity_after),
                    "reason": m.reason,
                    "created_at": m.created_at.isoformat(),
                }
                for m in items
            ],
        }
    )


def _get_inventory_valuation(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    data = AnalyticsService.get_inventory_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": data.currency,
            "total_valuation_wac": data.total_valuation_wac,
            "estimated_retail_value": data.estimated_retail_value,
            "inventory_turnover_ratio": data.inventory_turnover_ratio,
            "by_category": data.by_category[:10],
        }
    )


# ---------------------------------------------------------------------------
# Business Analysis Tools
# ---------------------------------------------------------------------------


def _compare_business_periods(
    db: Session, ctx: BusinessContext, inp: PeriodToolInput
) -> dict[str, Any]:
    dash = AnalyticsService.get_dashboard(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": dash.currency,
            "window": dash.window,
            "current_revenue_net": dash.total_revenue_net,
            "previous_revenue_net": dash.previous_revenue_net,
            "sales_growth_pct": dash.sales_growth_pct,
            "current_expenses": dash.total_expenses,
            "previous_expenses": dash.previous_expenses,
            "expense_growth_pct": dash.expense_growth_pct,
            "gross_profit": dash.gross_profit,
            "net_profit": dash.net_profit,
        }
    )


def _identify_sales_trends(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    sales = AnalyticsService.get_sales_analytics(db, ctx.business, **_window_kwargs(inp))
    dash = AnalyticsService.get_dashboard(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": sales.currency,
            "sales_growth_pct": dash.sales_growth_pct,
            "transaction_count": sales.transaction_count,
            "average_transaction_value": sales.average_transaction_value,
            "daily_trend": sales.daily_trend[-14:],
            "top_products": sales.top_products[:5],
        }
    )


def _analyze_expense_trends(db: Session, ctx: BusinessContext, inp: PeriodToolInput) -> dict[str, Any]:
    exp = AnalyticsService.get_expense_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(exp)


def _analyze_product_performance(
    db: Session, ctx: BusinessContext, inp: PeriodToolInput
) -> dict[str, Any]:
    inv = AnalyticsService.get_inventory_analytics(db, ctx.business, **_window_kwargs(inp))
    return _dump(
        {
            "currency": inv.currency,
            "fast_moving_products": inv.fast_moving_products[:10],
            "slow_moving_products": inv.slow_moving_products[:10],
            "low_stock_products": inv.low_stock_products[:10],
        }
    )


def _identify_business_anomalies(
    db: Session, ctx: BusinessContext, inp: PeriodToolInput
) -> dict[str, Any]:
    """Build deterministic, evidence-backed recommendations and anomaly checks."""
    dash = AnalyticsService.get_dashboard(db, ctx.business, **_window_kwargs(inp))
    inv = AnalyticsService.get_inventory_analytics(db, ctx.business, **_window_kwargs(inp))
    exp = AnalyticsService.get_expense_analytics(db, ctx.business, **_window_kwargs(inp))
    ar = FinanceService.get_receivables_aging(db, ctx.business)
    ap = FinanceService.get_payables_aging(db, ctx.business)

    findings: list[dict[str, str]] = []
    cur = dash.currency

    if not dash.has_complete_cost_data:
        findings.append(
            {
                "category": "data_quality",
                "severity": "warning",
                "title": "Incomplete Product Cost Data",
                "finding": "One or more sold items had zero recorded purchase cost.",
                "supporting_data": f"Gross profit ({cur} {dash.gross_profit}) may be overstated.",
                "why_it_matters": "Missing product costs inflate calculated margins.",
                "next_step": "Review zero-cost products and record opening or purchase costs.",
            }
        )

    if inv.out_of_stock_count > 0 or inv.low_stock_count > 0:
        findings.append(
            {
                "category": "inventory",
                "severity": "warning" if inv.out_of_stock_count > 0 else "info",
                "title": "Stock Replenishment Needed",
                "finding": f"{inv.out_of_stock_count} product(s) out of stock and {inv.low_stock_count} at or below minimum threshold.",
                "supporting_data": ", ".join(p.name for p in inv.low_stock_products[:5]) or "Check Inventory screen.",
                "why_it_matters": "Stockouts cause missed sales and customer churn.",
                "next_step": "Review low-stock items and create draft purchase orders.",
            }
        )

    if dash.expense_growth_pct is not None and dash.expense_growth_pct >= Decimal("20"):
        top_cat = exp.by_category[0].name if exp.by_category else "Operating Expenses"
        findings.append(
            {
                "category": "expenses",
                "severity": "warning",
                "title": "Operating Expense Spike",
                "finding": f"Expenses rose {dash.expense_growth_pct}% vs prior period ({cur} {exp.previous_period_total} -> {cur} {exp.total_expenses}).",
                "supporting_data": f"Largest category: {top_cat}.",
                "why_it_matters": "Rising overheads erode net profitability even when sales hold steady.",
                "next_step": f"Audit recent bills under {top_cat}.",
            }
        )

    if dash.sales_growth_pct is not None and dash.sales_growth_pct <= Decimal("-15"):
        findings.append(
            {
                "category": "sales",
                "severity": "warning",
                "title": "Declining Sales Momentum",
                "finding": f"Net revenue fell {abs(dash.sales_growth_pct)}% compared to the previous period.",
                "supporting_data": f"Current: {cur} {dash.total_revenue_net}, Previous: {cur} {dash.previous_revenue_net}.",
                "why_it_matters": "Sustained declines can tighten working capital.",
                "next_step": "Review top-selling products and customer repeat orders.",
            }
        )

    overdue_ar = (
        ar.totals.days_1_30
        + ar.totals.days_31_60
        + ar.totals.days_61_90
        + ar.totals.days_over_90
    )
    if overdue_ar > Decimal("0"):
        findings.append(
            {
                "category": "receivables",
                "severity": "warning",
                "title": "Overdue Customer Receivables",
                "finding": f"{cur} {overdue_ar} in customer invoices is overdue.",
                "supporting_data": f"Total receivables: {cur} {ar.totals.total}.",
                "why_it_matters": "Delayed collections reduce cash flow needed for restocking.",
                "next_step": "Follow up with overdue customers from Debt Aging & Statements.",
            }
        )

    overdue_ap = (
        ap.totals.days_1_30
        + ap.totals.days_31_60
        + ap.totals.days_61_90
        + ap.totals.days_over_90
    )
    if overdue_ap > Decimal("0"):
        findings.append(
            {
                "category": "payables",
                "severity": "warning",
                "title": "Overdue Supplier Payables",
                "finding": f"{cur} {overdue_ap} owed to suppliers is past due.",
                "supporting_data": f"Total payables: {cur} {ap.totals.total}; liquid cash/bank: {cur} {dash.total_liquid_balance}.",
                "why_it_matters": "Overdue supplier bills can disrupt inventory supply terms.",
                "next_step": "Schedule priority supplier payments based on available cash.",
            }
        )

    return _dump(
        {
            "currency": cur,
            "window": dash.window,
            "findings_count": len(findings),
            "findings": findings,
        }
    )


# ---------------------------------------------------------------------------
# Tool Registry
# ---------------------------------------------------------------------------

AI_TOOL_REGISTRY: tuple[RegisteredAITool, ...] = (
    # Sales
    RegisteredAITool("get_sales_summary", "Get completed sales revenue, discounts, tax, cash vs credit, and count for a period.", ("analytics:read",), PeriodToolInput, _get_sales_summary),
    RegisteredAITool("get_sales_by_period", "Get daily and monthly sales trends for a period.", ("analytics:read",), PeriodToolInput, _get_sales_by_period),
    RegisteredAITool("get_top_selling_products", "Rank best-selling products by revenue and quantity.", ("analytics:read",), RankedPeriodToolInput, _get_top_selling_products),
    RegisteredAITool("get_sales_by_category", "Break down sales revenue by product category.", ("analytics:read",), RankedPeriodToolInput, _get_sales_by_category),
    RegisteredAITool("get_sales_by_customer", "Rank top customers by sales value in a period.", ("analytics:read", "customer:read"), RankedPeriodToolInput, _get_sales_by_customer),
    RegisteredAITool("compare_sales_periods", "Compare current period net sales revenue against the previous period.", ("analytics:read",), PeriodToolInput, _compare_sales_periods),
    # Financial
    RegisteredAITool("get_revenue_summary", "Get net sales revenue, other income, and average transaction value.", ("analytics:read",), PeriodToolInput, _get_revenue_summary),
    RegisteredAITool("get_expense_summary", "Get operating expenses totals, paid/unpaid split, category breakdown, and trend.", ("analytics:read",), PeriodToolInput, _get_expense_summary),
    RegisteredAITool("get_profit_and_loss", "Get full Profit & Loss statement (net sales, WAC COGS, gross profit, opex, net profit, margins, cost completeness).", ("analytics:read",), PeriodToolInput, _get_profit_and_loss),
    RegisteredAITool("get_cash_flow", "Get cash flow inflows, outflows, opening and closing cash balances.", ("analytics:read",), PeriodToolInput, _get_cash_flow),
    RegisteredAITool("get_financial_account_balances", "Get current balances of Cash, Bank, and Mobile Money accounts.", ("finance:read",), EmptyFilterInput, _get_financial_account_balances),
    # Debt
    RegisteredAITool("get_customer_receivables", "Get total customer receivables and aging buckets.", ("finance:read", "customer:read"), CustomerDebtToolInput, _get_customer_receivables),
    RegisteredAITool("get_customer_debt_details", "List top owing customers or inspect a specific customer debt statement.", ("finance:read", "customer:read"), CustomerDebtToolInput, _get_customer_debt_details),
    RegisteredAITool("get_supplier_payables", "Get total supplier payables and aging buckets.", ("finance:read", "supplier:read"), SupplierDebtToolInput, _get_supplier_payables),
    RegisteredAITool("get_supplier_debt_details", "List top owed suppliers or inspect a specific supplier payable statement.", ("finance:read", "supplier:read"), SupplierDebtToolInput, _get_supplier_debt_details),
    RegisteredAITool("get_overdue_balances", "List overdue customer receivables and supplier payables.", ("finance:read",), EmptyFilterInput, _get_overdue_balances),
    # Inventory
    RegisteredAITool("get_inventory_summary", "Get active product counts, total units, low-stock and out-of-stock counts.", ("inventory:read",), EmptyFilterInput, _get_inventory_summary),
    RegisteredAITool("get_low_stock_products", "List active products currently at or below minimum stock level.", ("inventory:read",), EmptyFilterInput, _get_low_stock_products),
    RegisteredAITool("get_out_of_stock_products", "List active products with zero or negative stock.", ("inventory:read",), EmptyFilterInput, _get_out_of_stock_products),
    RegisteredAITool("get_product_stock_history", "Get recent inventory movements for a specific product_id.", ("inventory:read",), ProductHistoryToolInput, _get_product_stock_history),
    RegisteredAITool("get_inventory_valuation", "Get inventory WAC valuation, retail value, and turnover ratio.", ("analytics:read",), PeriodToolInput, _get_inventory_valuation),
    # Business Analysis
    RegisteredAITool("compare_business_periods", "Compare revenue, expenses, gross profit, and net profit against previous period.", ("analytics:read",), PeriodToolInput, _compare_business_periods),
    RegisteredAITool("identify_sales_trends", "Analyze daily sales trends, transaction averages, and top products.", ("analytics:read",), PeriodToolInput, _identify_sales_trends),
    RegisteredAITool("analyze_expense_trends", "Analyze expense growth and category concentration.", ("analytics:read",), PeriodToolInput, _analyze_expense_trends),
    RegisteredAITool("analyze_product_performance", "Inspect fast-moving, slow-moving, and low-stock products.", ("analytics:read",), PeriodToolInput, _analyze_product_performance),
    RegisteredAITool("identify_business_anomalies", "Detect inventory risks, expense spikes, revenue drops, overdue debts, and incomplete cost data.", ("analytics:read",), PeriodToolInput, _identify_business_anomalies),
    # Phase 6 Proposal Tool (stages pending human-confirmed proposal only; never executes immediately)
    RegisteredAITool("propose_business_action", "Propose a controlled business action (stock_adjustment, expense_draft, or purchase_draft) awaiting human approval.", ("ai:propose",), ProposeBusinessActionToolInput, lambda *_a: {}),
)

_TOOL_BY_NAME: dict[str, RegisteredAITool] = {t.name: t for t in AI_TOOL_REGISTRY}


def get_authorized_tool_specs(context: BusinessContext) -> list[AIToolSpec]:
    """Return tool schemas visible to the actor based on server-side RBAC permissions."""
    return [
        tool.to_spec()
        for tool in AI_TOOL_REGISTRY
        if all(p in context.permissions for p in tool.required_permissions)
    ]


def execute_ai_tool(
    db: Session,
    context: BusinessContext,
    tool_name: str,
    raw_arguments: dict[str, Any] | None,
    *,
    actor: User | None = None,
    conversation_id: uuid.UUID | None = None,
) -> dict[str, Any]:
    """Validate permissions, inputs, and tenant scope before running a business tool."""
    tool = _TOOL_BY_NAME.get(tool_name)
    if tool is None:
        raise ValidationDomainError(f"Unknown AI tool: {tool_name}")

    for perm in tool.required_permissions:
        if perm not in context.permissions:
            raise AuthorizationError(
                f"Insufficient permissions for AI tool {tool_name} ({perm})"
            )

    # Never trust business_id supplied inside AI model tool arguments
    safe_args = dict(raw_arguments or {})
    safe_args.pop("business_id", None)

    try:
        parsed_input = tool.input_model.model_validate(safe_args)
    except ValidationError as exc:
        raise ValidationDomainError(
            f"Invalid arguments for tool {tool_name}", details=json.loads(exc.json())
        ) from exc

    if tool_name == "propose_business_action":
        if actor is None:
            raise ValidationDomainError("Authenticated actor required to create AI proposals")
        from app.ai.proposal_service import AIProposalService

        assert isinstance(parsed_input, ProposeBusinessActionToolInput)
        created = AIProposalService.create_proposal(
            db,
            context=context,
            actor=actor,
            payload=AIActionProposalCreateRequest(
                action_type=parsed_input.action_type,
                title=parsed_input.title,
                rationale=parsed_input.rationale,
                risk_level=parsed_input.risk_level,
                conversation_id=conversation_id,
                idempotency_key=parsed_input.idempotency_key,
                payload=parsed_input.payload,
            ),
        )
        return _dump(created)

    return tool.handler(db, context, parsed_input)
