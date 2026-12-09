"""Tenant membership and permission enforcement helpers."""

from dataclasses import dataclass
import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session, joinedload

from app.core.exceptions import AuthorizationError
from app.models.business import Business, BusinessMembership, Role


@dataclass(frozen=True)
class BusinessContext:
    """Verified business membership and effective permission set for an actor."""

    business: Business
    membership: BusinessMembership
    role_code: str
    permissions: frozenset[str]


def require_business_permission(
    db: Session,
    *,
    actor_user_id: uuid.UUID,
    business_id: uuid.UUID,
    required_permission: str | None = None,
) -> BusinessContext:
    """Verify active membership in a business and optional RBAC permission."""
    stmt = (
        select(BusinessMembership)
        .options(
            joinedload(BusinessMembership.business),
            joinedload(BusinessMembership.role).joinedload(Role.permissions),
        )
        .where(
            BusinessMembership.business_id == business_id,
            BusinessMembership.user_id == actor_user_id,
            BusinessMembership.status == "active",
        )
    )
    membership = db.scalar(stmt)
    if membership is None or membership.business is None or not membership.business.is_active:
        raise AuthorizationError("You do not have active access to this business")

    role = membership.role
    perms = frozenset(perm.code for perm in role.permissions)
    if required_permission and required_permission not in perms:
        raise AuthorizationError(
            f"Insufficient permissions for action ({required_permission})"
        )

    return BusinessContext(
        business=membership.business,
        membership=membership,
        role_code=role.code,
        permissions=perms,
    )
