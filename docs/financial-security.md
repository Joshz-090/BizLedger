# Financial Security & Multi-Tenant Controls

1. **Tenant Isolation**: Every Phase 3 & Phase 4 table (`chart_of_accounts`, `financial_periods`, `journal_entries`, `journal_entry_lines`, `financial_accounts`, `account_transfers`, `income_categories`, `income_records`, `expense_categories`, `expense_records`, `expense_payments`, `financial_adjustments`) includes `business_id`, composite foreign keys `(business_id, ...)` referencing same-tenant parents, and PostgreSQL Row Level Security (`ENABLE ROW LEVEL SECURITY` + `tenant_isolation_policy`).
2. **RBAC Permission Boundaries**:
   - `owner`, `manager`, `accountant`: Full `finance:*`, `accounting:*`, `income:*`, `expense:*`, and `analytics:read` access (with `manager` excluded from destructive CoA/period changes where restricted or governed by explicit permission assignment).
   - `cashier`: Denied (`HTTP 403`) on `/finance/*`, `/accounting/*`, and `/analytics/*` (including `/analytics/inventory` because it exposes WAC valuation and profit margins).
   - `inventory_manager`: Denied (`HTTP 403`) on `/finance/*`, `/accounting/*`, and financial analytics.
3. **Immutable Posted Financial Records**: Posted journal entries cannot be overwritten or deleted; reversals require explicit compensating entries (`reversed_entry_id`) blocked once a `FinancialPeriod` is `closed` or `locked`.
4. **Concurrency & Idempotency**: Financial account transfers lock rows in sorted UUID order (`SELECT ... FOR UPDATE`), preventing race conditions and negative balances; payments/entries enforce unique `idempotency_key` constraints per business.
