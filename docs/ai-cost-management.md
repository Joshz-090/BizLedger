# AI Cost Management & Performance Controls

1. **Per-User Rate Limiting**: Sliding 60-second window (`AI_USER_RATE_LIMIT_PER_MINUTE`, default `20 req/min`) keyed by `(business_id, user_id)`.
2. **Per-Business Daily Token Cap**: Enforced against persisted `ai_usage_logs` (`AI_DAILY_TOKEN_LIMIT_PER_BUSINESS`, default `100,000 tokens/day`). Exceeded limits return `HTTP 429 AI_RATE_LIMITED`.
3. **Bounded Context Window**: `AIContextService.load_context_window` loads only the most recent `AI_CONTEXT_WINDOW_MESSAGES` (default `12`) non-error turns plus a compact rolling topic summary (`AIConversation.summary`) rather than replaying full histories.
4. **Scoped Read-Only Tool Cache**: Safe tool results are cached for `AI_CACHE_TTL_SECONDS` (default `60s`) keyed strictly by `(business_id, user_id, role_code, tool_name, sha256(args))` so cache entries never cross tenants or permission boundaries.
5. **Usage Telemetry & Cost Visibility**: Every attempt (`success`, `rate_limited`, `provider_error`, `validation_error`) is logged to `ai_usage_logs` and summarized via `GET /api/v1/businesses/{business_id}/ai/usage`.
