"""Centralized domain exceptions and FastAPI exception handlers."""

import logging
from typing import Any

from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from app.core.logging import request_id_ctx_var

logger = logging.getLogger("bizledger.exceptions")


class AppError(Exception):
    """Base application exception mapped to a structured HTTP response."""

    def __init__(
        self,
        message: str,
        *,
        code: str = "APP_ERROR",
        status_code: int = status.HTTP_400_BAD_REQUEST,
        details: Any = None,
    ) -> None:
        super().__init__(message)
        self.message = message
        self.code = code
        self.status_code = status_code
        self.details = details


class AuthenticationError(AppError):
    """Raised when caller identity cannot be verified."""

    def __init__(self, message: str = "Authentication required", details: Any = None) -> None:
        super().__init__(
            message,
            code="AUTHENTICATION_ERROR",
            status_code=status.HTTP_401_UNAUTHORIZED,
            details=details,
        )


class AuthorizationError(AppError):
    """Raised when authenticated caller lacks permission or tenant membership."""

    def __init__(self, message: str = "Access denied", details: Any = None) -> None:
        super().__init__(
            message,
            code="AUTHORIZATION_ERROR",
            status_code=status.HTTP_403_FORBIDDEN,
            details=details,
        )


class NotFoundError(AppError):
    """Raised when a requested resource does not exist within scope."""

    def __init__(self, message: str = "Resource not found", details: Any = None) -> None:
        super().__init__(
            message,
            code="NOT_FOUND",
            status_code=status.HTTP_404_NOT_FOUND,
            details=details,
        )


class ConflictError(AppError):
    """Raised on uniqueness or state-transition conflicts."""

    def __init__(self, message: str = "Conflict detected", details: Any = None) -> None:
        super().__init__(
            message,
            code="CONFLICT",
            status_code=status.HTTP_409_CONFLICT,
            details=details,
        )


class ValidationDomainError(AppError):
    """Raised on domain invariant violations."""

    def __init__(self, message: str = "Validation error", details: Any = None) -> None:
        super().__init__(
            message,
            code="VALIDATION_ERROR",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            details=details,
        )


class InsufficientStockError(ValidationDomainError):
    """Raised when an outbound adjustment would drive stock below zero."""

    def __init__(
        self,
        message: str = "Insufficient stock for this operation",
        details: Any = None,
    ) -> None:
        super().__init__(message=message, details=details)
        self.code = "INSUFFICIENT_STOCK"


def _error_payload(code: str, message: str, details: Any = None) -> dict[str, Any]:
    return {
        "success": False,
        "error": {
            "code": code,
            "message": message,
            "details": details,
        },
        "request_id": request_id_ctx_var.get(),
    }


def register_exception_handlers(app: FastAPI) -> None:
    """Attach global exception handlers to the FastAPI application."""

    @app.exception_handler(AppError)
    async def handle_app_error(_request: Request, exc: AppError) -> JSONResponse:
        headers = None
        if exc.status_code == status.HTTP_401_UNAUTHORIZED:
            headers = {"WWW-Authenticate": "Bearer"}
        return JSONResponse(
            status_code=exc.status_code,
            content=_error_payload(exc.code, exc.message, exc.details),
            headers=headers,
        )

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(
        _request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        cleaned_errors = [
            {
                "field": ".".join(str(part) for part in err.get("loc", [])),
                "message": err.get("msg", "Invalid value"),
                "type": err.get("type", "value_error"),
            }
            for err in exc.errors()
        ]
        return JSONResponse(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            content=_error_payload(
                "REQUEST_VALIDATION_ERROR",
                "Request validation failed",
                cleaned_errors,
            ),
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_error(request: Request, exc: Exception) -> JSONResponse:
        logger.exception(
            "Unhandled server exception",
            extra={"extra_fields": {"path": str(request.url.path), "error_type": type(exc).__name__}},
        )
        return JSONResponse(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            content=_error_payload("INTERNAL_ERROR", "An unexpected internal error occurred"),
        )
