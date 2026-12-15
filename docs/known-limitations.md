# BizLedger Known Limitations & Operational Caveats

1. **External Payment/Bank Settlement Provider Live APIs**:
   - Ethiopian mobile-money & bank integrations (Telebirr, CBE, Amole, Awash, Chapa, COOP) operate via sandbox/config verification, HMAC-SHA256 webhooks, deterministic SMS candidate extraction, and CSV statement import/export. Real-time settlement calls require merchant onboarding keys from each provider.
2. **External Email (SMTP) & Push (FCM) Transports**:
   - `notification_preferences` persists per-user, per-category `in_app_enabled`, `email_enabled`, and `push_enabled` preferences, and in-app alerts + background scanning are fully operational. Outbound SMTP email dispatch and Firebase Cloud Messaging push delivery require external SMTP/FCM credentials not included in this repository.
3. **Offline Scope Boundaries**:
   - Offline SQLite support caches `products`, `categories`, `customers`, `suppliers`, `expense_categories`, and `financial_accounts` locally, and supports queuing offline `sale_create`, `customer_create`, and `expense_create` drafts/operations with idempotency keys, FIFO sync replay, and conflict preservation. Multi-table server workflows (journal entries, debt settlements, inventory transfers, purchase receipts) require connectivity to prevent financial divergence.
4. **Android Release Keystore Signing**:
   - `mobile/android/app/build.gradle.kts` currently uses the debug signing config for `buildTypes.release` so CI/local test builds work without storing private keystores in Git. Production store/enterprise distribution requires creating a release JKS keystore and `key.properties`.
5. **In-Memory Rate Limiter & Runtime Metrics Scope**:
   - `security_middleware.py` rate-limit windows and `monitoring.py` HTTP counters run per backend worker process; multi-worker production clusters should front FastAPI with a shared Redis rate limiter or reverse-proxy (Nginx/Cloudflare/Render LB) rate controls.
