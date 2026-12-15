# BizLedger Phase 5 — AI Business Assistant

Phase 5 introduces a **provider-independent, read-only AI Business Assistant** grounded directly in BizLedger's verified Phase 1–4 services (`AnalyticsService`, `FinanceService`, `InventoryService`, `SaleService`, `PurchaseService`).

## Key Capabilities

1. **Conversational Business Intelligence**: Owners, managers, accountants, and inventory managers (scoped strictly to permitted tools) ask natural-language questions in context of their selected active business (`ETB`, `Africa/Addis_Ababa`).
2. **Evidence-Based Insights & Recommendations (`/ai/insights`)**: Surfaces low-stock/out-of-stock warnings, incomplete cost flags, revenue contraction, expense spikes, slow-moving inventory, and overdue receivables/payables with finding, supporting numbers, business impact, next step, and limitations.
3. **Permission-Aware Suggested Questions (`/ai/suggestions`)**: Starter prompts tailored to the caller's RBAC permissions.
4. **Private Persistent Conversations**: Full conversation history, rename, delete, copy responses, retry failed requests without losing prompts, and usage dashboard.
5. **Phase 6 Agentic Readiness**: Tool calling, structured payload storage (`structured_data_json`), idempotent service architecture, and strict read-only separation prepare cleanly for Phase 6 confirmation-gated draft creation (`Sale`, `Purchase`, `Expense`) without rewriting Phase 5.
