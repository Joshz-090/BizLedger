# Double-Entry Accounting Architecture

BizLedger uses a balanced double-entry accounting engine (`AccountingService`) integrated atomically inside transactional workflows (`SaleService`, `PurchaseService`, `FinanceService`).

## Core Rules

1. **Balanced Journals**: Every posted `JournalEntry` requires `len(lines) >= 2`, `total_debit == total_credit > 0`, and each `JournalEntryLine` must be strictly debit or strictly credit (`debit > 0 XOR credit > 0`).
2. **Immutable History & Reversals**: Posted entries cannot be edited or deleted. Cancelling a sale/purchase or reversing a manual entry posts a compensating reversal `JournalEntry` (`reversed_entry_id`) swapping debits and credits.
3. **Idempotent System Posting**: System journals carry `(business_id, source_type, source_id, source_event)` uniqueness (`uq_je_source_event`) so retries never post duplicate ledger entries.
4. **Financial Period Controls**: `financial_periods` support `open`, `closed`, and `locked` states. Posting or reversing entries dated inside a `closed` or `locked` period is rejected (`HTTP 409 Conflict`).
5. **Source-to-Journal Mappings**:
   - **Sale Completed**: Debit `1100 Accounts Receivable` (`grand_total`), Credit `4000 Sales Revenue` (`net_revenue`), Credit `2100 Tax Payable` (`tax_amount` if > 0); plus Debit `5000 Cost of Goods Sold` / Credit `1200 Inventory` (`cogs_total` if > 0).
   - **Sale Payment**: Debit Cash/Bank/Mobile Money Account, Credit `1100 Accounts Receivable`.
   - **Purchase Received**: Debit `1200 Inventory`, Credit `2000 Accounts Payable`.
   - **Purchase Payment**: Debit `2000 Accounts Payable`, Credit Cash/Bank/Mobile Money Account.
   - **Operating Expense (Posted)**: Debit Expense Category CoA (`6000`-`6999`), Credit Cash/Bank (if paid) or `2200 Accrued Expenses Payable` (if unpaid); subsequent `ExpensePayment` debits `2200` and credits Cash/Bank.
   - **Other Income (Posted)**: Debit Cash/Bank Account, Credit `4100 Other Operating Revenue`.
   - **Internal Transfer**: Debit Destination Account, Credit Source Account.
