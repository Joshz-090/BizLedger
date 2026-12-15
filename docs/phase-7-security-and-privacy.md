# Phase 7 Security & Privacy Controls

1. **Google Play & iOS Platform Compliance**: No background `READ_SMS` / `RECEIVE_SMS` permission is requested in `AndroidManifest.xml`; iOS and Android both operate cleanly via explicit copy/paste, share-sheet text, CSV import, and verified provider webhooks.
2. **Explicit Opt-In Consent**: `SmsProcessingSource.consent_granted` defaults to `false`; submitting messages before granting consent returns `HTTP 422`.
3. **Data Minimization & OTP Protection**: OTP/verification messages are discarded locally before storing numeric codes; long account numbers in previews are masked (`1000****4321`).
4. **Encrypted Integration Secrets**: Secrets saved in `BusinessIntegration.encrypted_config_json` use Fernet encryption (`cryptography`) and are never returned in API responses (`masked_config_summary` only).
5. **Webhook Integrity**: Inbound webhooks verify `X-BizLedger-Signature` with constant-time `hmac.compare_digest` and enforce unique `(business_id, provider_code, external_event_id)`.
6. **Tenant Isolation & RBAC**: All 7 business-scoped Phase 7 tables enforce composite tenant foreign keys, PostgreSQL RLS, and granular `sms:*` / `integrations:*` permissions.
