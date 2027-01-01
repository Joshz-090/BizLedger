"""Phase 4 Analytics & Financial Reporting Engine (backend-authoritative)."""

from collections import defaultdict
from datetime import date, datetime, time, timedelta, timezone
from decimal import Decimal, ROUND_HALF_UP
import uuid
from zoneinfo import ZoneInfo

from sqlalchemy import case, func, select
from sqlalchemy.orm import Session, joinedload

from app.core.exceptions import ValidationDomainError
from app.database.base import utc_now
from app.models.business import Business
from app.models.catalog import Product, ProductCategory
from app.models.finance import (
    AccountTransfer,
    ExpenseCategory,
    ExpensePayment,
    ExpenseRecord,
    FinancialAccount,
    FinancialAdjustment,
    IncomeRecord,
)
from app.models.inventory import InventoryMovement
from app.models.partners import Customer, Supplier
from app.models.purchases import Purchase, PurchaseItem, PurchasePayment
from app.models.sales import Sale, SaleItem, SalePayment
from app.schemas.analytics import (
    BreakdownRow,
    CashFlowResponse,
    CustomerAnalyticsResponse,
    DashboardAnalyticsResponse,
    DateWindowInfo,
    ExpenseAnalyticsResponse,
    InventoryAnalyticsResponse,
    InventoryProductValuationRow,
    ProfitAndLossResponse,
    PurchaseAnalyticsResponse,
    SalesAnalyticsResponse,
    SupplierAnalyticsResponse,
    TrendPoint,
)
from app.services.accounting_service import AccountingService
from app.services.finance_service import FinanceService

MONEY_Q = Decimal("0.01")
QTY_Q = Decimal("0.001")


def _money(val: Decimal) -> Decimal:
    return val.quantize(MONEY_Q, rounding=ROUND_HALF_UP)


def _qty(val: Decimal) -> Decimal:
    return val.quantize(QTY_Q, rounding=ROUND_HALF_UP)


def _pct(num: Decimal, den: Decimal) -> Decimal | None:
    if den == Decimal("0.00"):
        return None
    return ((num / den) * Decimal("100")).quantize(MONEY_Q, rounding=ROUND_HALF_UP)


def _growth_pct(current: Decimal, previous: Decimal) -> Decimal | None:
    if previous <= Decimal("0.00"):
        return None
    return (((current - previous) / previous) * Decimal("100")).quantize(
        MONEY_Q, rounding=ROUND_HALF_UP
    )


def _ensure_utc(dt: datetime) -> datetime:
    return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)


