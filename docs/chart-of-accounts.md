# Chart of Accounts (CoA)

Each business automatically receives the standard BizLedger Chart of Accounts upon creation (`AccountingService.ensure_business_defaults`), while authorized users (`accounting:manage`) can add custom accounts. Accounts referenced by posted journal lines cannot be deleted.

| Code | Account Name | Type | Normal Balance | Purpose |
| --- | --- | --- | --- | --- |
| `1000` | Cash on Hand | `asset` | `debit` | Physical cash drawer (`FinancialAccount` cash default) |
| `1010` | Bank Account | `asset` | `debit` | Primary bank account (`FinancialAccount` bank default) |
| `1020` | Mobile Money | `asset` | `debit` | Mobile wallet e.g. Telebirr (`FinancialAccount` mobile_money default) |
| `1100` | Accounts Receivable | `asset` | `debit` | Amounts owed by customers on credit sales |
| `1200` | Inventory | `asset` | `debit` | Valuation of stock on hand (Weighted Average Cost) |
| `2000` | Accounts Payable | `liability` | `credit` | Amounts owed to suppliers for received purchases |
| `2100` | Tax Payable | `liability` | `credit` | Sales tax / VAT collected pending remittance |
| `2200` | Accrued Expenses Payable | `liability` | `credit` | Unpaid operating expense bills |
| `3000` | Owner Capital | `equity` | `credit` | Owner capital injections & opening account balances |
| `3100` | Retained Earnings | `equity` | `credit` | Cumulative net profits retained |
| `4000` | Sales Revenue | `revenue` | `credit` | Product sales net of discounts & sales tax |
| `4100` | Other Operating Revenue | `revenue` | `credit` | Non-sale business income |
| `5000` | Cost of Goods Sold | `cogs` | `debit` | Cost of inventory sold (`SaleItem.cogs_amount`) |
| `6000` | Rent Expense | `expense` | `debit` | Shop, office, warehouse rent |
| `6100` | Salaries & Wages | `expense` | `debit` | Staff compensation |
| `6200` | Utilities | `expense` | `debit` | Electricity, water, internet |
| `6300` | Transportation & Delivery | `expense` | `debit` | Freight, fuel, local transport |
| `6400` | Marketing & Advertising | `expense` | `debit` | Promotions & ads |
| `6500` | Maintenance & Supplies | `expense` | `debit` | Repairs & office supplies |
| `6600` | Taxes & Licenses | `expense` | `debit` | Business fees & municipal licenses |
| `6900` | Other Operating Expenses | `expense` | `debit` | Miscellaneous operating costs |
