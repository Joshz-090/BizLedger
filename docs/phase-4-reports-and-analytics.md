# BizLedger Phase 4 — Reports & Business Analytics

Phase 4 delivers backend-authoritative financial statements and operational analytics using SQL aggregations, exact `Decimal` arithmetic (`NUMERIC(14,2)`), and business-timezone date windows (`Africa/Addis_Ababa` default).

## Reporting Modules (`/api/v1/businesses/{business_id}/analytics`)

1. **Business Analytics Dashboard (`/dashboard`)**: Net sales revenue, COGS, gross profit & margin, operating expenses, other income, net profit & margin, liquid balances (cash/bank/mobile money), AR, AP, unpaid expenses, WAC inventory value, and previous-period growth percentages.
2. **Sales Analytics (`/sales`)**: Gross vs net sales, discounts, tax excluded, cancelled/refund totals, cash collected vs credit outstanding, payment method distribution, daily/monthly trends, top products, categories, customers, and staff performance.
3. **Purchase Analytics (`/purchases`)**: Total received purchases, paid vs payable, quantity received, daily trends, supplier/product/category rankings, with explicit separation from operating expenses.
4. **Profit & Loss (`/profit-and-loss`)**: Accrual Income Statement distinguishing sales revenue (tax-excluded) from WAC COGS, operating expenses, other operating income, and incomplete-cost warnings (`has_complete_cost_data`).
5. **Cash Flow (`/cash-flow`)**: Cash-basis reconciliation verifying `opening_cash_balance + net_cash_flow == closing_cash_balance` across cash sales, AR collections, other income received, supplier payments, paid operating expenses, and neutral internal transfers.
6. **Inventory Analytics (`/inventory`)**: Total WAC stock value, estimated retail value, category valuation, turnover ratio, fast/slow movers, and low/out-of-stock alerts.
7. **Expense, Customer & Supplier Analytics (`/expenses`, `/customers`, `/suppliers`)**: Category concentration, expense growth, overdue AR/AP totals, collection rates, and top trading partners.