class AnalyticsService:
    """Authoritative SQL & Decimal aggregation service for BizLedger reports & future AI tools."""

    @staticmethod
    def resolve_window(
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
    ) -> tuple[DateWindowInfo, datetime, datetime, datetime]:
        """Resolve date range preset in business timezone; return (info, start_utc, end_exclusive_utc, prev_start_utc)."""
        try:
            tz = ZoneInfo(business.timezone or "Africa/Addis_Ababa")
        except Exception:
            tz = ZoneInfo("UTC")

        local_today = utc_now().astimezone(tz).date()
        if preset == "today":
            s_date = local_today
            e_date = local_today
        elif preset == "yesterday":
            s_date = local_today - timedelta(days=1)
            e_date = s_date
        elif preset == "this_week":
            s_date = local_today - timedelta(days=local_today.weekday())
            e_date = local_today
        elif preset == "last_week":
            this_mon = local_today - timedelta(days=local_today.weekday())
            s_date = this_mon - timedelta(days=7)
            e_date = this_mon - timedelta(days=1)
        elif preset == "this_month":
            s_date = local_today.replace(day=1)
            e_date = local_today
        elif preset == "last_month":
            first_this = local_today.replace(day=1)
            e_date = first_this - timedelta(days=1)
            s_date = e_date.replace(day=1)
        elif preset == "this_year":
            s_date = local_today.replace(month=1, day=1)
            e_date = local_today
        elif preset == "custom":
            if start_date is None or end_date is None:
                raise ValidationDomainError(
                    "start_date and end_date are required for custom range"
                )
            if end_date < start_date:
                raise ValidationDomainError("end_date cannot precede start_date")
            s_date = start_date
            e_date = end_date
        else:
            raise ValidationDomainError(f"Unsupported date preset '{preset}'")

        start_local = datetime.combine(s_date, time.min, tzinfo=tz)
        end_excl_local = datetime.combine(e_date + timedelta(days=1), time.min, tzinfo=tz)
        start_utc = start_local.astimezone(timezone.utc)
        end_excl_utc = end_excl_local.astimezone(timezone.utc)

        span_days = (e_date - s_date).days + 1
        prev_start_utc = (
            datetime.combine(s_date - timedelta(days=span_days), time.min, tzinfo=tz)
            .astimezone(timezone.utc)
        )

        info = DateWindowInfo(
            preset=preset,
            timezone=business.timezone or "Africa/Addis_Ababa",
            start_date=s_date,
            end_date=e_date,
            start_utc=start_utc,
            end_utc=end_excl_utc,
        )
        return info, start_utc, end_excl_utc, prev_start_utc

    @staticmethod
    def _local_date(dt: datetime, tz_name: str) -> date:
        try:
            tz = ZoneInfo(tz_name or "Africa/Addis_Ababa")
        except Exception:
            tz = ZoneInfo("UTC")
        return _ensure_utc(dt).astimezone(tz).date()

    @staticmethod
    def get_dashboard(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
        precomputed_finance=None,
        precomputed_inventory_value: Decimal | None = None,
    ) -> DashboardAnalyticsResponse:
        window, start_utc, end_utc, prev_start_utc = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        # Single SQL aggregation for current + previous window sales
        sale_agg = db.execute(
            select(
                func.coalesce(
                    func.sum(case((Sale.sale_date >= start_utc, 1), else_=0)), 0
                ),
                func.coalesce(
                    func.sum(case((Sale.sale_date >= start_utc, Sale.grand_total), else_=0)),
                    0,
                ),
                func.coalesce(
                    func.sum(
                        case(
                            (Sale.sale_date >= start_utc, Sale.grand_total - Sale.tax_amount),
                            else_=0,
                        )
                    ),
                    0,
                ),
                func.coalesce(
                    func.sum(
                        case(
                            (Sale.sale_date < start_utc, Sale.grand_total - Sale.tax_amount),
                            else_=0,
                        )
                    ),
                    0,
                ),
            ).where(
                Sale.business_id == business.id,
                Sale.status == "completed",
                Sale.sale_date >= prev_start_utc,
                Sale.sale_date < end_utc,
            )
        ).one()

        sales_cnt = int(sale_agg[0] or 0)
        gross_sales = _money(Decimal(sale_agg[1] or 0))
        net_rev = _money(Decimal(sale_agg[2] or 0))
        prev_net_rev = _money(Decimal(sale_agg[3] or 0))

        # Single SQL aggregation for COGS & missing-cost check
        item_agg = db.execute(
            select(
                func.coalesce(func.sum(SaleItem.cogs_amount), 0),
                func.coalesce(
                    func.max(
                        case(
                            (
                                (SaleItem.cogs_amount == 0) & (SaleItem.line_total > 0),
                                1,
                            ),
                            else_=0,
                        )
                    ),
                    0,
                ),
            )
            .join(Sale, Sale.id == SaleItem.sale_id)
            .where(
                Sale.business_id == business.id,
                Sale.status == "completed",
                Sale.sale_date >= start_utc,
                Sale.sale_date < end_utc,
            )
        ).one()

        total_cogs = _money(Decimal(item_agg[0] or 0))
        has_complete_cost = int(item_agg[1] or 0) == 0

        other_income = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(IncomeRecord.amount), 0)).where(
                    IncomeRecord.business_id == business.id,
                    IncomeRecord.status == "posted",
                    IncomeRecord.income_date >= start_utc,
                    IncomeRecord.income_date < end_utc,
                )
            )
            or 0
        )
        exp_agg = db.execute(
            select(
                func.coalesce(
                    func.sum(
                        case((ExpenseRecord.expense_date >= start_utc, ExpenseRecord.amount), else_=0)
                    ),
                    0,
                ),
                func.coalesce(
                    func.sum(
                        case((ExpenseRecord.expense_date < start_utc, ExpenseRecord.amount), else_=0)
                    ),
                    0,
                ),
            ).where(
                ExpenseRecord.business_id == business.id,
                ExpenseRecord.status == "posted",
                ExpenseRecord.expense_date >= prev_start_utc,
                ExpenseRecord.expense_date < end_utc,
            )
        ).one()
        total_expenses = _money(Decimal(exp_agg[0] or 0))
        prev_expenses = _money(Decimal(exp_agg[1] or 0))

        gross_profit = _money(net_rev - total_cogs)
        other_income = _money(other_income)
        net_profit = _money(gross_profit + other_income - total_expenses)

        fin_summary = precomputed_finance or FinanceService.get_summary(db, business)

        if precomputed_inventory_value is not None:
            inv_val = _money(precomputed_inventory_value)
        else:
            inv_val = _money(
                Decimal(
                    db.scalar(
                        select(
                            func.coalesce(
                                func.sum(
                                    case(
                                        (
                                            Product.current_stock > 0,
                                            Product.current_stock
                                            * case(
                                                (Product.weighted_avg_cost > 0, Product.weighted_avg_cost),
                                                else_=Product.purchase_cost,
                                            ),
                                        ),
                                        else_=0,
                                    )
                                ),
                                0,
                            )
                        ).where(
                            Product.business_id == business.id,
                            Product.is_archived.is_(False),
                        )
                    )
                    or 0
                )
            )

        avg_tx = (
            _money(gross_sales / Decimal(sales_cnt)) if sales_cnt > 0 else Decimal("0.00")
        )

        return DashboardAnalyticsResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            total_sales_gross=gross_sales,
            total_revenue_net=net_rev,
            total_cogs=total_cogs,
            gross_profit=gross_profit,
            other_income=other_income,
            total_expenses=total_expenses,
            net_profit=net_profit,
            cash_balance=fin_summary.cash_balance,
            bank_balance=fin_summary.bank_balance,
            mobile_money_balance=fin_summary.mobile_money_balance,
            total_liquid_balance=fin_summary.total_cash_and_bank,
            customer_receivables=fin_summary.total_receivables,
            supplier_payables=fin_summary.total_payables,
            unpaid_expenses=fin_summary.unpaid_expenses_total,
            inventory_value_wac=inv_val,
            sales_count=sales_cnt,
            average_transaction_value=avg_tx,
            gross_profit_margin_pct=_pct(gross_profit, net_rev),
            net_profit_margin_pct=_pct(net_profit, net_rev + other_income),
            sales_growth_pct=_growth_pct(net_rev, _money(prev_net_rev)),
            expense_growth_pct=_growth_pct(total_expenses, _money(prev_expenses)),
            has_complete_cost_data=has_complete_cost,
            previous_revenue_net=_money(prev_net_rev),
            previous_expenses=_money(prev_expenses),
        )

    @staticmethod
    def get_sales_analytics(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
        product_id: uuid.UUID | None = None,
        category_id: uuid.UUID | None = None,
        customer_id: uuid.UUID | None = None,
    ) -> SalesAnalyticsResponse:
        window, start_utc, end_utc, _ = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        sale_filters = [
            Sale.business_id == business.id,
            Sale.sale_date >= start_utc,
            Sale.sale_date < end_utc,
        ]
        if customer_id is not None:
            sale_filters.append(Sale.customer_id == customer_id)

        all_sales = list(
            db.scalars(
                select(Sale)
                .options(
                    joinedload(Sale.customer),
                    joinedload(Sale.created_by),
                    joinedload(Sale.items).joinedload(SaleItem.product).joinedload(Product.category),
                    joinedload(Sale.payments),
                )
                .where(*sale_filters)
            )
            .unique()
            .all()
        )

        completed_sales: list[Sale] = []
        cancelled_total = Decimal("0.00")
        for s in all_sales:
            if s.status == "cancelled":
                cancelled_total += Decimal(s.grand_total)
                continue
            if s.status != "completed":
                continue
            if product_id is not None and not any(it.product_id == product_id for it in s.items):
                continue
            if category_id is not None and not any(
                it.product and it.product.category_id == category_id for it in s.items
            ):
                continue
            completed_sales.append(s)

        gross_total = Decimal("0.00")
        net_rev = Decimal("0.00")
        discounts = Decimal("0.00")
        tax_total = Decimal("0.00")
        paid_total = Decimal("0.00")
        credit_out = Decimal("0.00")

        method_totals: dict[str, tuple[Decimal, int]] = defaultdict(
            lambda: (Decimal("0.00"), 0)
        )
        daily_map: dict[date, tuple[Decimal, int]] = defaultdict(
            lambda: (Decimal("0.00"), 0)
        )
        monthly_map: dict[date, tuple[Decimal, int]] = defaultdict(
            lambda: (Decimal("0.00"), 0)
        )
        prod_map: dict[str, dict] = {}
        cat_map: dict[str, dict] = {}
        cust_map: dict[str, dict] = {}
        emp_map: dict[str, dict] = {}

        for s in completed_sales:
            gt = Decimal(s.grand_total)
            net = gt - Decimal(s.tax_amount)
            gross_total += gt
            net_rev += net
            discounts += Decimal(s.discount_amount)
            tax_total += Decimal(s.tax_amount)
            paid_total += Decimal(s.amount_paid)
            credit_out += Decimal(s.outstanding_amount)

            l_date = AnalyticsService._local_date(s.sale_date, window.timezone)
            d_amt, d_cnt = daily_map[l_date]
            daily_map[l_date] = (d_amt + gt, d_cnt + 1)

            m_date = l_date.replace(day=1)
            m_amt, m_cnt = monthly_map[m_date]
            monthly_map[m_date] = (m_amt + gt, m_cnt + 1)

            c_key = str(s.customer_id) if s.customer_id else "walk-in"
            c_name = s.customer.name if s.customer else "Walk-in Customer"
            c_entry = cust_map.setdefault(
                c_key, {"id": str(s.customer_id) if s.customer_id else None, "name": c_name, "amt": Decimal("0.00"), "cnt": 0}
            )
            c_entry["amt"] += gt
            c_entry["cnt"] += 1

            e_key = str(s.created_by_user_id)
            e_name = (
                (s.created_by.full_name or s.created_by.email)
                if s.created_by
                else "Staff"
            )
            e_entry = emp_map.setdefault(
                e_key, {"id": e_key, "name": e_name, "amt": Decimal("0.00"), "cnt": 0}
            )
            e_entry["amt"] += gt
            e_entry["cnt"] += 1

            for p in s.payments:
                if p.status == "posted":
                    pm_amt, pm_cnt = method_totals[p.payment_method]
                    method_totals[p.payment_method] = (pm_amt + Decimal(p.amount), pm_cnt + 1)

            for it in s.items:
                if product_id is not None and it.product_id != product_id:
                    continue
                if category_id is not None and (not it.product or it.product.category_id != category_id):
                    continue
                p_entry = prod_map.setdefault(
                    str(it.product_id),
                    {
                        "id": str(it.product_id),
                        "name": it.product_name_snapshot,
                        "amt": Decimal("0.00"),
                        "qty": Decimal("0.000"),
                        "cnt": 0,
                        "cogs": Decimal("0.00"),
                    },
                )
                p_entry["amt"] += Decimal(it.line_total)
                p_entry["qty"] += Decimal(it.quantity)
                p_entry["cnt"] += 1
                p_entry["cogs"] += Decimal(it.cogs_amount)

                cat_id = (
                    str(it.product.category_id)
                    if it.product and it.product.category_id
                    else "uncategorized"
                )
                cat_name = (
                    it.product.category.name
                    if it.product and it.product.category
                    else "Uncategorized"
                )
                cat_entry = cat_map.setdefault(
                    cat_id,
                    {"id": None if cat_id == "uncategorized" else cat_id, "name": cat_name, "amt": Decimal("0.00"), "qty": Decimal("0.000"), "cnt": 0},
                )
                cat_entry["amt"] += Decimal(it.line_total)
                cat_entry["qty"] += Decimal(it.quantity)
                cat_entry["cnt"] += 1

        gross_total = _money(gross_total)
        tx_count = len(completed_sales)
        avg_tx = _money(gross_total / Decimal(tx_count)) if tx_count > 0 else Decimal("0.00")

        def _to_breakdown(src: dict[str, dict], use_cogs_sec: bool = False) -> list[BreakdownRow]:
            rows = []
            for v in sorted(src.values(), key=lambda x: x["amt"], reverse=True):
                amt = _money(v["amt"])
                rows.append(
                    BreakdownRow(
                        id=v["id"],
                        name=v["name"],
                        amount=amt,
                        quantity=_qty(v.get("qty", Decimal("0.000"))),
                        count=v["cnt"],
                        secondary_amount=_money(v.get("cogs", Decimal("0.00")))
                        if use_cogs_sec
                        else Decimal("0.00"),
                        percentage=_pct(amt, gross_total) or Decimal("0.00"),
                    )
                )
            return rows

        pm_rows = [
            BreakdownRow(
                name=k,
                amount=_money(amt),
                count=cnt,
                percentage=_pct(_money(amt), _money(paid_total)) or Decimal("0.00"),
            )
            for k, (amt, cnt) in sorted(method_totals.items(), key=lambda kv: kv[1][0], reverse=True)
        ]

        return SalesAnalyticsResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            total_sales_gross=gross_total,
            total_revenue_net=_money(net_rev),
            total_discounts=_money(discounts),
            total_tax=_money(tax_total),
            refunds_cancelled_amount=_money(cancelled_total),
            transaction_count=tx_count,
            average_transaction_value=avg_tx,
            cash_sales_amount=_money(paid_total),
            credit_outstanding_amount=_money(credit_out),
            payment_methods=pm_rows,
            daily_trend=[
                TrendPoint(label=d.isoformat(), period_start=d, amount=_money(a), count=c)
                for d, (a, c) in sorted(daily_map.items())
            ],
            monthly_trend=[
                TrendPoint(label=d.strftime("%Y-%m"), period_start=d, amount=_money(a), count=c)
                for d, (a, c) in sorted(monthly_map.items())
            ],
            top_products=_to_breakdown(prod_map, use_cogs_sec=True)[:20],
            by_category=_to_breakdown(cat_map),
            by_customer=_to_breakdown(cust_map)[:20],
            by_employee=_to_breakdown(emp_map),
        )

    @staticmethod
    def get_purchase_analytics(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
        supplier_id: uuid.UUID | None = None,
    ) -> PurchaseAnalyticsResponse:
        window, start_utc, end_utc, _ = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        filters = [
            Purchase.business_id == business.id,
            Purchase.status == "received",
            Purchase.purchase_date >= start_utc,
            Purchase.purchase_date < end_utc,
        ]
        if supplier_id is not None:
            filters.append(Purchase.supplier_id == supplier_id)

        purchases = list(
            db.scalars(
                select(Purchase)
                .options(
                    joinedload(Purchase.supplier),
                    joinedload(Purchase.items).joinedload(PurchaseItem.product).joinedload(Product.category),
                    joinedload(Purchase.payments),
                )
                .where(*filters)
            )
            .unique()
            .all()
        )

        total_val = Decimal("0.00")
        paid_val = Decimal("0.00")
        out_val = Decimal("0.00")
        total_qty = Decimal("0.000")

        method_map: dict[str, tuple[Decimal, int]] = defaultdict(lambda: (Decimal("0.00"), 0))
        daily_map: dict[date, tuple[Decimal, int]] = defaultdict(lambda: (Decimal("0.00"), 0))
        sup_map: dict[str, dict] = {}
        prod_map: dict[str, dict] = {}
        cat_map: dict[str, dict] = {}

        for pur in purchases:
            gt = Decimal(pur.grand_total)
            total_val += gt
            paid_val += Decimal(pur.amount_paid)
            out_val += Decimal(pur.outstanding_amount)

            l_date = AnalyticsService._local_date(pur.purchase_date, window.timezone)
            d_amt, d_cnt = daily_map[l_date]
            daily_map[l_date] = (d_amt + gt, d_cnt + 1)

            s_key = str(pur.supplier_id) if pur.supplier_id else "guest"
            s_name = pur.supplier.name if pur.supplier else "Guest Supplier"
            s_entry = sup_map.setdefault(
                s_key,
                {"id": str(pur.supplier_id) if pur.supplier_id else None, "name": s_name, "amt": Decimal("0.00"), "cnt": 0, "sec": Decimal("0.00")},
            )
            s_entry["amt"] += gt
            s_entry["cnt"] += 1
            s_entry["sec"] += Decimal(pur.outstanding_amount)

            for p in pur.payments:
                if p.status == "posted":
                    pm_amt, pm_cnt = method_map[p.payment_method]
                    method_map[p.payment_method] = (pm_amt + Decimal(p.amount), pm_cnt + 1)

            for it in pur.items:
                total_qty += Decimal(it.quantity)
                p_entry = prod_map.setdefault(
                    str(it.product_id),
                    {"id": str(it.product_id), "name": it.product_name_snapshot, "amt": Decimal("0.00"), "qty": Decimal("0.000"), "cnt": 0},
                )
                p_entry["amt"] += Decimal(it.line_total)
                p_entry["qty"] += Decimal(it.quantity)
                p_entry["cnt"] += 1

                c_id = str(it.product.category_id) if it.product and it.product.category_id else "uncategorized"
                c_name = it.product.category.name if it.product and it.product.category else "Uncategorized"
                c_entry = cat_map.setdefault(
                    c_id,
                    {"id": None if c_id == "uncategorized" else c_id, "name": c_name, "amt": Decimal("0.00"), "qty": Decimal("0.000"), "cnt": 0},
                )
                c_entry["amt"] += Decimal(it.line_total)
                c_entry["qty"] += Decimal(it.quantity)
                c_entry["cnt"] += 1

        total_val = _money(total_val)
        paid_val = _money(paid_val)

        return PurchaseAnalyticsResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            total_purchases=total_val,
            amount_paid=paid_val,
            outstanding_payables=_money(out_val),
            purchase_count=len(purchases),
            total_quantity_received=_qty(total_qty),
            payment_methods=[
                BreakdownRow(
                    name=k,
                    amount=_money(a),
                    count=c,
                    percentage=_pct(_money(a), paid_val) or Decimal("0.00"),
                )
                for k, (a, c) in sorted(method_map.items(), key=lambda kv: kv[1][0], reverse=True)
            ],
            daily_trend=[
                TrendPoint(label=d.isoformat(), period_start=d, amount=_money(a), count=c)
                for d, (a, c) in sorted(daily_map.items())
            ],
            by_supplier=[
                BreakdownRow(
                    id=v["id"],
                    name=v["name"],
                    amount=_money(v["amt"]),
                    count=v["cnt"],
                    secondary_amount=_money(v["sec"]),
                    percentage=_pct(_money(v["amt"]), total_val) or Decimal("0.00"),
                )
                for v in sorted(sup_map.values(), key=lambda x: x["amt"], reverse=True)
            ],
            by_product=[
                BreakdownRow(
                    id=v["id"],
                    name=v["name"],
                    amount=_money(v["amt"]),
                    quantity=_qty(v["qty"]),
                    count=v["cnt"],
                    percentage=_pct(_money(v["amt"]), total_val) or Decimal("0.00"),
                )
                for v in sorted(prod_map.values(), key=lambda x: x["amt"], reverse=True)
            ],
            by_category=[
                BreakdownRow(
                    id=v["id"],
                    name=v["name"],
                    amount=_money(v["amt"]),
                    quantity=_qty(v["qty"]),
                    count=v["cnt"],
                    percentage=_pct(_money(v["amt"]), total_val) or Decimal("0.00"),
                )
                for v in sorted(cat_map.values(), key=lambda x: x["amt"], reverse=True)
            ],
        )

    @staticmethod
    def get_profit_and_loss(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
    ) -> ProfitAndLossResponse:
        window, start_utc, end_utc, _ = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        sales = list(
            db.scalars(
                select(Sale)
                .options(joinedload(Sale.items))
                .where(
                    Sale.business_id == business.id,
                    Sale.status == "completed",
                    Sale.sale_date >= start_utc,
                    Sale.sale_date < end_utc,
                )
            )
            .unique()
            .all()
        )
        expenses = list(
            db.scalars(
                select(ExpenseRecord)
                .options(joinedload(ExpenseRecord.category))
                .where(
                    ExpenseRecord.business_id == business.id,
                    ExpenseRecord.status == "posted",
                    ExpenseRecord.expense_date >= start_utc,
                    ExpenseRecord.expense_date < end_utc,
                )
            ).all()
        )
        incomes = list(
            db.scalars(
                select(IncomeRecord).where(
                    IncomeRecord.business_id == business.id,
                    IncomeRecord.status == "posted",
                    IncomeRecord.income_date >= start_utc,
                    IncomeRecord.income_date < end_utc,
                )
            ).all()
        )

        gross_sales = Decimal("0.00")
        discounts = Decimal("0.00")
        tax_excluded = Decimal("0.00")
        net_revenue = Decimal("0.00")
        cogs = Decimal("0.00")
        has_complete_cost = True
        periodic_rev: dict[date, Decimal] = defaultdict(lambda: Decimal("0.00"))
        periodic_exp: dict[date, Decimal] = defaultdict(lambda: Decimal("0.00"))

        use_monthly = (window.end_date - window.start_date).days > 45

        for s in sales:
            gt = Decimal(s.grand_total)
            tx = Decimal(s.tax_amount)
            net = gt - tx
            gross_sales += Decimal(s.subtotal)
            discounts += Decimal(s.discount_amount)
            tax_excluded += tx
            net_revenue += net

            l_date = AnalyticsService._local_date(s.sale_date, window.timezone)
            bucket_d = l_date.replace(day=1) if use_monthly else l_date
            periodic_rev[bucket_d] += net

            sale_cogs = Decimal("0.00")
            for it in s.items:
                sale_cogs += Decimal(it.cogs_amount)
                if Decimal(it.cogs_amount) == Decimal("0.00") and Decimal(it.line_total) > Decimal("0.00"):
                    has_complete_cost = False
            cogs += sale_cogs
            periodic_exp[bucket_d] += sale_cogs

        exp_by_cat: dict[str, dict] = {}
        opex_total = Decimal("0.00")
        for exp in expenses:
            amt = Decimal(exp.amount)
            opex_total += amt
            l_date = AnalyticsService._local_date(exp.expense_date, window.timezone)
            bucket_d = l_date.replace(day=1) if use_monthly else l_date
            periodic_exp[bucket_d] += amt

            c_name = exp.category.name if exp.category else "Other"
            c_id = str(exp.category_id)
            entry = exp_by_cat.setdefault(
                c_id, {"id": c_id, "name": c_name, "amt": Decimal("0.00"), "cnt": 0}
            )
            entry["amt"] += amt
            entry["cnt"] += 1

        other_income = sum((Decimal(i.amount) for i in incomes), Decimal("0.00"))

        gross_sales = _money(gross_sales)
        discounts = _money(discounts)
        tax_excluded = _money(tax_excluded)
        net_revenue = _money(net_revenue)
        cogs = _money(cogs)
        gross_profit = _money(net_revenue - cogs)
        opex_total = _money(opex_total)
        operating_profit = _money(gross_profit - opex_total)
        other_income = _money(other_income)
        net_profit = _money(operating_profit + other_income)

        all_dates = sorted(set(periodic_rev.keys()) | set(periodic_exp.keys()))
        breakdown_pts = [
            TrendPoint(
                label=d.strftime("%Y-%m") if use_monthly else d.isoformat(),
                period_start=d,
                amount=_money(periodic_rev[d]),
                secondary_amount=_money(periodic_exp[d]),
            )
            for d in all_dates
        ]

        return ProfitAndLossResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            accounting_policy=(
                "Tax-exclusive accrual Net Revenue minus Weighted Average Cost (WAC) COGS "
                "equals Gross Profit; minus posted Operating Expenses plus Other Income equals Net Profit. "
                "Customer/supplier debt repayments and inventory purchases are excluded from P&L."
            ),
            gross_sales=gross_sales,
            discounts=discounts,
            sales_tax_excluded=tax_excluded,
            net_sales_revenue=net_revenue,
            cost_of_goods_sold=cogs,
            gross_profit=gross_profit,
            gross_profit_margin_pct=_pct(gross_profit, net_revenue),
            operating_expenses_total=opex_total,
            operating_expenses_by_category=[
                BreakdownRow(
                    id=v["id"],
                    name=v["name"],
                    amount=_money(v["amt"]),
                    count=v["cnt"],
                    percentage=_pct(_money(v["amt"]), opex_total) or Decimal("0.00"),
                )
                for v in sorted(exp_by_cat.values(), key=lambda x: x["amt"], reverse=True)
            ],
            operating_profit=operating_profit,
            other_income=other_income,
            net_profit=net_profit,
            net_profit_margin_pct=_pct(net_profit, net_revenue + other_income),
            has_complete_cost_data=has_complete_cost,
            periodic_breakdown=breakdown_pts,
        )

    @staticmethod
    def get_cash_flow(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
    ) -> CashFlowResponse:
        AccountingService.ensure_business_defaults(db, business)
        window, start_utc, end_utc, _ = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        # Compute inflows & outflows inside [start_utc, end_utc) and reconcile against live account balances
        def _net_flow_between(s_dt: datetime, e_dt: datetime | None) -> tuple[Decimal, Decimal, Decimal, Decimal, Decimal, Decimal]:
            sp_filters = [
                SalePayment.business_id == business.id,
                SalePayment.status == "posted",
                SalePayment.payment_date >= s_dt,
            ]
            inc_filters = [
                IncomeRecord.business_id == business.id,
                IncomeRecord.status == "posted",
                IncomeRecord.income_date >= s_dt,
            ]
            pp_filters = [
                PurchasePayment.business_id == business.id,
                PurchasePayment.status == "posted",
                PurchasePayment.payment_date >= s_dt,
            ]
            ep_filters = [
                ExpensePayment.business_id == business.id,
                ExpensePayment.status == "posted",
                ExpensePayment.payment_date >= s_dt,
            ]
            adj_filters = [
                FinancialAdjustment.business_id == business.id,
                FinancialAdjustment.financial_account_id.is_not(None),
                FinancialAdjustment.adjustment_date >= s_dt,
            ]
            if e_dt is not None:
                sp_filters.append(SalePayment.payment_date < e_dt)
                inc_filters.append(IncomeRecord.income_date < e_dt)
                pp_filters.append(PurchasePayment.payment_date < e_dt)
                ep_filters.append(ExpensePayment.payment_date < e_dt)
                adj_filters.append(FinancialAdjustment.adjustment_date < e_dt)

            sales_in = Decimal(
                db.scalar(select(func.coalesce(func.sum(SalePayment.amount), 0)).where(*sp_filters)) or 0
            )
            other_in = Decimal(
                db.scalar(select(func.coalesce(func.sum(IncomeRecord.amount), 0)).where(*inc_filters)) or 0
            )
            sup_out = Decimal(
                db.scalar(select(func.coalesce(func.sum(PurchasePayment.amount), 0)).where(*pp_filters)) or 0
            )
            exp_out = Decimal(
                db.scalar(select(func.coalesce(func.sum(ExpensePayment.amount), 0)).where(*ep_filters)) or 0
            )
            adj_rows = db.execute(
                select(FinancialAdjustment.adjustment_type, FinancialAdjustment.amount).where(*adj_filters)
            ).all()
            adj_in = Decimal("0.00")
            adj_out = Decimal("0.00")
            for t, amt in adj_rows:
                if t == "account_reconciliation_in":
                    adj_in += Decimal(amt)
                elif t == "account_reconciliation_out":
                    adj_out += Decimal(amt)
            return sales_in + adj_in, other_in, sup_out, exp_out, adj_out, (sales_in + other_in + adj_in) - (sup_out + exp_out + adj_out)

        sales_in, other_in, sup_out, exp_out, other_out, net_flow = _net_flow_between(
            start_utc, end_utc
        )
        _, _, _, _, _, post_end_net = _net_flow_between(end_utc, None)

        current_liquid = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(FinancialAccount.current_balance), 0)).where(
                    FinancialAccount.business_id == business.id,
                    FinancialAccount.is_active.is_(True),
                )
            )
            or 0
        )
        closing_balance = _money(current_liquid - post_end_net)
        opening_balance = _money(closing_balance - net_flow)

        transfers_vol = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(AccountTransfer.amount), 0)).where(
                    AccountTransfer.business_id == business.id,
                    AccountTransfer.status == "posted",
                    AccountTransfer.transfer_date >= start_utc,
                    AccountTransfer.transfer_date < end_utc,
                )
            )
            or 0
        )

        total_in = _money(sales_in + other_in)
        total_out = _money(sup_out + exp_out + other_out)

        return CashFlowResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            opening_cash_balance=opening_balance,
            cash_from_sales_and_receivables=_money(sales_in),
            other_income_received=_money(other_in),
            total_cash_inflows=total_in,
            payments_to_suppliers=_money(sup_out),
            operating_expenses_paid=_money(exp_out),
            other_cash_outflows=_money(other_out),
            total_cash_outflows=total_out,
            net_cash_flow=_money(net_flow),
            internal_transfers_volume=_money(transfers_vol),
            closing_cash_balance=closing_balance,
        )

    @staticmethod
    def get_inventory_analytics(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
    ) -> InventoryAnalyticsResponse:
        window, start_utc, end_utc, _ = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        products = list(
            db.scalars(
                select(Product)
                .options(joinedload(Product.category))
                .where(Product.business_id == business.id, Product.is_archived.is_(False))
                .order_by(Product.name.asc())
            ).all()
        )

        sold_rows = db.execute(
            select(
                SaleItem.product_id,
                func.coalesce(func.sum(SaleItem.quantity), 0),
                func.coalesce(func.sum(SaleItem.line_total), 0),
                func.coalesce(func.sum(SaleItem.cogs_amount), 0),
            )
            .join(Sale, Sale.id == SaleItem.sale_id)
            .where(
                SaleItem.business_id == business.id,
                Sale.status == "completed",
                Sale.sale_date >= start_utc,
                Sale.sale_date < end_utc,
            )
            .group_by(SaleItem.product_id)
        ).all()
        sold_map = {
            pid: (_qty(Decimal(q or 0)), _money(Decimal(rev or 0)), _money(Decimal(cogs or 0)))
            for pid, q, rev, cogs in sold_rows
        }

        mov_rows = db.execute(
            select(InventoryMovement.movement_type, InventoryMovement.quantity_delta).where(
                InventoryMovement.business_id == business.id,
                InventoryMovement.created_at >= start_utc,
                InventoryMovement.created_at < end_utc,
            )
        ).all()
        stock_in = Decimal("0.000")
        stock_out = Decimal("0.000")
        adj_net = Decimal("0.000")
        for mtype, delta in mov_rows:
            d = Decimal(delta)
            if d > 0:
                stock_in += d
            else:
                stock_out += abs(d)
            if mtype in {"adjustment_in", "adjustment_out"}:
                adj_net += d

        total_units = Decimal("0.000")
        total_wac_val = Decimal("0.00")
        total_retail_val = Decimal("0.00")
        low_count = 0
        out_count = 0
        cat_map: dict[str, dict] = {}
        rows: list[InventoryProductValuationRow] = []
        total_cogs_period = Decimal("0.00")

        for p in products:
            st = _qty(Decimal(p.current_stock))
            wac = Decimal(p.weighted_avg_cost)
            if wac <= 0 and Decimal(p.purchase_cost) > 0:
                wac = Decimal(p.purchase_cost)
            wac = _money(wac)
            sell_p = _money(Decimal(p.selling_price))
            val_wac = _money(st * wac) if st > 0 else Decimal("0.00")
            val_ret = _money(st * sell_p) if st > 0 else Decimal("0.00")
            is_low = st <= Decimal(p.min_stock_threshold)
            is_out = st <= Decimal("0.000")

            total_units += st
            total_wac_val += val_wac
            total_retail_val += val_ret
            if is_low:
                low_count += 1
            if is_out:
                out_count += 1

            u_sold, s_rev, s_cogs = sold_map.get(
                p.id, (Decimal("0.000"), Decimal("0.00"), Decimal("0.00"))
            )
            total_cogs_period += s_cogs

            row = InventoryProductValuationRow(
                product_id=p.id,
                name=p.name,
                sku=p.sku,
                unit=p.unit,
                category_name=p.category.name if p.category else None,
                current_stock=st,
                weighted_avg_cost=wac,
                selling_price=sell_p,
                stock_value_wac=val_wac,
                estimated_retail_value=val_ret,
                units_sold_in_period=u_sold,
                sales_revenue_in_period=s_rev,
                cogs_in_period=s_cogs,
                gross_profit_in_period=_money(s_rev - s_cogs),
                is_low_stock=is_low,
                is_out_of_stock=is_out,
            )
            rows.append(row)

            c_key = str(p.category_id) if p.category_id else "uncategorized"
            c_name = p.category.name if p.category else "Uncategorized"
            c_entry = cat_map.setdefault(
                c_key, {"id": None if c_key == "uncategorized" else c_key, "name": c_name, "amt": Decimal("0.00"), "qty": Decimal("0.000"), "cnt": 0}
            )
            c_entry["amt"] += val_wac
            c_entry["qty"] += st
            c_entry["cnt"] += 1

        total_wac_val = _money(total_wac_val)
        turnover = (
            (total_cogs_period / total_wac_val).quantize(MONEY_Q, rounding=ROUND_HALF_UP)
            if total_wac_val > Decimal("0.00") and total_cogs_period > Decimal("0.00")
            else None
        )

        fast_moving = sorted(
            [r for r in rows if r.units_sold_in_period > 0],
            key=lambda x: x.units_sold_in_period,
            reverse=True,
        )[:10]
        slow_moving = sorted(
            [r for r in rows if r.current_stock > 0],
            key=lambda x: (x.units_sold_in_period, -x.stock_value_wac),
        )[:10]
        low_rows = [r for r in rows if r.is_low_stock][:20]

        return InventoryAnalyticsResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            total_products=len(products),
            total_stock_units=_qty(total_units),
            total_valuation_wac=total_wac_val,
            estimated_retail_value=_money(total_retail_val),
            low_stock_count=low_count,
            out_of_stock_count=out_count,
            stock_in_qty=_qty(stock_in),
            stock_out_qty=_qty(stock_out),
            manual_adjustments_net_qty=_qty(adj_net),
            inventory_turnover_ratio=turnover,
            by_category=[
                BreakdownRow(
                    id=v["id"],
                    name=v["name"],
                    amount=_money(v["amt"]),
                    quantity=_qty(v["qty"]),
                    count=v["cnt"],
                    percentage=_pct(_money(v["amt"]), total_wac_val) or Decimal("0.00"),
                )
                for v in sorted(cat_map.values(), key=lambda x: x["amt"], reverse=True)
            ],
            fast_moving_products=fast_moving,
            slow_moving_products=slow_moving,
            low_stock_products=low_rows,
        )

    @staticmethod
    def get_expense_analytics(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
    ) -> ExpenseAnalyticsResponse:
        window, start_utc, end_utc, prev_start_utc = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        expenses = list(
            db.scalars(
                select(ExpenseRecord)
                .options(joinedload(ExpenseRecord.category))
                .where(
                    ExpenseRecord.business_id == business.id,
                    ExpenseRecord.status == "posted",
                    ExpenseRecord.expense_date >= start_utc,
                    ExpenseRecord.expense_date < end_utc,
                )
            ).all()
        )
        prev_total = Decimal(
            db.scalar(
                select(func.coalesce(func.sum(ExpenseRecord.amount), 0)).where(
                    ExpenseRecord.business_id == business.id,
                    ExpenseRecord.status == "posted",
                    ExpenseRecord.expense_date >= prev_start_utc,
                    ExpenseRecord.expense_date < start_utc,
                )
            )
            or 0
        )

        total_exp = Decimal("0.00")
        paid_exp = Decimal("0.00")
        unpaid_exp = Decimal("0.00")
        cat_map: dict[str, dict] = {}
        daily_map: dict[date, tuple[Decimal, int]] = defaultdict(lambda: (Decimal("0.00"), 0))
        monthly_map: dict[date, tuple[Decimal, int]] = defaultdict(lambda: (Decimal("0.00"), 0))

        for exp in expenses:
            amt = Decimal(exp.amount)
            total_exp += amt
            paid_exp += Decimal(exp.amount_paid)
            unpaid_exp += Decimal(exp.outstanding_amount)

            l_date = AnalyticsService._local_date(exp.expense_date, window.timezone)
            d_a, d_c = daily_map[l_date]
            daily_map[l_date] = (d_a + amt, d_c + 1)
            m_d = l_date.replace(day=1)
            m_a, m_c = monthly_map[m_d]
            monthly_map[m_d] = (m_a + amt, m_c + 1)

            c_id = str(exp.category_id)
            c_name = exp.category.name if exp.category else "Other"
            c_entry = cat_map.setdefault(
                c_id, {"id": c_id, "name": c_name, "amt": Decimal("0.00"), "cnt": 0}
            )
            c_entry["amt"] += amt
            c_entry["cnt"] += 1

        total_exp = _money(total_exp)
        prev_total = _money(prev_total)

        return ExpenseAnalyticsResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            total_expenses=total_exp,
            paid_expenses=_money(paid_exp),
            unpaid_expenses=_money(unpaid_exp),
            expense_count=len(expenses),
            previous_period_total=prev_total,
            expense_growth_pct=_growth_pct(total_exp, prev_total),
            by_category=[
                BreakdownRow(
                    id=v["id"],
                    name=v["name"],
                    amount=_money(v["amt"]),
                    count=v["cnt"],
                    percentage=_pct(_money(v["amt"]), total_exp) or Decimal("0.00"),
                )
                for v in sorted(cat_map.values(), key=lambda x: x["amt"], reverse=True)
            ],
            daily_trend=[
                TrendPoint(label=d.isoformat(), period_start=d, amount=_money(a), count=c)
                for d, (a, c) in sorted(daily_map.items())
            ],
            monthly_trend=[
                TrendPoint(label=d.strftime("%Y-%m"), period_start=d, amount=_money(a), count=c)
                for d, (a, c) in sorted(monthly_map.items())
            ],
        )

    @staticmethod
    def get_customer_analytics(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
    ) -> CustomerAnalyticsResponse:
        window, start_utc, end_utc, _ = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        total_customers = int(
            db.scalar(
                select(func.count(Customer.id)).where(
                    Customer.business_id == business.id, Customer.is_active.is_(True)
                )
            )
            or 0
        )

        sales = list(
            db.scalars(
                select(Sale)
                .options(joinedload(Sale.customer))
                .where(
                    Sale.business_id == business.id,
                    Sale.status == "completed",
                    Sale.sale_date >= start_utc,
                    Sale.sale_date < end_utc,
                )
            ).all()
        )
        cust_map: dict[str, dict] = {}
        period_total = Decimal("0.00")
        period_paid = Decimal("0.00")
        for s in sales:
            period_total += Decimal(s.grand_total)
            period_paid += Decimal(s.amount_paid)
            if s.customer_id is None:
                continue
            entry = cust_map.setdefault(
                str(s.customer_id),
                {"id": str(s.customer_id), "name": s.customer.name if s.customer else "Customer", "amt": Decimal("0.00"), "out": Decimal("0.00"), "cnt": 0},
            )
            entry["amt"] += Decimal(s.grand_total)
            entry["out"] += Decimal(s.outstanding_amount)
            entry["cnt"] += 1

        aging = FinanceService.get_receivables_aging(db, business)
        overdue = aging.totals.total - aging.totals.current

        return CustomerAnalyticsResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            total_customers=total_customers,
            active_credit_customers=len(aging.partners),
            total_customer_sales=_money(period_total),
            total_receivables=aging.totals.total,
            overdue_receivables=_money(max(Decimal("0.00"), overdue)),
            collection_rate_pct=_pct(_money(period_paid), _money(period_total)),
            top_customers=[
                BreakdownRow(
                    id=v["id"],
                    name=v["name"],
                    amount=_money(v["amt"]),
                    secondary_amount=_money(v["out"]),
                    count=v["cnt"],
                    percentage=_pct(_money(v["amt"]), _money(period_total)) or Decimal("0.00"),
                )
                for v in sorted(cust_map.values(), key=lambda x: x["amt"], reverse=True)[:15]
            ],
        )

    @staticmethod
    def get_supplier_analytics(
        db: Session,
        business: Business,
        *,
        preset: str = "this_month",
        start_date: date | None = None,
        end_date: date | None = None,
    ) -> SupplierAnalyticsResponse:
        window, start_utc, end_utc, _ = AnalyticsService.resolve_window(
            business, preset=preset, start_date=start_date, end_date=end_date
        )

        total_suppliers = int(
            db.scalar(
                select(func.count(Supplier.id)).where(
                    Supplier.business_id == business.id, Supplier.is_active.is_(True)
                )
            )
            or 0
        )

        purchases = list(
            db.scalars(
                select(Purchase)
                .options(joinedload(Purchase.supplier))
                .where(
                    Purchase.business_id == business.id,
                    Purchase.status == "received",
                    Purchase.purchase_date >= start_utc,
                    Purchase.purchase_date < end_utc,
                )
            ).all()
        )
        sup_map: dict[str, dict] = {}
        period_total = Decimal("0.00")
        for pur in purchases:
            period_total += Decimal(pur.grand_total)
            if pur.supplier_id is None:
                continue
            entry = sup_map.setdefault(
                str(pur.supplier_id),
                {"id": str(pur.supplier_id), "name": pur.supplier.name if pur.supplier else "Supplier", "amt": Decimal("0.00"), "out": Decimal("0.00"), "cnt": 0},
            )
            entry["amt"] += Decimal(pur.grand_total)
            entry["out"] += Decimal(pur.outstanding_amount)
            entry["cnt"] += 1

        aging = FinanceService.get_payables_aging(db, business)
        overdue = aging.totals.total - aging.totals.current

        return SupplierAnalyticsResponse(
            business_id=business.id,
            currency=business.default_currency,
            window=window,
            total_suppliers=total_suppliers,
            active_payable_suppliers=len(aging.partners),
            total_supplier_purchases=_money(period_total),
            total_payables=aging.totals.total,
            overdue_payables=_money(max(Decimal("0.00"), overdue)),
            top_suppliers=[
                BreakdownRow(
                    id=v["id"],
                    name=v["name"],
                    amount=_money(v["amt"]),
                    secondary_amount=_money(v["out"]),
                    count=v["cnt"],
                    percentage=_pct(_money(v["amt"]), _money(period_total)) or Decimal("0.00"),
                )
                for v in sorted(sup_map.values(), key=lambda x: x["amt"], reverse=True)[:15]
            ],
        )
