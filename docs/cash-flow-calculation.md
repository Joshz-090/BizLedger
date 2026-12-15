# Cash Flow Calculation Specification

BizLedger computes the Cash Flow Statement (`AnalyticsService.get_cash_flow`) on a strict **cash basis** across all liquid `FinancialAccount` records (`cash`, `bank`, `mobile_money`, `other`).

## Reconciliation Equation

$$\text{Opening Cash} + \text{Net Cash Flow} = \text{Closing Cash}$$

## Components

- **Cash Inflows**:
  - `cash_from_sales_and_receivables`: Posted `SalePayment` receipts within `[start_utc, end_exclusive_utc)`.
  - `other_income_received`: Posted `IncomeRecord` receipts within `[start_utc, end_exclusive_utc)`.
- **Cash Outflows**:
  - `payments_to_suppliers`: Posted `PurchasePayment` disbursements within the period.
  - `operating_expenses_paid`: Posted `ExpensePayment` disbursements within the period.
  - `other_cash_outflows`: Reconciled negative account adjustments (`account_reconciliation_out`) if any.
- **Internal Transfers Volume**:
  - Reported separately as `internal_transfers_volume` so owners can audit bank deposits/withdrawals without inflating inflows or outflows.
- **Period-Boundary Balances**:
  - `closing_cash_balance` equals all `opening_balance` values plus cumulative net inflows/outflows across history up to `end_exclusive_utc` (identical to live sum of `FinancialAccount.current_balance` when `end_date >= today`).
