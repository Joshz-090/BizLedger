# BizLedger Database Architecture & Design (PostgreSQL / Supabase)

## 1. Entity Relationship Diagram

```mermaid
erDiagram
    users ||--o{ business_memberships : "belongs via"
    users ||--o{ businesses : "owns"
    users ||--o{ inventory_movements : "performs"
    roles ||--o{ business_memberships : "assigned to"
    roles ||--o{ role_permissions : "grants"
    permissions ||--o{ role_permissions : "linked in"
    businesses ||--o{ business_memberships : "has members"
    businesses ||--o{ product_categories : "scopes"
    businesses ||--o{ products : "owns"
    businesses ||--o{ inventory_movements : "records"
    product_categories ||--o{ product_categories : "parent_category_id"
    product_categories ||--o{ products : "categorizes"
    products ||--o{ inventory_movements : "ledger history"

    users {
        uuid id PK
        uuid auth_user_id UK
        string email UK
        string full_name
        string phone
        string avatar_url
        boolean is_active
        timestamptz created_at
        timestamptz updated_at
    }

    businesses {
        uuid id PK
        string name
        string business_type
        text description
        string phone
        string email
        text address
        string city
        string country
        char_3 default_currency
        string timezone
        boolean allow_negative_stock
        uuid owner_user_id FK
        boolean is_active
        timestamptz created_at
        timestamptz updated_at
    }

    business_memberships {
        uuid id PK
        uuid business_id FK
        uuid user_id FK
        uuid role_id FK
        string status
        timestamptz joined_at
        uuid invited_by_user_id FK
        timestamptz created_at
        timestamptz updated_at
    }

    roles {
        uuid id PK
        string code UK
        string name
        string description
        boolean is_system
    }

    permissions {
        uuid id PK
        string code UK
        string description
    }

    role_permissions {
        uuid role_id PK,FK
        uuid permission_id PK,FK
    }

    product_categories {
        uuid id PK
        uuid business_id FK
        uuid parent_category_id FK
        string name
        text description
        boolean is_archived
        timestamptz created_at
        timestamptz updated_at
    }

    products {
        uuid id PK
        uuid business_id FK
        uuid category_id FK
        string name
        text description
        string sku
        string barcode
        string unit
        numeric_14_2 purchase_cost
        numeric_14_2 selling_price
        numeric_14_3 min_stock_threshold
        numeric_14_3 current_stock
        string image_url
        boolean is_archived
        timestamptz created_at
        timestamptz updated_at
    }

    business_invitations {
        uuid id PK
        uuid business_id FK
        string email
        uuid role_id FK
        string status
        string token_hash UK
        uuid invited_by_user_id FK
        uuid accepted_by_user_id FK
        timestamptz expires_at
        timestamptz accepted_at
        timestamptz created_at
        timestamptz updated_at
    }

    audit_logs {
        uuid id PK
        uuid business_id FK
        uuid actor_user_id FK
        string action
        string target_type
        uuid target_id
        text details_json
        timestamptz created_at
    }

    inventory_movements {
        uuid id PK
        uuid business_id FK
        uuid product_id FK
        string movement_type
        numeric_14_3 quantity_delta
        numeric_14_3 quantity_before
        numeric_14_3 quantity_after
        numeric_14_2 unit_cost
        text reason
        text notes
        string reference_type
        uuid reference_id
        string idempotency_key
        uuid performed_by_user_id FK
        timestamptz created_at
    }
```

---

## 2. Entity Descriptions & Constraints

### A. `users`
- Internal profile mapped 1:1 to Supabase Auth (`auth.users.id`) via `auth_user_id` (`UUID UNIQUE NOT NULL`).
- Stores `full_name`, `email`, `phone`, optional `avatar_url`, `is_active`, and UTC timestamps. Never stores passwords or tokens.

### B. `businesses`
- Tenant root entity defaulting to `country = 'Ethiopia'`, `default_currency = 'ETB'`, `timezone = 'Africa/Addis_Ababa'`, and `allow_negative_stock = false`.
- `owner_user_id` references `users.id` with `ON DELETE RESTRICT`.

### C. `business_memberships`
- Joins `users` and `businesses` with `role_id` (`roles.id`), `status` (`active | invited | suspended`), `joined_at`, and `invited_by_user_id`.
- `UniqueConstraint("business_id", "user_id")` prevents duplicate memberships while allowing one user to manage multiple businesses and multiple users to belong to one business.

