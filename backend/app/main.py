"""FastAPI application factory and middleware setup."""

import logging
import time
import uuid
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware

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

    app = FastAPI(
        title=cfg.app_name,
        version="0.1.0",
        debug=cfg.app_debug,
        lifespan=lifespan,
    )
    if settings is not None:
        app.dependency_overrides[get_settings] = lambda: cfg

    if cfg.cors_origins:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=cfg.cors_origins,
            allow_credentials=True,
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

    return app


app = create_app()
