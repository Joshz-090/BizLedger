# Payment Workflow (Sales & Purchases)

## Supported Methods & Statuses

- Methods: `cash`, `bank_transfer`, `mobile_money`, `other`.
- Document `payment_status`: `unpaid`, `partial`, `paid`, `void`.
- Payment record `status`: `posted`, `reversed` (append-only audit history; negative payments are forbidden at both Pydantic and PostgreSQL `CHECK (amount > 0)` levels).

## Protections

- **Overpayment Prevention**: Payment amount must satisfy `0 < amount <= outstanding_amount`.
- **Idempotency**: Partial unique index `uq_*_payments_business_idempotency` on `(business_id, idempotency_key)` prevents double-charging when mobile retries occur; retrying the same key on the same document returns the existing payment idempotently.
- **Row Locking**: Recording payments locks the parent `Sale` or `Purchase` row (`SELECT ... FOR UPDATE`) before recomputing `amount_paid`, `outstanding_amount`, and `payment_status`.
- **Audit Logging**: Every posted payment and transaction cancellation writes an `AuditLog` entry with actor user ID and JSON details.
- **Phase 3 Debt Integration**: `outstanding_amount` on completed sales and ordered/received purchases aggregates directly into customer receivable and supplier payable balances; repayments reduce receivables/payables without inflating sales revenue or purchase totals.
