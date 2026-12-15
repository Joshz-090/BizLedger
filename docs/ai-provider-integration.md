# AI Provider Integration & Configuration

BizLedger uses a provider-independent interface (`AIProvider` in `backend/app/ai/providers/base.py`) implemented over standard REST (`httpx`), keeping all API keys exclusively in backend environment variables.

## Supported Providers (`AI_PROVIDER`)

| Provider | Value | Default Model | Transport & Features |
| :--- | :--- | :--- | :--- |
| **Google Gemini** | `gemini` | `gemini-2.5-flash` | Gemini REST `generateContent` / `streamGenerateContent?alt=sse`, `functionDeclarations`, `usageMetadata` |
| **OpenAI / Compatible** | `openai` | `gpt-4o-mini` | `/v1/chat/completions` (customizable via `AI_BASE_URL`), `tools`, `stream=True` SSE, `usage` |
| **Deterministic Mock** | `mock` | `bizledger-deterministic-v1` | Zero-key offline/test adapter executing real read-only tools deterministically |
| **Disabled** | `disabled` | — | Cleanly returns `503 AI_UNAVAILABLE` without affecting core ERP modules |

## Environment Variables (`backend/.env`)

```dotenv
AI_PROVIDER=gemini
AI_MODEL=gemini-2.5-flash
AI_API_KEY=
AI_BASE_URL=
AI_MAX_TOKENS=1200
AI_TEMPERATURE=0.2
AI_TIMEOUT_SECONDS=25.0
AI_MAX_RETRIES=2
AI_MAX_MESSAGE_CHARS=2000
AI_CONTEXT_WINDOW_MESSAGES=12
AI_USER_RATE_LIMIT_PER_MINUTE=20
AI_DAILY_TOKEN_LIMIT_PER_BUSINESS=100000
AI_CACHE_TTL_SECONDS=60
```

## Failure Resilience
- Missing/invalid provider key -> `503 AI_AUTH_FAILED`
- Upstream `429` or internal quota exceeded -> `429 AI_RATE_LIMITED`
- Upstream timeout -> `504 AI_TIMEOUT`
- Malformed JSON/tool payload -> `502 AI_MALFORMED_RESPONSE`
- User messages are saved before calling the provider so retries never lose input.
