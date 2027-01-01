"""Phase 8 API security middleware: security headers and global sliding-window rate limiting."""

from collections import defaultdict, deque
import threading
import time

from fastapi import Request
from fastapi.responses import JSONResponse

from app.core.monitoring import record_domain_event

_RATE_LOCK = threading.Lock()
_IP_WINDOWS: dict[str, deque[float]] = defaultdict(deque)


def reset_api_rate_limits() -> None:
    """Clear in-memory sliding API rate-limit windows (useful in tests)."""
    with _RATE_LOCK:
        _IP_WINDOWS.clear()


def check_global_rate_limit(client_key: str, *, limit_per_minute: int) -> int | None:
    """Return Retry-After seconds if limit exceeded, else None."""
    if limit_per_minute <= 0:
        return None
    now = time.monotonic()
    with _RATE_LOCK:
        dq = _IP_WINDOWS[client_key]
        while dq and now - dq[0] >= 60.0:
            dq.popleft()
        if len(dq) >= limit_per_minute:
            retry_after = max(1, int(60.0 - (now - dq[0])))
            return retry_after
        dq.append(now)
    return None


def build_rate_limit_response(*, retry_after: int, request_id: str) -> JSONResponse:
    record_domain_event("rate_limited_total")
    return JSONResponse(
        status_code=429,
        headers={"Retry-After": str(retry_after), "X-Request-Id": request_id},
        content={
            "success": False,
            "error": {
                "code": "RATE_LIMIT_EXCEEDED",
                "message": "Too many requests. Please slow down and try again shortly.",
                "details": {"retry_after_seconds": retry_after},
            },
        },
    )


def apply_security_headers(response, *, path: str) -> None:
    """Attach standard HTTP hardening headers without breaking non-API responses."""
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("X-Frame-Options", "DENY")
    response.headers.setdefault("Referrer-Policy", "no-referrer")
    response.headers.setdefault(
        "Permissions-Policy", "geolocation=(), microphone=(), camera=()"
    )
    if path.startswith("/api/"):
        response.headers.setdefault("Cache-Control", "no-store")


def _resolve_client_ip(request: Request) -> str:
    """Resolve client IP respecting reverse-proxy X-Forwarded-For headers."""
    forwarded = request.headers.get("X-Forwarded-For")
    if forwarded:
        first = forwarded.split(",")[0].strip()
        if first:
            return first
    return request.client.host if request.client else "unknown"


async def enforce_security_middleware(
    request: Request,
    call_next,
    *,
    limit_per_minute: int,
    enable_headers: bool,
    request_id: str,
):
    path = request.url.path
    if not path.endswith("/health") and not path.endswith("/health/db"):
        client_host = _resolve_client_ip(request)
        retry_after = check_global_rate_limit(
            client_host, limit_per_minute=limit_per_minute
        )
        if retry_after is not None:
            resp = build_rate_limit_response(
                retry_after=retry_after, request_id=request_id
            )
            if enable_headers:
                apply_security_headers(resp, path=path)
            return resp

    response = await call_next(request)
    if enable_headers:
        apply_security_headers(response, path=path)
    return response
