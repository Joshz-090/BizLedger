"""Deterministic rule-grounded / scripted AI provider for tests and offline verification."""

import json
import uuid

from app.ai.providers.base import (
    AIChatMessage,
    AIProvider,
    AIProviderCapabilities,
    AIProviderResponse,
    AIToolCall,
    AIToolSpec,
    AIUsageMetrics,
)


class MockAIProvider(AIProvider):
    """Deterministic tool-driving provider that executes real read-only tools without fabricating data."""

    name = "mock"
    model = "bizledger-deterministic-v1"
    capabilities = AIProviderCapabilities(
        supports_tool_calling=True,
        supports_streaming=True,
        supports_structured_output=True,
    )

    def generate(
        self,
        *,
        system_prompt: str,
        messages: list[AIChatMessage],
        tools: list[AIToolSpec],
        max_tokens: int,
        temperature: float,
    ) -> AIProviderResponse:
        # Check whether the previous message already contains tool outputs for this turn.
        tool_outputs: list[tuple[str, dict]] = []
        last_user_text = ""
        for msg in reversed(messages):
            if msg.role == "user":
                last_user_text = msg.content.lower()
                break
            if msg.role == "tool":
                try:
                    payload = json.loads(msg.content) if msg.content else {}
                except ValueError:
                    payload = {"raw": msg.content}
                if isinstance(payload, dict) and isinstance(
                    payload.get("untrusted_business_data"), dict
                ):
                    payload = payload["untrusted_business_data"]
                tool_outputs.append((msg.tool_name or "tool", payload))

        if not tool_outputs:
            available = {t.name for t in tools}
            requested: list[AIToolCall] = []

            def _add(name: str, args: dict | None = None) -> None:
                if name in available:
                    requested.append(
                        AIToolCall(
                            call_id=f"mock_{uuid.uuid4().hex[:8]}",
                            name=name,
                            arguments=args or {},
                        )
                    )

            preset = "last_month" if "last month" in last_user_text else "this_month"
            if "today" in last_user_text:
                preset = "today"
            elif "this week" in last_user_text:
                preset = "this_week"

            if "profit" in last_user_text or "p&l" in last_user_text or "loss" in last_user_text:
                _add("get_profit_and_loss", {"preset": preset})
            if "cash flow" in last_user_text or "cashflow" in last_user_text:
                _add("get_cash_flow", {"preset": preset})
            if "compare" in last_user_text:
                _add("compare_business_periods", {"preset": preset})
            if "sale" in last_user_text or "sell" in last_user_text or "revenue" in last_user_text:
                _add("get_sales_summary", {"preset": preset})
            if "top" in last_user_text or "best" in last_user_text:
                _add("get_top_selling_products", {"preset": preset, "limit": 5})
            if "expense" in last_user_text or "cost" in last_user_text:
                _add("get_expense_summary", {"preset": preset})
            if "customer" in last_user_text or "owe me" in last_user_text or "receivable" in last_user_text:
                _add("get_customer_receivables", {})
            if "supplier" in last_user_text or "i owe" in last_user_text or "payable" in last_user_text:
                _add("get_supplier_payables", {})
            if "low" in last_user_text or "stock" in last_user_text or "inventory" in last_user_text:
                _add("get_low_stock_products", {})
                _add("get_inventory_summary", {"preset": preset})
            if "problem" in last_user_text or "anomal" in last_user_text or "investigate" in last_user_text or "recommend" in last_user_text:
                _add("identify_business_anomalies", {"preset": preset})

            if not requested:
                if "get_revenue_summary" in available:
                    _add("get_revenue_summary", {"preset": preset})
                elif "get_inventory_summary" in available:
                    _add("get_inventory_summary", {"preset": preset})

            if requested:
                return AIProviderResponse(
                    content="",
                    provider=self.name,
                    model=self.model,
                    tool_calls=tuple(requested),
                    usage=AIUsageMetrics(prompt_tokens=120, completion_tokens=30, total_tokens=150),
                    finish_reason="tool_calls",
                )

        # Build an accurate, Markdown-formatted response strictly from retrieved tool payloads.
        lines: list[str] = []
        if not tool_outputs:
            lines.append(
                "No authorized business data tools were available for your current role permissions, or no matching records exist."
            )
        else:
            lines.append("### Business Data Summary")
            for name, data in reversed(tool_outputs):
                if "error" in data:
                    lines.append(f"- **{name}**: Unavailable ({data['error']})")
                    continue
                if name == "get_profit_and_loss":
                    lines.append(
                        f"- **Profit & Loss ({data.get('currency', 'ETB')})**: "
                        f"Net Sales Revenue `{data.get('net_sales_revenue')}`, "
                        f"COGS `{data.get('cost_of_goods_sold')}`, "
                        f"Gross Profit `{data.get('gross_profit')}`, "
                        f"Operating Expenses `{data.get('operating_expenses_total')}`, "
                        f"Net Profit `{data.get('net_profit')}`."
                    )
                    if data.get("has_complete_cost_data") is False:
                        lines.append(
                            "- **Limitation**: Some sold products have zero recorded purchase cost, so gross profit may be overstated."
                        )
                elif name == "get_cash_flow":
                    lines.append(
                        f"- **Cash Flow ({data.get('currency', 'ETB')})**: "
                        f"Opening `{data.get('opening_cash_balance')}`, "
                        f"Inflows `{data.get('total_cash_inflows')}`, "
                        f"Outflows `{data.get('total_cash_outflows')}`, "
                        f"Net Cash Flow `{data.get('net_cash_flow')}`, "
                        f"Closing Cash `{data.get('closing_cash_balance')}`."
                    )
                elif name == "get_sales_summary":
                    lines.append(
                        f"- **Sales ({data.get('currency', 'ETB')})**: "
                        f"{data.get('transaction_count', 0)} completed sale(s), "
                        f"Net Revenue `{data.get('total_revenue_net')}`, "
                        f"Collected `{data.get('cash_sales_amount')}`, "
                        f"Credit Outstanding `{data.get('credit_outstanding_amount')}`."
                    )
                elif name == "get_expense_summary":
                    lines.append(
                        f"- **Operating Expenses ({data.get('currency', 'ETB')})**: "
                        f"Total `{data.get('total_expenses')}` across {data.get('expense_count', 0)} record(s) "
                        f"(Unpaid `{data.get('unpaid_expenses')}`)."
                    )
                elif name == "get_customer_receivables":
                    lines.append(
                        f"- **Customer Receivables ({data.get('currency', 'ETB')})**: "
                        f"Total owed `{data.get('total_receivables')}`, Overdue `{data.get('overdue_receivables')}`."
                    )
                elif name == "get_supplier_payables":
                    lines.append(
                        f"- **Supplier Payables ({data.get('currency', 'ETB')})**: "
                        f"Total owed `{data.get('total_payables')}`, Overdue `{data.get('overdue_payables')}`."
                    )
                elif name == "get_low_stock_products":
                    items = data.get("items") or []
                    lines.append(
                        f"- **Low Stock Alert**: {len(items)} active product(s) at or below minimum stock level."
                    )
                elif name == "identify_business_anomalies":
                    findings = data.get("findings") or []
                    if not findings:
                        lines.append("- **Anomalies Check**: No unusual findings detected.")
                    for f in findings:
                        lines.append(f"- **{f.get('title')}**: {f.get('finding')} (Next step: {f.get('next_step')})")
                else:
                    compact = json.dumps(data, default=str)
                    if len(compact) > 320:
                        compact = compact[:317] + "..."
                    lines.append(f"- **{name}**: `{compact}`")

        text = "\n".join(lines)
        return AIProviderResponse(
            content=text,
            provider=self.name,
            model=self.model,
            usage=AIUsageMetrics(prompt_tokens=220, completion_tokens=110, total_tokens=330),
            finish_reason="stop",
        )
