# Read-Only Business Intelligence Tools

All 26 tools in `backend/app/ai/tools/registry.py` are strictly **read-only** in Phase 5. Every invocation validates a Pydantic input schema, checks the caller's RBAC permissions on `BusinessContext`, discards any model-supplied `business_id`, and sanitizes output strings.

| Category | Tools | Required Permissions |
| :--- | :--- | :--- |
| **Sales** | `get_sales_summary`, `get_sales_by_period`, `get_top_selling_products`, `get_sales_by_category`, `compare_sales_periods` | `analytics:read` |
| **Sales (Customer)** | `get_sales_by_customer` | `analytics:read`, `customer:read` |
| **Financials** | `get_revenue_summary`, `get_expense_summary`, `get_profit_and_loss`, `get_cash_flow` | `analytics:read` |
| **Cash & Bank** | `get_financial_account_balances` | `finance:read` |
| **Debts (AR/AP)** | `get_customer_receivables`, `get_customer_debt_details`, `get_supplier_payables`, `get_supplier_debt_details`, `get_overdue_balances` | `finance:read` (+ `customer:read` / `supplier:read`) |
| **Inventory** | `get_inventory_summary`, `get_low_stock_products`, `get_out_of_stock_products`, `get_product_stock_history` | `inventory:read` |
| **Valuation & Analysis** | `get_inventory_valuation`, `compare_business_periods`, `identify_sales_trends`, `analyze_expense_trends`, `analyze_product_performance`, `identify_business_anomalies` | `analytics:read` |
