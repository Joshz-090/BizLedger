"""Business context, permission-aware suggestions, bounded memory window, and evidence-based insights."""

from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.ai.providers.base import AIChatMessage
from app.ai.security import sanitize_business_text
from app.database.base import utc_now
from app.models.ai import AIConversation, AIMessage
from app.permissions.guard import BusinessContext
from app.schemas.ai import AIBusinessInsightItem, AIInsightsResponse, AISuggestionItem
from app.services.analytics_service import AnalyticsService
from app.services.finance_service import FinanceService
from app.services.inventory_service import InventoryService


class AIContextService:
    """Provides grounded business context, suggestions, recommendations, and bounded chat history."""

    @staticmethod
    def get_suggestions(context: BusinessContext) -> list[AISuggestionItem]:
        """Return starter prompts adapted dynamically to caller's RBAC permissions."""
        perms = context.permissions
        suggestions: list[AISuggestionItem] = []

        if "analytics:read" in perms:
            suggestions.extend(
                [
                    AISuggestionItem(
                        title="Monthly Sales",
                        prompt="How much did my business sell this month?",
                        category="sales",
                    ),
                    AISuggestionItem(
                        title="Period Comparison",
                        prompt="Compare this month with last month.",
                        category="comparison",
                    ),
                    AISuggestionItem(
                        title="Top Products",
                        prompt="Which products are selling best?",
                        category="sales",
                    ),
                    AISuggestionItem(
                        title="Operating Expenses",
                        prompt="What are my total operating expenses?",
                        category="expenses",
                    ),
                    AISuggestionItem(
                        title="Profit & Loss",
                        prompt="Explain my current profit and loss.",
                        category="finance",
                    ),
                    AISuggestionItem(
                        title="Cash Flow",
                        prompt="How is my cash flow performing?",
                        category="finance",
                    ),
                    AISuggestionItem(
                        title="Risks & Problems",
                        prompt="What business problems should I investigate?",
                        category="insights",
                    ),
                ]
            )

        if "finance:read" in perms and "customer:read" in perms:
            suggestions.append(
                AISuggestionItem(
                    title="Customer Debts",
                    prompt="How much do customers owe me?",
                    category="debt",
                )
            )
        if "finance:read" in perms and "supplier:read" in perms:
            suggestions.append(
                AISuggestionItem(
                    title="Supplier Debts",
                    prompt="How much do I owe suppliers?",
                    category="debt",
                )
            )
        if "inventory:read" in perms:
            suggestions.append(
                AISuggestionItem(
                    title="Low Stock Alert",
                    prompt="Which products are running low?",
                    category="inventory",
                )
            )
        return suggestions

    @staticmethod
    def get_business_insights(db: Session, context: BusinessContext) -> AIInsightsResponse:
        """Compute evidence-based advisory findings directly from backend services."""
        biz = context.business
        cur = biz.default_currency
        perms = context.permissions
        insights: list[AIBusinessInsightItem] = []

        if "analytics:read" in perms:
            dash = AnalyticsService.get_dashboard(db, biz, preset="this_month")
            inv = AnalyticsService.get_inventory_analytics(db, biz, preset="this_month")
            exp = AnalyticsService.get_expense_analytics(db, biz, preset="this_month")

            if not dash.has_complete_cost_data:
                insights.append(
                    AIBusinessInsightItem(
                        category="data_quality",
                        severity="warning",
                        title="Incomplete Cost Basis",
                        finding="Some sold items in this month have zero recorded cost.",
                        supporting_data=f"Reported Gross Profit: {cur} {dash.gross_profit} on {cur} {dash.total_revenue_net} net sales.",
                        why_it_matters="Gross profit and net profit are overstated when purchase costs are missing.",
                        next_step="Update purchase costs on zero-cost products so margins stay accurate.",
                        limitation="Historical completed sales without cost snapshots cannot be auto-corrected retroactively.",
                    )
                )

            if inv.out_of_stock_count > 0 or inv.low_stock_count > 0:
                names = ", ".join(p.name for p in inv.low_stock_products[:4])
                insights.append(
                    AIBusinessInsightItem(
                        category="inventory",
                        severity="critical" if inv.out_of_stock_count > 0 else "warning",
                        title="Inventory Replenishment Review",
                        finding=f"{inv.out_of_stock_count} item(s) out of stock and {inv.low_stock_count} low on stock.",
                        supporting_data=names or f"Total active products: {inv.total_products}.",
                        why_it_matters="Stockouts halt sales on popular items.",
                        next_step="Review supplier lead times and prepare restock purchase orders.",
                    )
                )

            if dash.sales_growth_pct is not None and dash.sales_growth_pct <= Decimal("-15"):
                insights.append(
                    AIBusinessInsightItem(
                        category="sales",
                        severity="warning",
                        title="Sales Revenue Contraction",
                        finding=f"Net sales dropped {abs(dash.sales_growth_pct)}% vs the prior period.",
                        supporting_data=f"Current: {cur} {dash.total_revenue_net}; Previous: {cur} {dash.previous_revenue_net}.",
                        why_it_matters="Sustained revenue drops reduce cash flow coverage for fixed expenses.",
                        next_step="Compare top products and repeat customers between periods.",
                        limitation="Mid-period comparisons cover fewer days than full completed prior periods.",
                    )
                )

            if dash.expense_growth_pct is not None and dash.expense_growth_pct >= Decimal("20"):
                top_cat = exp.by_category[0].name if exp.by_category else "Operating Costs"
                insights.append(
                    AIBusinessInsightItem(
                        category="expenses",
                        severity="warning",
                        title="Expense Increase Detected",
                        finding=f"Operating expenses increased {dash.expense_growth_pct}% vs prior period.",
                        supporting_data=f"Current: {cur} {exp.total_expenses} (Top category: {top_cat}).",
                        why_it_matters="Rising overhead lowers operating margin.",
                        next_step=f"Review individual entries under {top_cat}.",
                    )
                )

            if inv.slow_moving_products:
                high_idle = [
                    p
                    for p in inv.slow_moving_products
                    if p.current_stock > Decimal("0") and p.units_sold_in_period == Decimal("0")
                ]
                if high_idle:
                    insights.append(
                        AIBusinessInsightItem(
                            category="inventory",
                            severity="info",
                            title="Slow-Moving Stock Tied Up in Inventory",
                            finding=f"{len(high_idle)} stocked product(s) had zero units sold this month.",
                            supporting_data=", ".join(p.name for p in high_idle[:4]),
                            why_it_matters="Slow-moving stock ties up cash that could fund fast-moving items.",
                            next_step="Consider bundle promotions or reducing future reorder quantities.",
                        )
                    )
        elif "inventory:read" in perms:
            inv_sum = InventoryService.get_summary(db, biz)
            if inv_sum.low_stock_count > 0 or inv_sum.out_of_stock_count > 0:
                insights.append(
                    AIBusinessInsightItem(
                        category="inventory",
                        severity="warning",
                        title="Low / Out-of-Stock Items",
                        finding=f"{inv_sum.out_of_stock_count} out of stock and {inv_sum.low_stock_count} low stock.",
                        supporting_data=f"Total active products: {inv_sum.total_products}.",
                        why_it_matters="Maintaining safety stock avoids lost customer orders.",
                        next_step="Coordinate replenishment with purchasing.",
                    )
                )

        if "finance:read" in perms:
            if "customer:read" in perms:
                ar = FinanceService.get_receivables_aging(db, biz)
                overdue_ar = (
                    ar.totals.days_1_30
                    + ar.totals.days_31_60
                    + ar.totals.days_61_90
                    + ar.totals.days_over_90
                )
                if overdue_ar > Decimal("0"):
                    insights.append(
                        AIBusinessInsightItem(
                            category="debt",
                            severity="warning",
                            title="Overdue Customer Receivables",
                            finding=f"{cur} {overdue_ar} in customer invoices is overdue.",
                            supporting_data=f"{len(ar.partners)} customer(s) hold {cur} {ar.totals.total} total balance.",
                            why_it_matters="Overdue credit reduces liquid working capital.",
                            next_step="Prioritize collection calls starting with oldest aging buckets.",
                        )
                    )
            if "supplier:read" in perms:
                ap = FinanceService.get_payables_aging(db, biz)
                overdue_ap = (
                    ap.totals.days_1_30
                    + ap.totals.days_31_60
                    + ap.totals.days_61_90
                    + ap.totals.days_over_90
                )
                if overdue_ap > Decimal("0"):
                    insights.append(
                        AIBusinessInsightItem(
                            category="debt",
                            severity="warning",
                            title="Overdue Supplier Payables",
                            finding=f"{cur} {overdue_ap} owed to suppliers is past due.",
                            supporting_data=f"Total supplier payables: {cur} {ap.totals.total}.",
                            why_it_matters="Timely supplier settlements protect restocking credit terms.",
                            next_step="Schedule supplier repayments from available liquid accounts.",
                        )
                    )

        return AIInsightsResponse(
            business_id=biz.id,
            currency=cur,
            generated_at=utc_now(),
            insights=insights,
        )

    @staticmethod
    def load_context_window(
        db: Session,
        conversation: AIConversation,
        *,
        limit: int,
    ) -> list[AIChatMessage]:
        """Select only the most recent N conversation turns to bound context cost."""
        recent_desc = list(
            db.scalars(
                select(AIMessage)
                .where(
                    AIMessage.business_id == conversation.business_id,
                    AIMessage.conversation_id == conversation.id,
                    AIMessage.message_type != "error",
                    AIMessage.role.in_(("user", "assistant")),
                )
                .order_by(AIMessage.created_at.desc())
                .limit(max(2, limit))
            ).all()
        )
        recent_asc = list(reversed(recent_desc))
        return [
            AIChatMessage(role=m.role, content=m.content) for m in recent_asc
        ]

    @staticmethod
    def update_compact_summary(db: Session, conversation: AIConversation) -> None:
        """Maintain a concise rolling summary when history exceeds the short window."""
        user_topics = list(
            db.scalars(
                select(AIMessage.content)
                .where(
                    AIMessage.business_id == conversation.business_id,
                    AIMessage.conversation_id == conversation.id,
                    AIMessage.role == "user",
                )
                .order_by(AIMessage.created_at.desc())
                .limit(5)
            ).all()
        )
        if user_topics:
            snippets = [
                sanitize_business_text(t, max_len=70) or "" for t in reversed(user_topics)
            ]
            conversation.summary = "Recent user topics: " + " | ".join(
                s for s in snippets if s
            )
