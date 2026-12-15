# AI Assistant Architecture

## Separation of Responsibilities

```
Flutter App (UI Only)
   │  Bearer JWT + Conversation/Message HTTP Calls
   ▼
FastAPI Routes (/businesses/{business_id}/ai/* & /ai/*)
   │  get_current_user + require_permission("ai:read" | "ai:use")
   ▼
AIOrchestrator (backend/app/ai/orchestrator.py)
   ├── AISecurityGuards (length, secret scrubbing, prompt-injection detection)
   ├── AIUsageService (rate limit, daily token cap, read-only TTL cache, AIUsageLog)
   ├── AIContextService (bounded recent N turns + compact summary)
   ├── AIProvider (Gemini | OpenAI-compatible | Mock deterministic)
   └── AI_TOOL_REGISTRY (26 read-only Pydantic + RBAC-enforced tools -> Phase 1-4 Services)
```

## Accounting & Analytical Discipline
- System prompt rules and deterministic tool responses strictly distinguish:
  - **Net Sales Revenue** vs **Gross/Net Profit**
  - **Accrual Profit & Loss** vs **Cash Flow**
  - **Customer Debt Repayments** vs **New Sales Revenue**
  - **Inventory Purchases** vs **Operating Expenses**
- Missing or zero-cost items raise `has_complete_cost_data = false` so the assistant reports calculation limitations transparently.
- **No AI logic or secrets reside in Flutter**.
