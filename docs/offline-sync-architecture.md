# BizLedger Offline & Synchronization Architecture

## 1. Design Principles
1. **Honest Offline Capability**: Mobile caches active snapshots (`products`, `categories`, `customers`, `suppliers`, `expense_categories`, `financial_accounts`) locally and supports creating/queuing offline sales, customers, and operating expenses with explicit local states (`local_draft`, `pending_sync`, `synced`, `failed`, `conflict`).
2. **Server Authority on Financials & Stock**: Local totals shown while offline are explicitly labeled as estimates (`Est.`). Upon sync, the FastAPI backend recalculates prices, taxes, totals, accounting journal entries, and `SELECT ... FOR UPDATE` inventory stock checks.
3. **Never Silently Overwrite Conflicts**: If the server rejects a queued sale (`400`, `409`, `422` — e.g. insufficient stock or archived product), the local operation transitions to `OfflineSyncStatus.conflict`, preserves the user's draft payload untouched, surfaces the exact server reason, and reports a best-effort `sync_failure` notification.
4. **Idempotent Replay**: Each queued offline sale is assigned a client-generated UUIDv4 `idempotencyKey` (`offline-sale-<uuid>`). Network retries cannot double-create sales or double-deduct stock.

## 2. Local Persistence (`mobile/lib/core/offline/offline_store.dart`)
- **Android / iOS**: `SqfliteOfflineStore` (`bizledger_offline.db` SQLite database) with two tables:
  - `offline_snapshots (business_id, cache_key, payload_json, synced_at)`
  - `offline_operations (id, business_id, operation_type, title, payload_json, idempotency_key, status, error_message, server_record_id, retry_count, created_at, updated_at)`
- **Desktop / Widget Tests**: `InMemoryOfflineStore` automatically selected when `!Platform.isAndroid && !Platform.isIOS` so headless tests require no native SQLite binaries.
- All records are partitioned by `business_id` so switching businesses never leaks drafts or cached products across tenants.

## 3. Sync State Machine

```mermaid
stateDiagram-v2
    [*] --> local_draft : Save Draft Offline
    [*] --> pending_sync : Queue Sale Offline
    local_draft --> pending_sync : Queue for Sync
    pending_sync --> synced : HTTP 2xx (server_record_id saved)
    pending_sync --> failed : Network / 5xx / 429 / 401
    pending_sync --> conflict : HTTP 400 / 409 / 422
    failed --> pending_sync : Retry Sync
    conflict --> pending_sync : Retry Sync
    conflict --> local_draft : Keep as Draft
    failed --> local_draft : Keep as Draft
```

## 4. Queue Replay Order
`OfflineSyncController.syncPendingOperations()` filters `pendingSync` items and replays them in **FIFO chronological order (`createdAt` ascending)**, dispatching each `operationType` (`sale_create`, `customer_create`, `expense_create`) with its preserved client `idempotencyKey` and refreshing business providers when one or more items succeed.
