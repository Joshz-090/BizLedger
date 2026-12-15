# BizLedger — Phase 2: Sales, Purchases, Customers & Suppliers

## Overview

Phase 2 extends the Phase 1 foundation (authentication, multi-business tenants, RBAC, catalog, and ledger-based inventory) with:

1. **Customer Management** (`customers`) — Individual and organization customers, business-scoped active phone uniqueness, sales & payment history, and receivable balances.
2. **Supplier Management** (`suppliers`) — Supplier directory with contact/TIN details, purchase & payment history, and payable balances.
3. **Sales Management** (`sales`, `sale_items`, `sale_payments`) — Walk-in or customer sales, configurable tax rates and discounts, authoritative backend `Decimal` total calculation, sequential business-scoped invoice numbers (`INV-00001`), Draft/Completed/Cancelled lifecycle, and invoice receipts.
4. **Purchase Management** (`purchases`, `purchase_items`, `purchase_payments`) — Supplier purchase orders (`PUR-00001`), Draft/Ordered/Received/Cancelled lifecycle, supplier payables, and explicit separation of inventory purchases from operating expenses.
5. **Atomic Inventory & Payment Integration** — Completed sales atomically deduct stock (`sale` movement), received purchases atomically add stock (`purchase` movement), and cancellations record compensating `sale_return` / `purchase_return` movements while marking posted payments `reversed`.

## Multi-Tenant & Financial Guarantees

- Every table enforces `business_id` foreign keys and composite `(business_id, target_id)` FKs so cross-business product/customer/supplier linking is rejected at the database level as well as in services.
- PostgreSQL Row Level Security (`public.is_business_member(business_id)`) is enabled on all 8 Phase 2 tables in Alembic migrations `0004_customers_suppliers`, `0005_sales`, and `0006_purchases`.
- Monetary values use `NUMERIC(14, 2)` and quantities use `NUMERIC(14, 3)` in PostgreSQL, Python `Decimal`, and Dart `package:decimal`.
- Idempotency keys protect sale creation, purchase creation, sale payments, and purchase payments against duplicate submission.
