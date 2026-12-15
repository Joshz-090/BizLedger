# Sales Workflow

## Lifecycle States

- `draft`: Editable invoice; **does not deduct inventory** and cannot accept payments.
- `completed`: Finalized invoice; atomically deducts product stock via `InventoryService.record_stock_out(..., movement_type="sale")` under row locks ordered by `product_id`.
- `cancelled`: Reversal state (`sale:cancel` permission required). If previously `completed`, atomically creates compensating `sale_return` movements to restore stock, marks all `posted` `sale_payments` as `reversed`, sets `payment_status = "void"`, and zeroes `amount_paid` / `outstanding_amount`.

## Authoritative Calculation

Client-submitted totals are never trusted. `SaleService._build_computed_items_and_totals` recalculates on the backend:

1. `line_subtotal = round_half_up(quantity * unit_price)`
2. `taxable_line = line_subtotal - line_discount`
3. `line_tax = round_half_up(taxable_line * (line_tax_rate / 100))`
4. `subtotal = sum(line_subtotal)`
5. `total_discount = sum(line_discount) + order_discount`
6. `tax_amount = sum(line_tax) + round_half_up((subtotal - total_discount) * (order_tax_rate / 100))`
7. `grand_total = subtotal - total_discount + tax_amount`
