"""Health check endpoints."""

from datetime import datetime, timezone

from fastapi import APIRouter, Depends, status
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.core.config import Settings, get_settings
from app.core.monitoring import get_runtime_metrics
from app.database.session import check_database_health, get_db
from app.schemas.common import ApiResponse, HealthResponse

router = APIRouter(tags=["Health"])


@router.get("/health", response_model=ApiResponse[HealthResponse])
def health_check(
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> ApiResponse[HealthResponse]:
    """Report application liveness and database connectivity separately."""
    db_status = "connected"
    try:
        check_database_health(db)
    except Exception:
        db_status = "unavailable"

    return ApiResponse(
        data=HealthResponse(
            status="ok",
            environment=settings.app_env,
            database=db_status,
            timestamp=datetime.now(timezone.utc),
        )
    )


@router.get("/health/db", response_model=ApiResponse[HealthResponse])
def database_health_check(
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    """Strict readiness probe verifying PostgreSQL connectivity."""
    try:
        check_database_health(db)
        return ApiResponse(
            data=HealthResponse(
                status="ok",
                environment=settings.app_env,
                database="connected",
                timestamp=datetime.now(timezone.utc),
            )
        )
    except Exception:
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content={
                "success": False,
                "error": {
                    "code": "DATABASE_UNAVAILABLE",
                    "message": "Database connection check failed",
                    "details": None,
                },
            },
        )


@router.get("/health/metrics")
def runtime_metrics(
    _current_user=Depends(get_current_user),
) -> ApiResponse[dict[str, object]]:
    """Authenticated operational metrics for latency, error rates, and rate-limiting."""
    return ApiResponse(data=get_runtime_metrics())