### D. `roles`, `permissions`, `role_permissions`
- Extensible RBAC tables seeded via migrations (`owner`, `manager`, `inventory_manager`, `cashier`).
- Ownership cannot be modified or suspended through membership management endpoints; new permissions can be seeded without altering schema structure.

### E. `product_categories`
- Scoped by `business_id`, supports optional nested hierarchy via `parent_category_id`.
- Partial unique index `uq_active_category_name_per_business` prevents duplicate case-insensitive active category names within the same business.
- Composite FK `(business_id, parent_category_id) -> product_categories(business_id, id)` and check `parent_category_id <> id` prevent cross-business or self-referential category trees.

### F. `products`
- Scoped by `business_id` with `sku` (case-insensitive unique index per business), optional `barcode`, `unit` (`piece | kg | g | l | ml | box | packet | carton`), exact decimal pricing (`NUMERIC(14, 2)`), `min_stock_threshold` (`NUMERIC(14, 3)`), and `is_archived` soft archival.
- Composite FK `(business_id, category_id) -> product_categories(business_id, id)` enforces at the PostgreSQL level that a product can only reference a category belonging to the same business.

### G. `inventory_movements`
- Immutable append-only ledger (`opening_stock`, `stock_in`, `stock_out`, `adjustment_in`, `adjustment_out`, and reserved future types `sale`, `purchase`, `sale_return`, `purchase_return`, `transfer_in`, `transfer_out`).
- **Quantity Convention**: `quantity_delta` is a signed `NUMERIC(14, 3)` (`<> 0`), positive for stock additions (`opening_stock`, `stock_in`, `adjustment_in`, `purchase`, `sale_return`, `transfer_in`) and negative for stock reductions (`stock_out`, `adjustment_out`, `sale`, `purchase_return`, `transfer_out`).
- Composite FK `(business_id, product_id) -> products(business_id, id)` guarantees tenant consistency; `ON DELETE RESTRICT` blocks deleting products with history; PostgreSQL trigger `trg_inventory_movements_immutable` blocks `UPDATE` and `DELETE`.

### H. `business_invitations` & `audit_logs`
- **`business_invitations`**: Stores SHA-256 `token_hash` (never raw tokens), target `email`, assigned `role_id`, `expires_at`, `status` (`pending | accepted | revoked | expired`), `invited_by_user_id`, and `accepted_by_user_id`.
- **`audit_logs`**: Append-only trail recording `membership.invited`, `membership.invitation_accepted`, `membership.invitation_revoked`, `membership.updated`, `membership.removed`, `business.ownership_transferred`, and `business.archived`.

---

## 3. Stock Calculation & Monetary Handling Strategy

- **Ledger-Synchronized Materialization**: Every stock mutation locks the `products` row (`SELECT ... FOR UPDATE`), validates non-negative stock (unless `businesses.allow_negative_stock = true`), inserts an immutable `inventory_movements` row (`quantity_before`, `quantity_delta`, `quantity_after`), and updates `products.current_stock` atomically within the same transaction.
- **Ledger Reconciliation**: `InventoryService.calculate_stock_from_ledger` computes `COALESCE(SUM(quantity_delta), 0)` directly from `inventory_movements` for audit verification or rebuilding stock balances.
- **Idempotency**: Partial unique index on `(business_id, idempotency_key) WHERE idempotency_key IS NOT NULL` makes retries and future offline sync replays safe.
- **Exact Money**: Monetary values use `NUMERIC(14, 2)` in PostgreSQL, `Decimal` (`ROUND_HALF_UP`) in Python, and string-serialized decimals on the wire—never `float`.

---

## 4. Multi-Tenant Security & Privileged Backend Connections vs RLS

