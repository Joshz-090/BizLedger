"""FastAPI dependencies for authentication, database sessions, and tenant context."""

from collections.abc import Callable
import uuid

from fastapi import Depends, Path
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.exceptions import AuthenticationError
from app.core.security import AuthenticatedPrincipal, SupabaseJWTVerifier, build_jwt_verifier
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext, require_business_permission
from app.services.user_service import UserService

bearer_scheme = HTTPBearer(auto_error=False)


def get_jwt_verifier(settings: Settings = Depends(get_settings)) -> SupabaseJWTVerifier:
    """Provide JWT verifier configured from active settings."""
    return build_jwt_verifier(settings)


def get_current_principal(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    verifier: SupabaseJWTVerifier = Depends(get_jwt_verifier),
) -> AuthenticatedPrincipal:
    """Extract and verify the caller's Supabase bearer token."""
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise AuthenticationError("Authorization bearer token is required")
    return verifier.verify_token(credentials.credentials)


def get_current_user(
    db: Session = Depends(get_db),
    principal: AuthenticatedPrincipal = Depends(get_current_principal),
) -> User:
    """Resolve the verified Supabase principal to an active internal User."""
    return UserService.sync_authenticated_user(db, principal)


def require_permission(permission: str) -> Callable[..., BusinessContext]:
    """Dependency factory enforcing business membership and an RBAC permission."""

    def _dependency(
        business_id: uuid.UUID = Path(...),
        db: Session = Depends(get_db),
        current_user: User = Depends(get_current_user),
    ) -> BusinessContext:
        return require_business_permission(
            db,
            actor_user_id=current_user.id,
            business_id=business_id,
            required_permission=permission,
        )

    return _dependency
