# BizLedger Phase 2 REST API Reference (`/api/v1`)

All routes require a verified Supabase Bearer JWT and active membership in `{business_id}` with the indicated RBAC permission.

## Customers (`customer:read`, `customer:write`)

- `GET /businesses/{business_id}/customers` — Paginated list with `search`, `customer_type`, `include_inactive`.
- `POST /businesses/{business_id}/customers` — Create customer.
- `GET /businesses/{business_id}/customers/{customer_id}` — Details + receivable & sales totals.
- `PATCH /businesses/{business_id}/customers/{customer_id}` — Update / deactivate.
- `GET /businesses/{business_id}/customers/{customer_id}/sales` — Customer sales history (`sale:read`).
- `GET /businesses/{business_id}/customers/{customer_id}/payments` — Customer payment history (`sale:read`).

## Suppliers (`supplier:read`, `supplier:write`)

- `GET /businesses/{business_id}/suppliers` — Paginated list with `search`, `include_inactive`.
- `POST /businesses/{business_id}/suppliers` — Create supplier.
- `GET /businesses/{business_id}/suppliers/{supplier_id}` — Details + payable & purchase totals.
- `PATCH /businesses/{business_id}/suppliers/{supplier_id}` — Update / deactivate.
- `GET /businesses/{business_id}/suppliers/{supplier_id}/purchases` — Supplier purchase history (`purchase:read`).
- `GET /businesses/{business_id}/suppliers/{supplier_id}/payments` — Supplier payment history (`purchase:read`).

## Sales (`sale:read`, `sale:write`, `sale:cancel`, `sale:payment`)

- `GET /businesses/{business_id}/sales/summary` — Revenue, collected, receivables, recent sales.
- `GET /businesses/{business_id}/sales` — Paginated list (`search`, `customer_id`, `status`, `payment_status`, `date_from`, `date_to`).
- `POST /businesses/{business_id}/sales` — Create draft or completed sale (recalculates totals, deducts stock if completed, records optional initial payment).
- `GET /businesses/{business_id}/sales/{sale_id}` — Full invoice with line items and payments.
- `PATCH /businesses/{business_id}/sales/{sale_id}` — Edit draft sale.
- `POST /businesses/{business_id}/sales/{sale_id}/complete` — Complete draft sale and deduct stock.
- `POST /businesses/{business_id}/sales/{sale_id}/cancel` — Cancel sale with reason; reverses stock & posted payments.
- `GET /businesses/{business_id}/sales/{sale_id}/payments` — Payment history for invoice.
- `POST /businesses/{business_id}/sales/{sale_id}/payments` — Idempotent payment recording.

## Purchases (`purchase:read`, `purchase:write`, `purchase:cancel`, `purchase:payment`)

- `GET /businesses/{business_id}/purchases/summary` — Purchased value, paid, payables, recent purchases.
- `GET /businesses/{business_id}/purchases` — Paginated list (`search`, `supplier_id`, `status`, `payment_status`, `date_from`, `date_to`).
- `POST /businesses/{business_id}/purchases` — Create draft, ordered, or received purchase.
- `GET /businesses/{business_id}/purchases/{purchase_id}` — Full purchase details with line items and payments.
- `PATCH /businesses/{business_id}/purchases/{purchase_id}/status` — Advance `draft` -> `ordered` -> `received` (adds stock on receipt).
- `POST /businesses/{business_id}/purchases/{purchase_id}/cancel` — Cancel purchase with reason; reverses received stock & posted payments.
- `GET /businesses/{business_id}/purchases/{purchase_id}/payments` — Payment history for purchase.
- `POST /businesses/{business_id}/purchases/{purchase_id}/payments` — Idempotent supplier payment recording.

## Phase 3 Financial Management (`/businesses/{business_id}/finance`)

