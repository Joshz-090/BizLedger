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

## Phase 6 Agentic AI Action Proposals & Execution (`ai:propose`, `ai:approve`)

- `GET /businesses/{business_id}/ai/proposals` (`ai:read`) — List AI action proposals (`status` filter: `pending`, `executed`, `rejected`, `failed`).
- `POST /businesses/{business_id}/ai/proposals` (`ai:propose`) — Validate and stage a pending proposal (`stock_adjustment`, `expense_draft`, or `purchase_draft`) with impact preview and `approval_request` notification.
- `GET /businesses/{business_id}/ai/proposals/{proposal_id}` (`ai:read`) — Fetch proposal details & immutable `AIExecutionHistory`.
- `POST /businesses/{business_id}/ai/proposals/{proposal_id}/approve` (`ai:approve` + domain write permission) — Human confirmation executing once via `InventoryService`, `FinanceService`, or `PurchaseService` with idempotency, `AuditLog`, and execution history.
- `POST /businesses/{business_id}/ai/proposals/{proposal_id}/reject` (`ai:approve`) — Reject pending proposal with optional reason.

## Phase 7 SMS Intelligence & Smart Integrations (`sms:*`, `integrations:*`)

- `GET /businesses/{business_id}/sms-intelligence/sources` (`sms:read`) & `PATCH .../sources/{source_type}` (`sms:process`) — Manage opt-in consent, privacy retention, and OTP filtering per input method (`manual_paste`, `share_sheet`, `csv_import`, `provider_webhook`).
- `POST /businesses/{business_id}/sms-intelligence/messages` (`sms:process`) — Filter OTPs locally, extract Ethiopian bank/mobile money fields deterministically (Telebirr, CBE, Amole, Awash, Chapa, COOP), detect duplicates, and generate match candidates.
- `GET /businesses/{business_id}/sms-intelligence/candidates` & `GET .../candidates/{candidate_id}` (`sms:read`) — Review pending/confirmed/rejected candidates.
- `POST /businesses/{business_id}/sms-intelligence/candidates/{candidate_id}/confirm` (`sms:confirm`) & `POST .../reject` (`sms:process`) — Confirm candidate into audited customer payment, supplier payment, income, expense, transfer, or fee, or reject with reason.
- `POST /businesses/{business_id}/sms-intelligence/purge-expired` (`sms:process`) — Purge expired raw message content per retention policy.
- `GET /integrations/providers` — List available integration provider definitions & capability/limitation metadata.
- `GET /PUT /businesses/{business_id}/integrations` & `POST .../integrations/{provider_code}/test` (`integrations:read`, `integrations:manage`) — Configure Fernet-encrypted sandbox/provider settings & test connection.
- `POST /businesses/{business_id}/integrations/webhooks/{provider_code}` — Verify `X-BizLedger-Signature` HMAC-SHA256 webhook signature and enqueue deduplicated transaction candidate.
- `POST /businesses/{business_id}/integrations/csv/import` (`integrations:manage`) & `GET .../integrations/csv/export` (`integrations:read`) — Import bank/mobile-money CSV rows into SMS candidates and export reconciled CSV statements.
- `GET /businesses/{business_id}/integrations/sync-logs` (`integrations:read`) — Inspect integration sync/webhook/CSV audit history.

## Phase 8 Notifications, Monitoring & Production Readiness (`business:read`)

- `GET /health`, `GET /api/v1/health`, `GET /api/v1/health/db` — Public liveness and strict DB readiness probes.
- `GET /api/v1/health/metrics` (authenticated) — Uptime seconds, `requests_total`, `errors_4xx`, `errors_5xx`, `slow_requests_1s`, `rate_limited_total`.
- `GET /businesses/{business_id}/notifications` (`unread_only`, `limit`) — Permission-filtered alerts (`low_stock`, `customer_debt`, `supplier_payable`, `sync_failure`, `system_alert`, etc.).
- `POST /businesses/{business_id}/notifications/scan` — Run deduplicated low-stock and overdue AR/AP alert scan for the business.
- `POST /businesses/{business_id}/notifications/sync-failure` — Log mobile offline sync conflict/failure notice.
- `PATCH /businesses/{business_id}/notifications/{notification_id}/read` & `POST .../read-all` — Mark one or all notifications read.
- `GET /businesses/{business_id}/notifications/preferences` & `PATCH .../preferences/{category}` — Configure in-app, push, and email notification preferences per category.


