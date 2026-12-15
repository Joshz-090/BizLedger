# Purchase Workflow

## Accounting Separation

Inventory purchases are **not** operating expenses. Receiving inventory increases stock asset quantities via `InventoryService.record_stock_in(..., movement_type="purchase", unit_cost=item.unit_cost)` and creates supplier payable balance if unpaid/partially paid. Paying an existing payable reduces `outstanding_amount` without creating a duplicate purchase or expense.

## Lifecycle States

- `draft`: Saved purchase requisition; **does not change inventory** and cannot receive payments.
- `ordered`: Purchase placed with supplier; allows advance payments (`partial` / `paid`), **does not add inventory** yet.
- `received`: Goods received into stock; atomically records `purchase` `inventory_movements` for every item ordered deterministically by `product_id`.
- `cancelled`: Permitted with mandatory `reason` (`purchase:cancel` permission). If previously `received`, records `purchase_return` `inventory_movements` (subject to sufficient available stock) and marks `posted` `purchase_payments` as `reversed`.
