# Phase 7 REST API Reference (`/api/v1`)

## SMS Transaction Intelligence (`sms:read`, `sms:process`, `sms:confirm`)
- `GET /businesses/{business_id}/sms-intelligence/sources` — List consent & privacy settings per input channel.
- `PATCH /businesses/{business_id}/sms-intelligence/sources/{source_type}` — Grant/revoke consent, toggle OTP filter, update retention days.
- `POST /businesses/{business_id}/sms-intelligence/messages` — Submit user-pasted/shared message for extraction & duplicate matching.
- `GET /businesses/{business_id}/sms-intelligence/candidates` — List candidates (`pending`, `confirmed`, `duplicate`, `rejected`, `ignored_otp`).
- `GET /businesses/{business_id}/sms-intelligence/candidates/{candidate_id}` — Candidate detail with extraction & match suggestions.
- `POST /businesses/{business_id}/sms-intelligence/candidates/{candidate_id}/confirm` — Confirm & atomically post (`sale_payment`, `purchase_payment`, `bank_transfer`, `expense`, `income`, optional separate fee).
- `POST /businesses/{business_id}/sms-intelligence/candidates/{candidate_id}/reject` — Reject candidate with reason.
- `DELETE /businesses/{business_id}/sms-intelligence/candidates/expired` — Purge expired unconfirmed candidates.

## Smart Integrations (`integrations:read`, `integrations:manage`)
- `GET /integrations/providers` — List provider catalog with sandbox/live capabilities & limitations.
- `GET /businesses/{business_id}/integrations` — List configured integrations (masked secrets only).
- `PUT /businesses/{business_id}/integrations/{provider_code}` — Configure & encrypt provider credentials.
- `POST /businesses/{business_id}/integrations/{provider_code}/test` — Validate configuration or sandbox status.
- `POST /businesses/{business_id}/integrations/{provider_code}/webhook` — Verify `X-BizLedger-Signature` (HMAC-SHA256), deduplicate `external_event_id`, queue transaction events for review.
- `POST /businesses/{business_id}/integrations/csv/import` — Parse CSV statement rows into SMS review candidates.
- `GET /businesses/{business_id}/integrations/csv/export` — Export sales & purchase summary CSV.
- `GET /businesses/{business_id}/integrations/logs` — Integration sync & import/export telemetry.
