"""Business registration, management, invitations, ownership transfer, and RBAC service."""

from datetime import datetime, timedelta, timezone
import hashlib
import json
import secrets
import uuid

from sqlalchemy.orm import Session

from app.core.exceptions import (
    AuthorizationError,
    ConflictError,
    NotFoundError,
    ValidationDomainError,
)
from app.models.business import (
    AuditLog,
    Business,
    BusinessInvitation,
    BusinessMembership,
)
from app.models.user import User
from app.permissions.guard import BusinessContext, require_business_permission
from app.repositories.business_repository import BusinessRepository
from app.repositories.user_repository import UserRepository
from app.schemas.business import (
    AuditLogResponse,
    BusinessCreateRequest,
    BusinessResponse,
    BusinessUpdateRequest,
    InvitationCreateRequest,
    InvitationCreateResponse,
    InvitationResponse,
    MembershipResponse,
    MembershipUpdateRequest,
    OwnershipTransferRequest,
)


def _hash_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def _to_business_response(
    business: Business, role_code: str, permissions: frozenset[str]
) -> BusinessResponse:
    return BusinessResponse(
        id=business.id,
        name=business.name,
        business_type=business.business_type,
        description=business.description,
        phone=business.phone,
        email=business.email,
        address=business.address,
        city=business.city,
        country=business.country,
        default_currency=business.default_currency,
        timezone=business.timezone,
        allow_negative_stock=business.allow_negative_stock,
        owner_user_id=business.owner_user_id,
        is_active=business.is_active,
        role_code=role_code,
        permissions=sorted(permissions),
        created_at=business.created_at,
        updated_at=business.updated_at,
    )


def _to_membership_response(membership: BusinessMembership) -> MembershipResponse:
    return MembershipResponse(
        id=membership.id,
        business_id=membership.business_id,
        user_id=membership.user_id,
        user_email=membership.user.email,
        user_full_name=membership.user.full_name,
        role_code=membership.role.code,
        role_name=membership.role.name,
        status=membership.status,
        joined_at=membership.joined_at,
        created_at=membership.created_at,
        updated_at=membership.updated_at,
    )


def _to_invitation_response(inv: BusinessInvitation) -> InvitationResponse:
    return InvitationResponse(
        id=inv.id,
        business_id=inv.business_id,
        business_name=inv.business.name,
        email=inv.email,
        role_code=inv.role.code,
        role_name=inv.role.name,
        status=inv.status,
        invited_by_user_id=inv.invited_by_user_id,
        invited_by_name=inv.invited_by.full_name or inv.invited_by.email,
        expires_at=inv.expires_at,
        accepted_at=inv.accepted_at,
        created_at=inv.created_at,
    )


def _record_audit(
    db: Session,
    *,
    business_id: uuid.UUID,
    actor_user_id: uuid.UUID,
    action: str,
    target_type: str,
    target_id: uuid.UUID,
    details: dict | None = None,
) -> None:
    BusinessRepository.add_audit_log(
        db,
        AuditLog(
            business_id=business_id,
            actor_user_id=actor_user_id,
            action=action,
            target_type=target_type,
            target_id=target_id,
            details_json=json.dumps(details) if details is not None else None,
        ),
    )


