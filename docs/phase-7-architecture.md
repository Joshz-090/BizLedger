# Phase 7 Architecture — SMS Intelligence & Smart Integrations

## 1. SMS Intelligence Pipeline
1. **Consent Gate (`sms_processing_sources`)**: No message is processed unless explicit user consent is granted on the channel (`manual_paste`, `share_sheet`, `csv_import`, `provider_webhook`, `android_sms_limited`).
2. **Privacy & OTP Filter (`sms_parser.py`)**: OTP and verification codes are dropped locally (`status = ignored_otp`, raw digits never persisted). Long numeric sequences are masked in `sanitized_preview`.
3. **Deterministic Extraction**: Recognizes Telebirr, CBE/CBE Birr, Abyssinia, Dashen/Amole, Awash, COOP, Chapa, and M-Pesa Ethiopia; extracts `Decimal` amount, separate fee amount, currency, masked account hint, transaction reference, and counterparty. Uncertain fields stay `null` rather than being invented.
4. **Duplicate Detection & Matching (`SmsIntelligenceService`)**: Checks exact `message_hash`, `transaction_reference` across candidates and posted `SalePayment` / `PurchasePayment` / `AccountTransfer` / `IncomeRecord` / `ExpenseRecord`, plus 48-hour same-amount/direction heuristic warnings, and ranks open invoices/orders/accounts.
5. **Confirmation-Gated Financial Posting**: Nothing posts automatically. Confirming requires `sms:confirm` + target domain permission and delegates atomically via `idempotency_key=f"sms:{cand.id}"` to `SaleService.record_payment`, `PurchaseService.record_payment`, `FinanceService.transfer_funds`, `FinanceService.create_expense`, or `FinanceService.create_income_record`.

## 2. Smart Integrations Layer
- Isolated `IntegrationProviderAdapter` adapters (`telebirr`, `cbe`, `chapa`, `amole`, `csv_export`, `email_notify`, `push_notify`).
- Per-business secrets encrypted at rest with Fernet (`INTEGRATION_ENCRYPTION_KEY` / `APP_SECRET_KEY`), webhook HMAC-SHA256 verification, idempotent `integration_events`, and CSV statement import/export.