1. **Application-Layer Enforcement (Primary)**: FastAPI verifies the caller's Supabase JWT, resolves `users`, never trusts a client-supplied `user_id`, and checks active `business_memberships` + `role_permissions` for any `business_id` route parameter.
2. **Database-Layer Composite FKs**: Composite FKs on `(business_id, category_id)`, `(business_id, parent_category_id)`, and `(business_id, product_id)` prevent cross-tenant linking even in raw SQL.
3. **PostgreSQL Row Level Security (RLS)**: Migration [0001_initial_schema.py](file:///d:/projects/gashw/BizLedger/backend/alembic/versions/0001_initial_schema.py) enables RLS and creates `public.is_business_member(business_id)` policies tied to `auth.uid()` for Supabase PostgREST / client-JWT sessions.
4. **Privileged Backend Connection Note**: When FastAPI connects through the Supabase Session Pooler as the privileged `postgres` owner role, PostgreSQL bypasses RLS for that connection. Therefore, **all tenant isolation in FastAPI routes and future AI tool services must always pass through `require_business_permission`**, and direct unauthenticated or client-role PostgREST exposure remains protected by RLS.

---

## 5. Future Expansion Plan (Post-Phase 1)

| Future Domain | Planned Tables | Integration Hook in Current Schema |
| :--- | :--- | :--- |
| **Branches** | `branches` | Add nullable `branch_id` FK to `business_memberships` and `inventory_movements`. |
| **Sales & Purchasing** | `customers`, `suppliers`, `sales`, `sale_items`, `purchases`, `purchase_items` | Scope by `business_id`; commit stock deductions/additions via `inventory_movements` (`reference_type`, `reference_id`). |
| **Finance & Debts** | `financial_accounts`, `income_records`, `expenses`, `payments`, `customer_debts`, `supplier_debts` | Scope by `business_id`; `NUMERIC(14, 2)` currency amounts aligned to `businesses.default_currency`. |
| **SMS & AI Agents** | `sms_messages`, `sms_transaction_matches`, `ai_conversations`, `ai_action_proposals`, `ai_execution_history`, `audit_logs`, `notifications` | Scope by `business_id` and `user_id`; reuse `InventoryService` / `ProductService` with `idempotency_key` and human confirmation state. |

---

## 6. Windows PowerShell Migration Commands

```powershell
Set-Location d:\projects\gashw\BizLedger\backend

# Apply all migrations up to latest revision
.\.venv\Scripts\alembic.exe upgrade head

# Inspect current revision
.\.venv\Scripts\alembic.exe current

# Roll back one revision (if needed)
.\.venv\Scripts\alembic.exe downgrade -1
```

---

## 7. Phase 2 & Phase 3 Implemented Schema Extension (`0006` – `0008`)

Phase 2 added `customers`, `suppliers`, `sales`, `sale_items`, `sale_payments`, `purchases`, `purchase_items`, and `purchase_payments`.
Phase 3 (`0007_costing_and_accounting`, `0008_finance_operations`) added Weighted Average Costing (`products.weighted_avg_cost`, `sale_items.unit_cost_snapshot`, `sale_items.cogs_amount`), `sales.due_date`, `purchases.due_date`, payment account linking (`financial_account_id`), double-entry accounting, and operational finance tables with composite tenant FKs and PostgreSQL RLS policies.

```mermaid
erDiagram
    businesses ||--o{ chart_of_accounts : defines
    businesses ||--o{ financial_periods : controls
    businesses ||--o{ journal_entries : records
    journal_entries ||--|{ journal_entry_lines : contains
    chart_of_accounts ||--o{ journal_entry_lines : debits_credits
    businesses ||--o{ financial_accounts : owns
    chart_of_accounts ||--o{ financial_accounts : backed_by
    financial_accounts ||--o{ account_transfers : transfers
    businesses ||--o{ income_categories : classifies
    income_categories ||--o{ income_records : categorizes
    businesses ||--o{ expense_categories : classifies
    expense_categories ||--o{ expense_records : categorizes
    expense_records ||--o{ expense_payments : paid_by
    businesses ||--o{ financial_adjustments : audits
```

---

## 8. Phase 5 AI Assistant Schema Extension (`0009_ai_assistant`)

Phase 5 added `ai_conversations`, `ai_messages`, and `ai_usage_logs` with `(business_id, user_id)` privacy isolation, composite `(business_id, conversation_id)` foreign key, cascade message cleanup, `SET NULL` telemetry preservation, and PostgreSQL RLS policies.

```mermaid
erDiagram
    businesses ||--o{ ai_conversations : scopes
    users ||--o{ ai_conversations : owns
    ai_conversations ||--o{ ai_messages : contains
    businesses ||--o{ ai_usage_logs : tracks
    users ||--o{ ai_usage_logs : incurs
    ai_conversations ||--o{ ai_usage_logs : links
```


