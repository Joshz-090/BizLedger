# BizLedger Database Architecture (Revisions `0001` – `0012`)

## 1. Migration History & Scope
All database schema changes are versioned in `backend/alembic/versions/`:
- `0001_initial_foundation` — Core users, roles, permissions, role_permissions, businesses, business_memberships, product_categories, products, inventory_movements (with PostgreSQL immutability triggers & RLS).
- `0002_membership_invitations_audit` — `business_invitations` and append-only `audit_logs`.
- `0003_product_image_url` — Optional `products.image_url`.
- `0004_sales_purchases_partners` — `customers`, `suppliers`, `sales`, `sale_items`, `sale_payments`, `purchases`, `purchase_items`, `purchase_payments`.
- `0005` / `0006` / `0007_finance_and_accounting` / `0008_analytics_foundation` — `financial_accounts`, `account_transfers`, `income_categories`, `income_records`, `expense_categories`, `expense_records`, `expense_payments`, `chart_of_accounts`, `journal_entries`, `journal_entry_lines`, `financial_periods`, WAC `weighted_avg_cost` & `cogs_total`.
- `0009_ai_assistant` — `ai_conversations`, `ai_messages`, `ai_tool_calls`, `ai_usage_logs`.
- `0010_sms_and_integrations` — `sms_processing_sources`, `transaction_message_candidates`, `transaction_detection_results`, `transaction_match_suggestions`, `integration_providers`, `business_integrations`, `integration_events`, `integration_sync_logs`.
- `0011_notifications_and_perf` — `notifications`, `notification_preferences`, plus 4 composite performance indexes:
  - `ix_sales_biz_status_date` on `sales (business_id, status, sale_date)`
  - `ix_purchases_biz_status_date` on `purchases (business_id, status, purchase_date)`
  - `ix_expenses_biz_status_date` on `expense_records (business_id, status, expense_date)`
  - `ix_products_biz_arch_stock` on `products (business_id, is_archived, current_stock)`
- `0012_ai_action_proposals` (head) — `ai_action_proposals` (`stock_adjustment`, `expense_draft`, `purchase_draft` proposals, preview JSON, idempotency) & `ai_execution_history` (immutable execution ledger) with RLS + `ai:propose` / `ai:approve` RBAC seeding.

## 2. Integrity, Precision & Multi-Tenancy Controls
- **Monetary & Stock Precision**: `NUMERIC(14, 2)` for currency fields and `NUMERIC(14, 3)` for stock quantities; no IEEE-754 floating-point columns for financial totals.
- **Deduplicated Alerts (`notifications`)**: Partial unique index `uq_notif_biz_dedup` on `(business_id, dedup_key)` where `dedup_key IS NOT NULL` prevents alert storms across repeated worker cycles.
- **Tenant Isolation & RLS**: Every tenant table sets `business_id` (`ON DELETE RESTRICT`) and enforces PostgreSQL Row Level Security `tenant_isolation_policy` (`public.is_business_member(business_id)`). Composite foreign keys (`(business_id, id)`) block cross-business joins.
- **History Preservation**: `inventory_movements` and posted `journal_entries` use immutability protections; cancellations/edits post compensating movements or reversing entries.
