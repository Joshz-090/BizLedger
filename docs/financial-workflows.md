# Financial Workflows

## 1. Sale & Customer Debt Workflow
1. Create completed sale (`POST /sales`): backend recalculates line subtotals, discount, and tax; snapshots `Product.weighted_avg_cost` onto `SaleItem.unit_cost_snapshot` & `cogs_amount`; posts `sale_completed` journal entry (AR / Sales Revenue / Tax Payable + COGS / Inventory).
2. Partial or subsequent customer payments (`POST /sales/{id}/payments`): idempotency-checked; decreases `Sale.outstanding_amount` & `Customer.current_balance`; increments selected `FinancialAccount` (default Cash); posts `sale_payment` journal entry (Cash/Bank / AR). Does **not** create duplicate revenue.
3. Sale cancellation (`POST /sales/{id}/cancel`): atomically restores inventory, marks payments `reversed`, updates financial account balances, and posts compensating reversal journal entries.

## 2. Purchase & Supplier Payable Workflow
1. Ordered purchase (`status=ordered`): creates obligation record without touching stock or accounting.
2. Received purchase (`status=received`): atomically increases stock ledger, recalculates `Product.weighted_avg_cost`, increases `Supplier.current_balance`, and posts `purchase_received` journal entry (Dr Inventory / Cr Accounts Payable).
3. Supplier payments (`POST /purchases/{id}/payments`): decreases `Purchase.outstanding_amount`, decreases selected `FinancialAccount`, and posts Dr AP / Cr Cash/Bank.

## 3. Operating Expense & Other Income Workflow
1. **Expenses**: Posted expenses record `Dr Expense CoA / Cr Cash/Bank` (if paid) or `Cr Accrued Expenses Payable` (if unpaid/partial). Paying an unpaid bill later via `POST /finance/expenses/{id}/payments` debits `Accrued Expenses Payable` and credits Cash/Bank.
2. **Other Income**: Non-sale operating income posts `Dr Cash/Bank / Cr Other Operating Revenue`.

## 4. Cash & Bank Transfers
1. `POST /finance/transfers` locks source & destination `FinancialAccount` rows in deterministic UUID order to avoid deadlocks, prevents overdrafts, updates both balances, and posts `Dr Destination / Cr Source`. Transfers are excluded from Revenue, Expenses, and Net Profit.
