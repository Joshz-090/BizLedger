"""FastAPI application factory and middleware setup."""

import logging
import time
import uuid
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import HTMLResponse

from app.api.v1.router import api_router
from app.api.v1.routes.health import health_check
from app.core.config import Settings, get_settings
from app.core.exceptions import register_exception_handlers
from app.core.logging import configure_logging, request_id_ctx_var
from app.core.monitoring import record_http_metric
from app.core.security_middleware import enforce_security_middleware
from app.database.session import reset_engine

logger = logging.getLogger("bizledger.http")


@asynccontextmanager
async def lifespan(_app: FastAPI):
    """Manage application startup and shutdown lifecycle."""
    yield
    reset_engine()


def create_app(settings: Settings | None = None) -> FastAPI:
    """Create and configure the FastAPI application instance."""
    cfg = settings or get_settings()
    configure_logging(level=cfg.log_level, log_format=cfg.log_format)

    is_production = cfg.app_env.strip().lower() == "production"
    app = FastAPI(
        title=cfg.app_name,
        version="0.1.0",
        debug=cfg.app_debug and not is_production,
        docs_url=None if is_production else "/docs",
        redoc_url=None if is_production else "/redoc",
        openapi_url=None if is_production else "/openapi.json",
        lifespan=lifespan,
    )
    if settings is not None:
        app.dependency_overrides[get_settings] = lambda: cfg

    if cfg.cors_origins:
        allow_creds = "*" not in cfg.cors_origins
        app.add_middleware(
            CORSMiddleware,
            allow_origins=cfg.cors_origins,
            allow_credentials=allow_creds,
            allow_methods=["*"],
            allow_headers=["*"],
        )
    app.add_middleware(GZipMiddleware, minimum_size=500)

    @app.middleware("http")
    async def request_context_middleware(request: Request, call_next):
        request_id = request.headers.get("X-Request-Id") or str(uuid.uuid4())
        token = request_id_ctx_var.set(request_id)
        start = time.perf_counter()
        status_code = 500
        try:
            response = await enforce_security_middleware(
                request,
                call_next,
                limit_per_minute=cfg.api_rate_limit_per_minute,
                enable_headers=cfg.enable_security_headers,
                request_id=request_id,
            )
            status_code = response.status_code
        finally:
            duration_ms = round((time.perf_counter() - start) * 1000, 2)
            record_http_metric(status_code=status_code, duration_ms=duration_ms)
            logger.info(
                "HTTP request processed",
                extra={
                    "extra_fields": {
                        "method": request.method,
                        "path": request.url.path,
                        "status_code": status_code,
                        "duration_ms": duration_ms,
                    }
                },
            )
            request_id_ctx_var.reset(token)
        response.headers["X-Request-Id"] = request_id
        return response

    register_exception_handlers(app)
    app.include_router(api_router, prefix=cfg.api_v1_prefix)
    app.add_api_route("/health", health_check, methods=["GET"], tags=["Health"])
    app.add_api_route(
        "/auth/confirmed",
        _auth_confirmed_page,
        methods=["GET"],
        tags=["Authentication"],
        include_in_schema=False,
    )
    app.add_api_route(
        "/auth/callback",
        _auth_confirmed_page,
        methods=["GET"],
        tags=["Authentication"],
        include_in_schema=False,
    )

    return app


_AUTH_CONFIRMED_HTML = r"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>BizLedger — Email Verification</title>
  <style>
    :root {
      color-scheme: light dark;
      --bg: #f4f7f6;
      --card: #ffffff;
      --text: #102a22;
      --muted: #4b635b;
      --accent: #0f766e;
      --accent-soft: rgba(15, 118, 110, 0.12);
      --err: #b91c1c;
      --err-soft: rgba(185, 28, 28, 0.12);
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #0b1412;
        --card: #13221e;
        --text: #ecfdf5;
        --muted: #9caea8;
      }
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 20px;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      background: var(--bg);
      color: var(--text);
    }
    .card {
      width: 100%;
      max-width: 420px;
      background: var(--card);
      border-radius: 20px;
      padding: 28px 24px;
      text-align: center;
      box-shadow: 0 14px 36px rgba(0, 0, 0, 0.1);
    }
    .badge {
      width: 60px;
      height: 60px;
      margin: 0 auto 16px;
      border-radius: 50%;
      display: flex;
      align-items: center;
      justify-content: center;
      font-size: 28px;
      font-weight: 700;
      background: var(--accent-soft);
      color: var(--accent);
    }
    .badge.error {
      background: var(--err-soft);
      color: var(--err);
    }
    h1 {
      margin: 0 0 10px;
      font-size: 22px;
      line-height: 1.25;
    }
    p {
      margin: 0 0 22px;
      font-size: 15px;
      line-height: 1.5;
      color: var(--muted);
    }
    .btn {
      display: inline-block;
      width: 100%;
      padding: 13px 18px;
      border-radius: 12px;
      background: var(--accent);
      color: #ffffff;
      text-decoration: none;
      font-weight: 700;
      font-size: 15px;
    }
    .hint {
      margin-top: 14px;
      margin-bottom: 0;
      font-size: 13px;
    }
  </style>
</head>
<body>
  <main class="card">
    <div id="badge" class="badge">&#10003;</div>
    <h1 id="title">Email Confirmed!</h1>
    <p id="message">
      Your BizLedger account email is verified. You can return to the BizLedger app and sign in now.
    </p>
    <a id="open-app" class="btn" href="bizledger://login-callback">Open BizLedger App</a>
    <p class="hint">If the app does not open automatically, switch back to BizLedger and sign in.</p>
  </main>
  <script>
    (function () {
      var hashParams = new URLSearchParams((window.location.hash || "").replace(/^#/, ""));
      var queryParams = new URLSearchParams(window.location.search || "");
      var err = queryParams.get("error") || hashParams.get("error");
      var errDesc = queryParams.get("error_description") || hashParams.get("error_description");
      if (err) {
        var badge = document.getElementById("badge");
        badge.classList.add("error");
        badge.textContent = "!";
        document.getElementById("title").textContent = "Verification Link Issue";
        document.getElementById("message").textContent =
          errDesc
            ? errDesc.replace(/\+/g, " ") + " — please return to BizLedger to sign in or request a new link."
            : "This verification link has expired or was already used. Return to BizLedger to sign in or request a new email.";
      }
      var target = "bizledger://login-callback" + (window.location.search || "") + (window.location.hash || "");
      document.getElementById("open-app").setAttribute("href", target);
    })();
  </script>
</body>
</html>
"""


def _auth_confirmed_page() -> HTMLResponse:
    """Serve a friendly confirmation page after Supabase email verification."""
    return HTMLResponse(content=_AUTH_CONFIRMED_HTML)


app = create_app()
