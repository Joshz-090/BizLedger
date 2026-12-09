"""Repository for businesses, memberships, invitations, roles, and audit logs."""

from datetime import datetime
import uuid

from sqlalchemy import func, select
from sqlalchemy.orm import Session, joinedload

from app.models.business import (
    AuditLog,
    Business,
    BusinessInvitation,
    BusinessMembership,
    Role,
)


class BusinessRepository:
    """Data access methods for businesses, memberships, invitations, and audit logs."""

    @staticmethod
    def get_by_id(db: Session, business_id: uuid.UUID) -> Business | None:
        return db.get(Business, business_id)

    @staticmethod
    def get_role_by_code(db: Session, code: str) -> Role | None:
        stmt = select(Role).options(joinedload(Role.permissions)).where(Role.code == code)
        return db.scalar(stmt)

    @staticmethod
    def list_user_memberships(db: Session, user_id: uuid.UUID) -> list[BusinessMembership]:
        stmt = (
            select(BusinessMembership)
            .join(Business, BusinessMembership.business_id == Business.id)
            .options(
                joinedload(BusinessMembership.business),
                joinedload(BusinessMembership.role).joinedload(Role.permissions),
            )
            .where(
                BusinessMembership.user_id == user_id,
                BusinessMembership.status == "active",
                Business.is_active.is_(True),
            )
            .order_by(Business.created_at.asc())
        )
        return list(db.scalars(stmt).unique().all())

    @staticmethod
    def list_business_memberships(
        db: Session, business_id: uuid.UUID
    ) -> list[BusinessMembership]:
        stmt = (
            select(BusinessMembership)
            .options(
                joinedload(BusinessMembership.user),
                joinedload(BusinessMembership.role),
            )
            .where(BusinessMembership.business_id == business_id)
            .order_by(BusinessMembership.created_at.asc())
        )
        return list(db.scalars(stmt).unique().all())

    @staticmethod
    def get_membership_by_id(
        db: Session, business_id: uuid.UUID, membership_id: uuid.UUID
    ) -> BusinessMembership | None:
        stmt = (
            select(BusinessMembership)
            .options(
                joinedload(BusinessMembership.user),
                joinedload(BusinessMembership.role),
            )
            .where(
                BusinessMembership.id == membership_id,
                BusinessMembership.business_id == business_id,
            )
        )
        return db.scalar(stmt)

    @staticmethod
    def get_membership_by_user(
        db: Session, business_id: uuid.UUID, user_id: uuid.UUID
    ) -> BusinessMembership | None:
        stmt = (
            select(BusinessMembership)
            .options(
                joinedload(BusinessMembership.user),
                joinedload(BusinessMembership.role),
            )
            .where(
                BusinessMembership.business_id == business_id,
                BusinessMembership.user_id == user_id,
            )
        )
        return db.scalar(stmt)

    @staticmethod
    def add_business(db: Session, business: Business) -> Business:
        db.add(business)
        db.flush()
        return business

    @staticmethod
    def add_membership(db: Session, membership: BusinessMembership) -> BusinessMembership:
        db.add(membership)
        db.flush()
        return membership

    @staticmethod
    def delete_membership(db: Session, membership: BusinessMembership) -> None:
        db.delete(membership)
        db.flush()

    @staticmethod
    def add_invitation(db: Session, invitation: BusinessInvitation) -> BusinessInvitation:
        db.add(invitation)
        db.flush()
        return invitation

    @staticmethod
    def get_invitation_by_id(
        db: Session, invitation_id: uuid.UUID, *, business_id: uuid.UUID | None = None
    ) -> BusinessInvitation | None:
        filters = [BusinessInvitation.id == invitation_id]
        if business_id is not None:
            filters.append(BusinessInvitation.business_id == business_id)
        stmt = (
            select(BusinessInvitation)
            .options(
                joinedload(BusinessInvitation.business),
                joinedload(BusinessInvitation.role),
                joinedload(BusinessInvitation.invited_by),
            )
            .where(*filters)
        )
        return db.scalar(stmt)

    @staticmethod
    def get_invitation_by_token_hash(
        db: Session, token_hash: str
    ) -> BusinessInvitation | None:
        stmt = (
            select(BusinessInvitation)
            .options(
                joinedload(BusinessInvitation.business),
                joinedload(BusinessInvitation.role),
                joinedload(BusinessInvitation.invited_by),
            )
            .where(BusinessInvitation.token_hash == token_hash)
        )
        return db.scalar(stmt)

    @staticmethod
    def get_pending_invitation_for_email(
        db: Session, business_id: uuid.UUID, email: str
    ) -> BusinessInvitation | None:
        stmt = select(BusinessInvitation).where(
            BusinessInvitation.business_id == business_id,
            func.lower(BusinessInvitation.email) == email.strip().lower(),
            BusinessInvitation.status == "pending",
        )
        return db.scalar(stmt)

    @staticmethod
    def list_business_invitations(
        db: Session, business_id: uuid.UUID
    ) -> list[BusinessInvitation]:
        stmt = (
            select(BusinessInvitation)
            .options(
                joinedload(BusinessInvitation.business),
                joinedload(BusinessInvitation.role),
                joinedload(BusinessInvitation.invited_by),
            )
            .where(BusinessInvitation.business_id == business_id)
            .order_by(BusinessInvitation.created_at.desc())
        )
        return list(db.scalars(stmt).unique().all())

    @staticmethod
    def list_pending_invitations_for_email(
        db: Session, email: str, *, now: datetime
    ) -> list[BusinessInvitation]:
        stmt = (
            select(BusinessInvitation)
            .join(Business, BusinessInvitation.business_id == Business.id)
            .options(
                joinedload(BusinessInvitation.business),
                joinedload(BusinessInvitation.role),
                joinedload(BusinessInvitation.invited_by),
            )
            .where(
                func.lower(BusinessInvitation.email) == email.strip().lower(),
                BusinessInvitation.status == "pending",
                BusinessInvitation.expires_at > now,
                Business.is_active.is_(True),
            )
            .order_by(BusinessInvitation.created_at.desc())
        )
        return list(db.scalars(stmt).unique().all())

    @staticmethod
    def add_audit_log(db: Session, log: AuditLog) -> AuditLog:
        db.add(log)
        db.flush()
        return log

    @staticmethod
    def list_audit_logs(
        db: Session, business_id: uuid.UUID, *, limit: int = 50
    ) -> list[AuditLog]:
        stmt = (
            select(AuditLog)
            .options(joinedload(AuditLog.actor))
            .where(AuditLog.business_id == business_id)
            .order_by(AuditLog.created_at.desc())
            .limit(limit)
        )
        return list(db.scalars(stmt).unique().all())
