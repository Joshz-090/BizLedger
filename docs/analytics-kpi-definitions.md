# Analytics KPI Definitions

All analytics date presets (`today`, `yesterday`, `this_week`, `last_week`, `this_month`, `last_month`, `this_year`, `custom`) resolve in the business's configured `timezone` (`Africa/Addis_Ababa` by default) and convert to half-open `[start_utc, end_exclusive_utc)` intervals.

| KPI | Definition | Division-by-Zero Guard |
| --- | --- | --- |
| **Net Sales Revenue** | Completed sales `subtotal - discount_amount` (excluding tax) | Defaults to `0.00` |
| **Gross Profit Margin (%)** | `(Gross Profit / Net Sales Revenue) * 100` | Returns `null` when `Net Sales Revenue == 0` |
| **Net Profit Margin (%)** | `(Net Profit / Net Sales Revenue) * 100` | Returns `null` when `Net Sales Revenue == 0` |
| **Average Transaction Value** | `Net Sales Revenue / Sales Count` | Returns `0.00` when `Sales Count == 0` |
| **Period Growth (%)** | `((Current - Previous) / Previous) * 100` | Returns `null` when `Previous <= 0` |
| **Inventory Valuation (WAC)** | `SUM(Product.current_stock * Product.weighted_avg_cost)` | Only active products |
| **Inventory Turnover Ratio** | `Period COGS / Current WAC Inventory Value` | Returns `null` when inventory value is `0` |
| **Receivables Collection Rate (%)** | `(Customer Sales Collected / Total Customer Sales) * 100` | Returns `null` when `Total Customer Sales == 0` |
