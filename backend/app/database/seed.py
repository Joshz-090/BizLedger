"""Idempotent seed helpers for system roles and permissions."""

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.business import Permission, Role
from app.permissions.constants import PERMISSIONS, ROLES


def seed_roles_and_permissions(db: Session) -> None:
    """Ensure all system roles and permissions exist and match definitions."""
    existing_perms = {
        perm.code: perm for perm in db.scalars(select(Permission)).all()
    }
    for perm_def in PERMISSIONS:
        perm = existing_perms.get(perm_def.code)
        if perm is None:
            perm = Permission(code=perm_def.code, description=perm_def.description)
            db.add(perm)
            existing_perms[perm_def.code] = perm
        elif perm.description != perm_def.description:
            perm.description = perm_def.description

    db.flush()

    existing_roles = {role.code: role for role in db.scalars(select(Role)).all()}
    for role_def in ROLES:
        role = existing_roles.get(role_def.code)
        target_perms = [existing_perms[code] for code in role_def.permissions]
        if role is None:
            role = Role(
                code=role_def.code,
                name=role_def.name,
                description=role_def.description,
                is_system=True,
                permissions=target_perms,
            )
            db.add(role)
            existing_roles[role_def.code] = role
        else:
            role.name = role_def.name
            role.description = role_def.description
            role.permissions = target_perms

    db.flush()
