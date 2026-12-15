# BizLedger Phase 3 — Financial Management & Accounting Foundation

Phase 3 adds centralized financial control, cash/bank account tracking, non-sale income, operating expenses, accounts receivable/payable statements and aging, and a balanced double-entry general ledger on top of Phase 1 & Phase 2.

## Core Capabilities

1. **Inventory Valuation & COGS (`Product.weighted_avg_cost`)**:
   - Maintained via moving weighted average cost (`WAC`) whenever inventory enters at known cost (`opening_stock`, `stock_in` with `unit_cost`, or `purchase` receipt).
   - Snapshot onto `sale_items.unit_cost_snapshot` and `sale_items.cogs_amount` at sale completion so historical profit never shifts retroactively.
2. **Double-Entry General Ledger**:
   - `chart_of_accounts`, `financial_periods`, `journal_entries`, `journal_entry_lines`.
   - Enforces `sum(debit) == sum(credit)` and `debit > 0 XOR credit > 0` before posting.
   - Posted journal entries are immutable; corrections create compensating reversal entries.
3. **Financial Accounts & Internal Transfers**:
   - `financial_accounts` (`cash`, `bank`, `mobile_money`, `other`) mapped to asset CoA accounts.
   - `account_transfers` move funds between liquid accounts without inflating revenue or expenses.
4. **Income & Operating Expense Management**:
   - `income_categories` & `income_records` capture non-sale operating income without double-counting sales revenue.
   - `expense_categories`, `expense_records`, and `expense_payments` support paid, partial, and unpaid bills, cleanly separated from inventory purchases.
5. **Customer Receivables (AR) & Supplier Payables (AP)**:
   - Aging buckets (`current`, `1-30d`, `31-60d`, `61-90d`, `90d+`) and chronological partner statements with audited `financial_adjustments`.
