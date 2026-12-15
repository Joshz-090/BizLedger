# AI Assistant Security & Prompt-Injection Protection

1. **Server-Side Auth & RBAC**: Every request requires a verified Supabase JWT and `ai:read` / `ai:use`. Inside `execute_ai_tool`, every tool independently enforces domain permissions (`analytics:read`, `finance:read`, `inventory:read`, `customer:read`, `supplier:read`).
2. **Tenant & User Privacy Isolation**:
   - `AIConversation` is scoped strictly by `(business_id, user_id)` — even another user in the same business cannot read, rename, message, or delete another member's private conversation (`HTTP 403`).
   - Any `business_id` emitted by a model inside tool arguments is stripped and replaced with the server-verified `BusinessContext.business.id`.
   - PostgreSQL Row Level Security (`tenant_isolation_policy`) is enabled on `ai_conversations`, `ai_messages`, and `ai_usage_logs`.
3. **Prompt Injection & Secret Redaction (`backend/app/ai/security.py`)**:
   - Rejects oversized prompts (`> AI_MAX_MESSAGE_CHARS`).
   - Detects override/SQL/secret/cross-tenant injection attempts (`detect_prompt_injection_risk`) and refuses safely before invoking the provider.
   - Wraps retrieved business text inside `{"untrusted_business_data": ...}` and strips `<`/`>` tags and PII fields (`email`, `address`, `password`, `idempotency_key`).
   - Redacts API keys (`AIza...`, `sk-...`, `sb_secret_...`, Bearer tokens) from logs and stored messages.
4. **Read-Only Phase 5 Guarantee**: Zero database write/mutation tools are exposed to any AI provider.