class BusinessService:
    """Application workflows for businesses, memberships, invitations, and audit logs."""

    @staticmethod
    def create_business(
        db: Session,
        actor_user: User,
        payload: BusinessCreateRequest,
    ) -> BusinessResponse:
        """Register a new business and assign the creator as its owner."""
        owner_role = BusinessRepository.get_role_by_code(db, "owner")
        if owner_role is None:
            raise ValidationDomainError("System owner role is not seeded")

        business = Business(
            name=payload.name,
            business_type=payload.business_type,
            description=payload.description,
            phone=payload.phone,
            email=str(payload.email) if payload.email else None,
            address=payload.address,
            city=payload.city,
            country=payload.country,
            default_currency=payload.default_currency,
            timezone=payload.timezone,
            allow_negative_stock=payload.allow_negative_stock,
            owner_user_id=actor_user.id,
            is_active=True,
        )
        BusinessRepository.add_business(db, business)

        membership = BusinessMembership(
            business_id=business.id,
            user_id=actor_user.id,
            role_id=owner_role.id,
            status="active",
        )
        BusinessRepository.add_membership(db, membership)

        db.commit()
        db.refresh(business)

        perms = frozenset(p.code for p in owner_role.permissions)
        return _to_business_response(business, owner_role.code, perms)

    @staticmethod
    def list_user_businesses(db: Session, actor_user: User) -> list[BusinessResponse]:
        """Return all active businesses where the user holds an active membership."""
        memberships = BusinessRepository.list_user_memberships(db, actor_user.id)
        return [
            _to_business_response(
                m.business,
                m.role.code,
                frozenset(p.code for p in m.role.permissions),
            )
            for m in memberships
        ]

    @staticmethod
    def get_business(context: BusinessContext) -> BusinessResponse:
        """Return details for an authorized business context."""
        return _to_business_response(
            context.business, context.role_code, context.permissions
        )

    @staticmethod
    def update_business(
        db: Session,
        context: BusinessContext,
        payload: BusinessUpdateRequest,
    ) -> BusinessResponse:
        """Update allowed business profile and stock policy fields."""
        business = context.business
        fields = payload.model_fields_set

        if "name" in fields and payload.name is not None:
            business.name = payload.name
        if "business_type" in fields and payload.business_type is not None:
            business.business_type = payload.business_type
        if "description" in fields:
            business.description = payload.description
        if "phone" in fields:
            business.phone = payload.phone
        if "email" in fields:
            business.email = str(payload.email) if payload.email else None
        if "address" in fields:
            business.address = payload.address
        if "city" in fields:
            business.city = payload.city
        if "country" in fields and payload.country is not None:
            business.country = payload.country
        if "default_currency" in fields and payload.default_currency is not None:
            business.default_currency = payload.default_currency
        if "timezone" in fields and payload.timezone is not None:
            business.timezone = payload.timezone
        if "allow_negative_stock" in fields and payload.allow_negative_stock is not None:
            business.allow_negative_stock = payload.allow_negative_stock

        db.add(business)
        db.commit()
        db.refresh(business)
        return _to_business_response(business, context.role_code, context.permissions)

    @staticmethod
    def archive_business(
        db: Session,
        actor_user: User,
        business_id: uuid.UUID,
    ) -> BusinessResponse:
        """Archive a business (owner only)."""
        ctx = require_business_permission(
            db,
            actor_user_id=actor_user.id,
            business_id=business_id,
            required_permission="business:update",
        )
        if ctx.business.owner_user_id != actor_user.id:
            raise AuthorizationError("Only the business owner can archive this business")

        ctx.business.is_active = False
        db.add(ctx.business)
        _record_audit(
            db,
            business_id=ctx.business.id,
            actor_user_id=actor_user.id,
            action="business.archived",
            target_type="business",
            target_id=ctx.business.id,
            details={"name": ctx.business.name},
        )
        db.commit()
        db.refresh(ctx.business)
        return _to_business_response(ctx.business, ctx.role_code, ctx.permissions)

    @staticmethod
    def list_memberships(
        db: Session, context: BusinessContext
    ) -> list[MembershipResponse]:
        """List all memberships for the authorized business."""
        memberships = BusinessRepository.list_business_memberships(db, context.business.id)
        return [_to_membership_response(m) for m in memberships]

    @staticmethod
    def get_membership(
        db: Session, context: BusinessContext, membership_id: uuid.UUID
    ) -> MembershipResponse:
        """Retrieve a single membership inside the authorized business."""
        target = BusinessRepository.get_membership_by_id(
            db, context.business.id, membership_id
        )
        if target is None:
            raise NotFoundError("Business membership not found")
        return _to_membership_response(target)

    @staticmethod
    def update_membership(
        db: Session,
        actor_user: User,
        business_id: uuid.UUID,
        membership_id: uuid.UUID,
        payload: MembershipUpdateRequest,
    ) -> MembershipResponse:
        """Update a non-owner member's role or status with ownership protection and audit log."""
        ctx = require_business_permission(
            db,
            actor_user_id=actor_user.id,
            business_id=business_id,
            required_permission="membership:manage",
        )
        target = BusinessRepository.get_membership_by_id(db, ctx.business.id, membership_id)
        if target is None:
            raise NotFoundError("Business membership not found")

        if target.user_id == ctx.business.owner_user_id:
            raise AuthorizationError("Business owner role and active status cannot be modified")

        old_role = target.role.code
        old_status = target.status

        if payload.role_code is not None:
            new_role = BusinessRepository.get_role_by_code(db, payload.role_code)
            if new_role is None:
                raise ValidationDomainError("Requested role does not exist")
            target.role_id = new_role.id

        if payload.status is not None:
            target.status = payload.status

        db.add(target)
        _record_audit(
            db,
            business_id=ctx.business.id,
            actor_user_id=actor_user.id,
            action="membership.updated",
            target_type="membership",
            target_id=target.id,
            details={
                "member_email": target.user.email,
                "old_role": old_role,
                "new_role": payload.role_code or old_role,
                "old_status": old_status,
                "new_status": payload.status or old_status,
            },
        )
        db.commit()
        db.refresh(target)
        reloaded = BusinessRepository.get_membership_by_id(db, ctx.business.id, target.id)
        assert reloaded is not None
        return _to_membership_response(reloaded)

    @staticmethod
    def remove_membership(
        db: Session,
        actor_user: User,
        business_id: uuid.UUID,
        membership_id: uuid.UUID,
    ) -> None:
        """Remove a non-owner member from the business with audit logging."""
        ctx = require_business_permission(
            db,
            actor_user_id=actor_user.id,
            business_id=business_id,
            required_permission="membership:manage",
        )
        target = BusinessRepository.get_membership_by_id(db, ctx.business.id, membership_id)
        if target is None:
            raise NotFoundError("Business membership not found")

        if target.user_id == ctx.business.owner_user_id:
            raise AuthorizationError("The business owner cannot be removed")

        _record_audit(
            db,
            business_id=ctx.business.id,
            actor_user_id=actor_user.id,
            action="membership.removed",
            target_type="membership",
            target_id=target.id,
            details={
                "member_email": target.user.email,
                "role_code": target.role.code,
            },
        )
        BusinessRepository.delete_membership(db, target)
        db.commit()

    @staticmethod
    def transfer_ownership(
        db: Session,
        actor_user: User,
        business_id: uuid.UUID,
        payload: OwnershipTransferRequest,
    ) -> BusinessResponse:
        """Explicitly transfer business ownership from current owner to an active member."""
        ctx = require_business_permission(
            db,
            actor_user_id=actor_user.id,
            business_id=business_id,
            required_permission="membership:manage",
        )
        if ctx.business.owner_user_id != actor_user.id:
            raise AuthorizationError("Only the current business owner can transfer ownership")

        target_membership = BusinessRepository.get_membership_by_id(
            db, ctx.business.id, payload.target_membership_id
        )
        if target_membership is None:
            raise NotFoundError("Target membership not found")
        if target_membership.status != "active":
            raise ValidationDomainError("Target member must have an active membership")
        if target_membership.user_id == actor_user.id:
            raise ValidationDomainError("You are already the owner of this business")

        owner_role = BusinessRepository.get_role_by_code(db, "owner")
        manager_role = BusinessRepository.get_role_by_code(db, "manager")
        if owner_role is None or manager_role is None:
            raise ValidationDomainError("System roles are not seeded")

        ctx.business.owner_user_id = target_membership.user_id
        target_membership.role_id = owner_role.id
        ctx.membership.role_id = manager_role.id

        db.add_all([ctx.business, target_membership, ctx.membership])
        _record_audit(
            db,
            business_id=ctx.business.id,
            actor_user_id=actor_user.id,
            action="business.ownership_transferred",
            target_type="business",
            target_id=ctx.business.id,
            details={
                "previous_owner_id": str(actor_user.id),
                "new_owner_id": str(target_membership.user_id),
                "new_owner_email": target_membership.user.email,
            },
        )
        db.commit()
        db.refresh(ctx.business)
        manager_perms = frozenset(p.code for p in manager_role.permissions)
        return _to_business_response(ctx.business, manager_role.code, manager_perms)

    @staticmethod
    def create_invitation(
        db: Session,
        actor_user: User,
        business_id: uuid.UUID,
        payload: InvitationCreateRequest,
    ) -> InvitationCreateResponse:
        """Create a secure, expiring invitation for an email address."""
        ctx = require_business_permission(
            db,
            actor_user_id=actor_user.id,
            business_id=business_id,
            required_permission="membership:manage",
        )

        normalized_email = str(payload.email).strip().lower()
        existing_user = UserRepository.get_by_email(db, normalized_email)
        if existing_user is not None:
            existing_member = BusinessRepository.get_membership_by_user(
                db, ctx.business.id, existing_user.id
            )
            if existing_member is not None and existing_member.status == "active":
                raise ConflictError("User is already an active member of this business")

        pending_inv = BusinessRepository.get_pending_invitation_for_email(
            db, ctx.business.id, normalized_email
        )
        now = datetime.now(timezone.utc)
        if pending_inv is not None:
            exp = pending_inv.expires_at
            if exp.tzinfo is None:
                exp = exp.replace(tzinfo=timezone.utc)
            if exp > now:
                raise ConflictError("An active invitation already exists for this email")
            pending_inv.status = "expired"
            db.add(pending_inv)

        role = BusinessRepository.get_role_by_code(db, payload.role_code)
        if role is None:
            raise ValidationDomainError("Requested role does not exist")

        raw_token = secrets.token_urlsafe(24)
        invitation = BusinessInvitation(
            business_id=ctx.business.id,
            email=normalized_email,
            role_id=role.id,
            status="pending",
            token_hash=_hash_token(raw_token),
            invited_by_user_id=actor_user.id,
            expires_at=now + timedelta(days=payload.expires_in_days),
        )
        BusinessRepository.add_invitation(db, invitation)
        _record_audit(
            db,
            business_id=ctx.business.id,
            actor_user_id=actor_user.id,
            action="membership.invited",
            target_type="invitation",
            target_id=invitation.id,
            details={"email": normalized_email, "role_code": role.code},
        )
        db.commit()
        reloaded = BusinessRepository.get_invitation_by_id(
            db, invitation.id, business_id=ctx.business.id
        )
        assert reloaded is not None
        return InvitationCreateResponse(
            invitation=_to_invitation_response(reloaded),
            invite_token=raw_token,
        )

    @staticmethod
    def list_business_invitations(
        db: Session, context: BusinessContext
    ) -> list[InvitationResponse]:
        """List invitations for an authorized business."""
        invitations = BusinessRepository.list_business_invitations(db, context.business.id)
        return [_to_invitation_response(inv) for inv in invitations]

    @staticmethod
    def revoke_invitation(
        db: Session,
        actor_user: User,
        business_id: uuid.UUID,
        invitation_id: uuid.UUID,
    ) -> InvitationResponse:
        """Revoke a pending invitation."""
        ctx = require_business_permission(
            db,
            actor_user_id=actor_user.id,
            business_id=business_id,
            required_permission="membership:manage",
        )
        invitation = BusinessRepository.get_invitation_by_id(
            db, invitation_id, business_id=ctx.business.id
        )
        if invitation is None:
            raise NotFoundError("Invitation not found")
        if invitation.status != "pending":
            raise ValidationDomainError("Only pending invitations can be revoked")

        invitation.status = "revoked"
        db.add(invitation)
        _record_audit(
            db,
            business_id=ctx.business.id,
            actor_user_id=actor_user.id,
            action="membership.invitation_revoked",
            target_type="invitation",
            target_id=invitation.id,
            details={"email": invitation.email},
        )
        db.commit()
        db.refresh(invitation)
        return _to_invitation_response(invitation)

    @staticmethod
    def list_my_pending_invitations(
        db: Session, actor_user: User
    ) -> list[InvitationResponse]:
        """List valid pending invitations matching the authenticated user's verified email."""
        now = datetime.now(timezone.utc)
        invitations = BusinessRepository.list_pending_invitations_for_email(
            db, actor_user.email, now=now
        )
        return [_to_invitation_response(inv) for inv in invitations]

    @staticmethod
    def _finalize_invitation_acceptance(
        db: Session,
        actor_user: User,
        invitation: BusinessInvitation,
    ) -> MembershipResponse:
        now = datetime.now(timezone.utc)
        if invitation.status != "pending":
            raise ValidationDomainError(
                f"Invitation is no longer valid (status: {invitation.status})"
            )
        exp = invitation.expires_at
        if exp.tzinfo is None:
            exp = exp.replace(tzinfo=timezone.utc)
        if exp <= now:
            invitation.status = "expired"
            db.add(invitation)
            db.commit()
            raise ValidationDomainError("Invitation has expired")

        if actor_user.email.strip().lower() != invitation.email.strip().lower():
            raise AuthorizationError(
                "This invitation was issued to a different email address"
            )
        if not invitation.business.is_active:
            raise ValidationDomainError("The invited business is no longer active")

        existing = BusinessRepository.get_membership_by_user(
            db, invitation.business_id, actor_user.id
        )
        if existing is not None:
            if existing.status == "active":
                raise ConflictError("You are already an active member of this business")
            existing.status = "active"
            existing.role_id = invitation.role_id
            existing.joined_at = now
            membership = existing
        else:
            membership = BusinessMembership(
                business_id=invitation.business_id,
                user_id=actor_user.id,
                role_id=invitation.role_id,
                status="active",
                joined_at=now,
                invited_by_user_id=invitation.invited_by_user_id,
            )
            BusinessRepository.add_membership(db, membership)

        invitation.status = "accepted"
        invitation.accepted_by_user_id = actor_user.id
        invitation.accepted_at = now
        db.add(invitation)
        db.flush()

        _record_audit(
            db,
            business_id=invitation.business_id,
            actor_user_id=actor_user.id,
            action="membership.invitation_accepted",
            target_type="membership",
            target_id=membership.id,
            details={
                "email": actor_user.email,
                "role_code": invitation.role.code,
                "invitation_id": str(invitation.id),
            },
        )
        db.commit()
        reloaded = BusinessRepository.get_membership_by_id(
            db, invitation.business_id, membership.id
        )
        assert reloaded is not None
        return _to_membership_response(reloaded)

    @staticmethod
    def accept_invitation_by_id(
        db: Session, actor_user: User, invitation_id: uuid.UUID
    ) -> MembershipResponse:
        """Accept a pending invitation addressed to the authenticated user's email."""
        invitation = BusinessRepository.get_invitation_by_id(db, invitation_id)
        if invitation is None:
            raise NotFoundError("Invitation not found")
        return BusinessService._finalize_invitation_acceptance(
            db, actor_user, invitation
        )

    @staticmethod
    def accept_invitation_by_token(
        db: Session, actor_user: User, raw_token: str
    ) -> MembershipResponse:
        """Accept an invitation by verifying the one-time token and email match."""
        invitation = BusinessRepository.get_invitation_by_token_hash(
            db, _hash_token(raw_token.strip())
        )
        if invitation is None:
            raise NotFoundError("Invalid invitation token")
        return BusinessService._finalize_invitation_acceptance(
            db, actor_user, invitation
        )

    @staticmethod
    def list_audit_logs(
        db: Session, context: BusinessContext, *, limit: int = 50
    ) -> list[AuditLogResponse]:
        """List recent membership and role audit entries for the business."""
        logs = BusinessRepository.list_audit_logs(
            db, context.business.id, limit=limit
        )
        return [
            AuditLogResponse(
                id=log.id,
                business_id=log.business_id,
                actor_user_id=log.actor_user_id,
                actor_name=log.actor.full_name or log.actor.email,
                action=log.action,
                target_type=log.target_type,
                target_id=log.target_id,
                details_json=log.details_json,
                created_at=log.created_at,
            )
            for log in logs
        ]
