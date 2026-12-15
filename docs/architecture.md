# BizLedger Architecture & Extension Blueprint

## 1. Phase 1 Scope & Architectural Principles

BizLedger is designed as a multi-tenant, AI-ready, offline-capable business management platform starting with Ethiopian SMEs (default currency `ETB`).

Key principles enforced from Phase 1:
- **Strict Tenant Isolation**: Every business-owned entity references `business_id` (`ON DELETE RESTRICT`). Backend services verify both authenticated user identity (via Supabase JWT) and active `business_memberships` + `role_permissions` in PostgreSQL before any read or write. Supabase PostgreSQL Row Level Security (RLS) provides defense-in-depth at the database layer.
- **Ledger-Based Inventory**: Current stock is never edited arbitrarily. Opening stock and manual adjustments append immutable records to `inventory_movements` and atomically update `products.current_stock` inside a single database transaction with row-level locking (`SELECT ... FOR UPDATE`).
- **Exact Monetary & Quantity Precision**: Financial amounts use `NUMERIC(14, 2)` in PostgreSQL and `Decimal` in Python (serialized as decimal strings on JSON boundaries). Stock quantities use `NUMERIC(14, 3)` to support piece, weight, volume, and packaging units.
- **Service-Layer Reusability**: Route handlers contain zero business logic; domain services receive explicit `actor_user_id`, `business_id`, and typed schemas so future AI tool executors and offline sync workers can invoke the exact same validated workflows.

---

## 2. Phase 1 Database Entities

1. `users`: Internal user identity mapped 1:1 to Supabase Auth `auth.users.id` via `auth_user_id`.
2. `roles`: Seeded system roles (`owner`, `manager`, `cashier`, `inventory_manager`).
3. `permissions` & `role_permissions`: Granular RBAC capability mapping.
4. `businesses`: Tenant root entity (`default_currency = 'ETB'`, `allow_negative_stock = false`, `owner_user_id`).
5. `business_memberships`: Many-to-many link between `users` and `businesses` with `role_id` and `status` (`active`, `invited`, `suspended`).
6. `product_categories`: Business-scoped categories with `is_archived` soft-archiving.
7. `products`: Business-scoped items with SKU, optional barcode, explicit `unit`, `purchase_cost`, `selling_price`, `min_stock_threshold`, cached `current_stock`, optional `image_url` (for future Supabase Storage), and `is_archived`.
8. `inventory_movements`: Append-only stock ledger (`movement_type`, `quantity_delta`, `quantity_before`, `quantity_after`, `unit_cost`, `reason`, `notes`, `reference_type`, `reference_id`, `idempotency_key`, `performed_by_user_id`, `created_at`).
9. `business_invitations` & `audit_logs`: Secure expiring employee invitations (SHA-256 hashed tokens) and append-only audit trail for membership, role, and ownership changes.

---

## 3. Planned Future Entity Integration Points (Post-Phase 1)

These tables are **not** created in Phase 1 to avoid empty unused tables, but the Phase 1 schema already reserves clean foreign-key and reference hooks for them:

| Future Module | Planned Entities | Phase 1 Integration Hook |
| :--- | :--- | :--- |
| **Branches** | `branches` | Add nullable `branch_id` FK to `business_memberships` and `inventory_movements` (plus future `sales`/`purchases`). |
| **Sales & Purchasing** | `customers`, `suppliers`, `sales`, `sale_items`, `purchases`, `purchase_items` | Each committed sale/purchase inserts `inventory_movements` rows with `reference_type` (`'sale'` / `'purchase'`) and `reference_id`, plus `movement_type` (`sale`, `purchase`, `sale_return`, `purchase_return`). |
| **Financials & Debts** | `financial_accounts`, `income_records`, `expenses`, `payments`, `customer_debts`, `supplier_debts` | Scope by `business_id`, store money in `NUMERIC(14, 2)` using business `default_currency`, link to `sales`/`purchases` and `users`. |
| **SMS Intelligence** | `sms_messages`, `sms_transaction_matches` | Scope by `business_id`; matched bank/mobile-money SMS transactions propose `income_records`, `expenses`, or `payments` through backend services. |
| **Agentic AI Assistant** | `ai_conversations`, `ai_action_proposals`, `ai_execution_history` | AI calls registered backend services (never raw SQL). Proposals capture `business_id`, `requested_by_user_id`, `idempotency_key`, human-confirmation state, and execution status. |
| **Governance & Alerts** | `audit_logs`, `notifications` | Record sensitive changes (role edits, business settings, stock policies) and low-stock alerts triggered from `inventory_movements` thresholds. |

---

## 4. Offline Synchronization Readiness

Phase 1 prepares for future offline-first mobile sync without building the sync engine yet:
1. **Client-Safe UUIDv4 IDs**: Primary keys are UUIDs so offline records can be assigned stable identifiers before upload.
2. **Idempotency Keys**: `inventory_movements` enforces a unique `(business_id, idempotency_key)` constraint (when non-null), preventing duplicate ledger deductions if a client retries a request over an unstable Ethiopian mobile connection.
3. **Repository Separation**: Flutter UI widgets depend only on Riverpod providers and repository interfaces (`data/` vs `domain/`), allowing a local SQLite/Drift outbox queue to be plugged in behind repositories later.
4. **UTC Timestamps**: All server timestamps are timezone-aware UTC (`TIMESTAMPTZ`).
