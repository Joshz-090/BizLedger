# Profit & Loss Calculation Specification

BizLedger computes Profit & Loss strictly on the backend (`AnalyticsService.get_profit_and_loss`) using `Decimal` arithmetic rounded half-up to 2 decimal places (`NUMERIC(14, 2)`).

## Formula

$$\text{Net Sales Revenue} = \sum (\text{Sale.subtotal} - \text{Sale.discount\_amount}) \quad \text{for } \text{status} = \text{completed}$$

$$\text{COGS} = \sum \text{SaleItem.cogs\_amount}$$

$$\text{Gross Profit} = \text{Net Sales Revenue} - \text{COGS}$$

$$\text{Operating Profit} = \text{Gross Profit} - \text{Posted Operating Expenses}$$

$$\text{Net Profit} = \text{Operating Profit} + \text{Posted Other Operating Income}$$

## Accounting Rules
1. **Sales Tax Excluded**: `Sale.tax_amount` is a liability (`2100 Tax Payable`), excluded from `net_sales_revenue`.
2. **Cancelled & Draft Sales Excluded**: Only `status == "completed"` sales enter revenue and COGS.
3. **Debt Repayments Excluded**: Customer repayments reduce `Accounts Receivable` and never inflate revenue.
4. **Inventory Purchases Excluded**: Purchases increase Inventory assets and `Accounts Payable`; cost hits P&L only when goods are sold (COGS).
5. **Internal Transfers Excluded**: Transfers between cash/bank accounts do not impact P&L.
6. **Incomplete Cost Protection**: If any completed `SaleItem` has `unit_cost_snapshot == 0`, `has_complete_cost_data` is returned as `false` and surfaced as a warning in the mobile UI.
