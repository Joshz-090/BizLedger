# AI Conversation Management

## Database Entities (`0009_ai_assistant`)
- **`ai_conversations`**: `(id, business_id, user_id, title, status, summary, last_message_at, created_at, updated_at)` with unique `(business_id, id)` for composite tenant foreign keys.
- **`ai_messages`**: `(id, business_id, conversation_id, role, content, message_type, provider, model, referenced_tools_json, structured_data_json, prompt_tokens, completion_tokens, total_tokens, latency_ms, created_at)` cascading cleanly on conversation delete (`ON DELETE CASCADE`).
- **`ai_usage_logs`**: Immutable request/token/cost telemetry (`ON DELETE SET NULL` when a conversation is deleted so daily token caps remain tamper-proof).

## Lifecycle Guarantees
- User prompts are persisted before invoking the provider so provider failures never discard the user's question and retries work safely in Flutter.
- Auto-titles conversations from the first user prompt (`New Business Chat` -> truncated prompt snippet) and supports renaming and deletion.
- Switching active business in Flutter resets active conversation caches cleanly via `activeBusinessProvider`.
