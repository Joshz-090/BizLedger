"""Phase 8 runtime monitoring metrics, slow-request tracking, and error counters."""

from collections import Counter
from datetime import datetime, timezone
import threading

_LOCK = threading.Lock()
_STARTED_AT = datetime.now(timezone.utc)
_COUNTERS: Counter[str] = Counter()


def record_http_metric(*, status_code: int, duration_ms: float) -> None:
    with _LOCK:
        _COUNTERS["requests_total"] += 1
        if status_code >= 500:
            _COUNTERS["errors_5xx"] += 1
        elif status_code >= 400:
            _COUNTERS["errors_4xx"] += 1
        if duration_ms >= 1000.0:
            _COUNTERS["slow_requests_1s"] += 1


def record_domain_event(key: str) -> None:
    with _LOCK:
        _COUNTERS[key] += 1


def get_runtime_metrics() -> dict[str, object]:
    with _LOCK:
        snapshot = dict(_COUNTERS)
    return {
        "started_at": _STARTED_AT.isoformat(),
        "uptime_seconds": int((datetime.now(timezone.utc) - _STARTED_AT).total_seconds()),
        "requests_total": snapshot.get("requests_total", 0),
        "errors_4xx": snapshot.get("errors_4xx", 0),
        "errors_5xx": snapshot.get("errors_5xx", 0),
        "slow_requests_1s": snapshot.get("slow_requests_1s", 0),
        "rate_limited_total": snapshot.get("rate_limited_total", 0),
    }


def reset_runtime_metrics() -> None:
    with _LOCK:
        _COUNTERS.clear()
