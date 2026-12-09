"""User-scoped invitation discovery and acceptance endpoints."""

import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database.session import get_db
from app.models.user import User
from app.schemas.business import (
    AcceptInvitationTokenRequest,
    InvitationResponse,
    MembershipResponse,
)
from app.schemas.common import ApiResponse
from app.services.business_service import BusinessService

router = APIRouter(prefix="/invitations", tags=["Invitations"])


@router.get("/pending", response_model=ApiResponse[list[InvitationResponse]])
def list_my_pending_invitations(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[list[InvitationResponse]]:
    """List valid pending invitations addressed to the authenticated user's email."""
    items = BusinessService.list_my_pending_invitations(db, current_user)
    return ApiResponse(data=items)


@router.post("/{invitation_id}/accept", response_model=ApiResponse[MembershipResponse])
def accept_invitation_by_id(
    invitation_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[MembershipResponse]:
    """Accept a pending invitation by ID for the authenticated user's verified email."""
    membership = BusinessService.accept_invitation_by_id(db, current_user, invitation_id)
    return ApiResponse(data=membership, message="Invitation accepted")


@router.post("/accept-by-token", response_model=ApiResponse[MembershipResponse])
def accept_invitation_by_token(
    payload: AcceptInvitationTokenRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[MembershipResponse]:
    """Accept a pending invitation using a one-time invitation token."""
    membership = BusinessService.accept_invitation_by_token(
        db, current_user, payload.invite_token
    )
    return ApiResponse(data=membership, message="Invitation accepted")