- `GET /finance/summary` (`finance:read`) — Cash, bank, mobile money, AR, AP, unpaid expenses, income & opex summary.
- `GET /POST /finance/accounts` (`finance:read`, `finance:manage`) — List or create financial accounts.
- `PATCH /finance/accounts/{account_id}` (`finance:manage`) — Update account name/default/active state.
- `GET /finance/accounts/{account_id}/ledger` (`finance:read`) — Posted ledger lines affecting an account.
- `GET /POST /finance/transfers` (`finance:read`, `finance:manage`) — List or execute idempotent internal transfers.
- `GET /POST /finance/income/categories` (`income:read`, `income:write`) — Income categories.
- `GET /POST /finance/income` & `PATCH /finance/income/{income_id}` (`income:read`, `income:write`) — Other non-sale income records.
- `GET /POST /finance/expenses/categories` (`expense:read`, `expense:write`) — Expense categories.
- `GET /POST /finance/expenses` & `PATCH /finance/expenses/{expense_id}` (`expense:read`, `expense:write`) — Operating expense bills.
- `POST /finance/expenses/{expense_id}/payments` (`expense:write`) — Record payment against unpaid/partial operating expense.
- `GET /finance/receivables/aging` & `GET /finance/receivables/statement/{customer_id}` (`finance:read`) — Customer AR aging & statement.
- `GET /finance/payables/aging` & `GET /finance/payables/statement/{supplier_id}` (`finance:read`) — Supplier AP aging & statement.
- `POST /finance/adjustments` (`finance:manage`) — Audited AR/AP/account reconciliation adjustments.

## Phase 3 Double-Entry Accounting (`/businesses/{business_id}/accounting`)

- `GET /POST /accounting/accounts` (`accounting:read`, `accounting:manage`) — Chart of Accounts.
- `PATCH /DELETE /accounting/accounts/{account_id}` (`accounting:manage`) — Update or delete unreferenced CoA account.
- `GET /POST /accounting/journal-entries` (`accounting:read`, `accounting:manage`) — List or create manual balanced journal entries.
- `POST /accounting/journal-entries/{entry_id}/post` & `POST .../reverse` (`accounting:manage`) — Post draft or reverse posted entry.
- `GET /accounting/trial-balance` (`accounting:read`) — Live trial balance verifying total debits == total credits.
- `GET /POST /accounting/periods` & `PATCH /accounting/periods/{period_id}/status` (`accounting:read`, `accounting:manage`) — Open/close/lock financial periods.

## Phase 4 Analytics (`/businesses/{business_id}/analytics`, permission: `analytics:read`)

Query parameters supported across all analytics routes: `preset` (`today`, `yesterday`, `this_week`, `last_week`, `this_month`, `last_month`, `this_year`, `custom`), `start_date`, `end_date`.

- `GET /analytics/dashboard` — KPI summary + growth comparisons + incomplete cost flag.
- `GET /analytics/sales` — Sales revenue, discounts, tax, trends, top products, categories, customers & staff (`product_id`, `category_id`, `customer_id` optional filters).
- `GET /analytics/purchases` — Purchase volume, payables, trends, top suppliers/products (`supplier_id` filter).
- `GET /analytics/profit-and-loss` — Accrual Income Statement with WAC COGS & margin percentages.
- `GET /analytics/cash-flow` — Reconciled Cash Flow Statement (`opening + net_cash_flow == closing`).
- `GET /analytics/inventory` — WAC stock valuation, retail estimate, category breakdown, turnover, fast/slow movers.
- `GET /analytics/expenses` — Expenses by category, paid vs unpaid, daily/monthly trend.
- `GET /analytics/customers` & `GET /analytics/suppliers` — Partner concentration, receivables/payables & collection rates.

## Phase 5 AI Business Assistant (`ai:read`, `ai:use`)

Mounted at `/businesses/{business_id}/ai/...` (with `/ai/...` aliases accepting `business_id` query/body or `X-Business-Id` header):

- `POST /ai/conversations` & `GET /ai/conversations` — Create or list user-private conversations for the active business.
- `GET /PATCH /DELETE /ai/conversations/{conversation_id}` — Fetch detail + messages, rename/archive, or delete conversation.
- `GET /POST /ai/conversations/{conversation_id}/messages` — List history or execute grounded AI turn.
- `POST /businesses/{business_id}/ai/conversations/{conversation_id}/messages/stream` — Server-Sent Events (`text/event-stream`) grounded response stream.
- `GET /ai/suggestions` — Permission-adapted starter prompts.
- `GET /businesses/{business_id}/ai/insights` — Evidence-based advisory business findings & recommendations.
- `GET /ai/usage` — Active provider/model status, daily token consumption, and rate-limit quota.


