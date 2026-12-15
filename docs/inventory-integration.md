# Inventory Integration (Phase 2)

## Ledger Consistency Rules

1. Stock levels on `products.current_stock` are never edited directly by sales or purchases; all changes pass through `InventoryService.record_stock_in` / `InventoryService.record_stock_out`.
2. Each line item movement carries `reference_type`, `reference_id`, and a deterministic `idempotency_key` (`sale:{sale_id}:item:{item_id}`, `sale_cancel:{sale_id}:item:{item_id}`, `purchase:{purchase_id}:item:{item_id}`, `purchase_cancel:{purchase_id}:item:{item_id}`).
3. Before updating stock across multi-item invoices, items are sorted by `product_id` so concurrent transactions acquire `SELECT ... FOR UPDATE` product locks in deterministic order, preventing deadlocks.
4. Negative stock on sales is blocked (`InsufficientStockError`, HTTP 422) unless `business.allow_negative_stock` is explicitly enabled.
5. All movements, status updates, and payments commit inside a single SQLAlchemy transaction; any failure rolls back cleanly without partial updates.
