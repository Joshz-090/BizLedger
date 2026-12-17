"""Business management, memberships, invitations, ownership transfer, and audit log endpoints."""

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.analytics import DashboardOverviewResponse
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
from app.schemas.common import ApiResponse
from app.services.analytics_service import AnalyticsService
from app.services.business_service import BusinessService
from app.services.finance_service import FinanceService
from app.services.inventory_service import InventoryService
from app.services.purchase_service import PurchaseService
from app.services.sale_service import SaleService
from app.services.sms_intelligence_service import SmsIntelligenceService

router = APIRouter(prefix="/businesses", tags=["Businesses"])


@router.post(
    "",
    response_model=ApiResponse[BusinessResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_business(
    payload: BusinessCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[BusinessResponse]:
    """Create a new business owned by the authenticated user."""
    created = BusinessService.create_business(db, current_user, payload)
    return ApiResponse(data=created, message="Business created successfully")


@router.get("", response_model=ApiResponse[list[BusinessResponse]])
def list_my_businesses(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[list[BusinessResponse]]:
    """List businesses the authenticated user belongs to."""
    businesses = BusinessService.list_user_businesses(db, current_user)
    return ApiResponse(data=businesses)


@router.get("/{business_id}", response_model=ApiResponse[BusinessResponse])
def get_business(
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[BusinessResponse]:
    """Retrieve details of an authorized business."""
    return ApiResponse(data=BusinessService.get_business(context))


@router.patch("/{business_id}", response_model=ApiResponse[BusinessResponse])
def update_business(
    payload: BusinessUpdateRequest,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("business:update")),
) -> ApiResponse[BusinessResponse]:
    """Update business profile or inventory policy."""
    updated = BusinessService.update_business(db, context, payload)
    return ApiResponse(data=updated, message="Business updated successfully")


@router.post("/{business_id}/archive", response_model=ApiResponse[BusinessResponse])
def archive_business(
    business_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[BusinessResponse]:
    """Archive a business (owner only)."""
    archived = BusinessService.archive_business(db, current_user, business_id)
    return ApiResponse(data=archived, message="Business archived")


@router.post(
    "/{business_id}/transfer-ownership",
    response_model=ApiResponse[BusinessResponse],
)
def transfer_ownership(
    business_id: uuid.UUID,
    payload: OwnershipTransferRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[BusinessResponse]:
    """Transfer business ownership to another active member (owner only)."""
    updated = BusinessService.transfer_ownership(db, current_user, business_id, payload)
    return ApiResponse(data=updated, message="Business ownership transferred")


@router.get("/{business_id}/memberships", response_model=ApiResponse[list[MembershipResponse]])
def list_business_memberships(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("membership:read")),
) -> ApiResponse[list[MembershipResponse]]:
    """List members and roles within an authorized business."""
    memberships = BusinessService.list_memberships(db, context)
    return ApiResponse(data=memberships)


@router.get(
    "/{business_id}/memberships/{membership_id}",
    response_model=ApiResponse[MembershipResponse],
)
def get_business_membership(
    membership_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("membership:read")),
) -> ApiResponse[MembershipResponse]:
    """Retrieve details of a single business membership."""
    membership = BusinessService.get_membership(db, context, membership_id)
    return ApiResponse(data=membership)


@router.patch(
    "/{business_id}/memberships/{membership_id}",
    response_model=ApiResponse[MembershipResponse],
)
def update_business_membership(
    business_id: uuid.UUID,
    membership_id: uuid.UUID,
    payload: MembershipUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[MembershipResponse]:
    """Update a non-owner member's role or status."""
    updated = BusinessService.update_membership(
        db,
        actor_user=current_user,
        business_id=business_id,
        membership_id=membership_id,
        payload=payload,
    )
    return ApiResponse(data=updated, message="Membership updated successfully")


@router.delete(
    "/{business_id}/memberships/{membership_id}",
    response_model=ApiResponse[dict[str, str]],
)
def remove_business_membership(
    business_id: uuid.UUID,
    membership_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[dict[str, str]]:
    """Remove a non-owner member from the business."""
    BusinessService.remove_membership(
        db,
        actor_user=current_user,
        business_id=business_id,
        membership_id=membership_id,
    )
    return ApiResponse(data={"status": "removed"}, message="Member removed successfully")


@router.post(
    "/{business_id}/invitations",
    response_model=ApiResponse[InvitationCreateResponse],
    status_code=status.HTTP_201_CREATED,
)
def create_business_invitation(
    business_id: uuid.UUID,
    payload: InvitationCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[InvitationCreateResponse]:
    """Invite an employee email to join this business."""
    result = BusinessService.create_invitation(db, current_user, business_id, payload)
    return ApiResponse(data=result, message="Invitation created successfully")


@router.get("/{business_id}/invitations", response_model=ApiResponse[list[InvitationResponse]])
def list_business_invitations(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("membership:read")),
) -> ApiResponse[list[InvitationResponse]]:
    """List invitations issued by this business."""
    items = BusinessService.list_business_invitations(db, context)
    return ApiResponse(data=items)


@router.post(
    "/{business_id}/invitations/{invitation_id}/revoke",
    response_model=ApiResponse[InvitationResponse],
)
def revoke_business_invitation(
    business_id: uuid.UUID,
    invitation_id: uuid.UUID,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[InvitationResponse]:
    """Revoke a pending business invitation."""
    revoked = BusinessService.revoke_invitation(
        db, current_user, business_id, invitation_id
    )
    return ApiResponse(data=revoked, message="Invitation revoked")


@router.get("/{business_id}/audit-logs", response_model=ApiResponse[list[AuditLogResponse]])
def list_business_audit_logs(
    limit: int = Query(default=50, ge=1, le=200),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("membership:read")),
) -> ApiResponse[list[AuditLogResponse]]:
    """List recent membership and role audit entries."""
    logs = BusinessService.list_audit_logs(db, context, limit=limit)
    return ApiResponse(data=logs)


@router.get(
    "/{business_id}/dashboard/overview",
    response_model=ApiResponse[DashboardOverviewResponse],
)
def get_dashboard_overview(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("business:read")),
) -> ApiResponse[DashboardOverviewResponse]:
    """Fetch all permission-scoped dashboard KPIs and summaries in a single DB-optimized request."""
    biz = context.business
    perms = context.permissions

    inv_summary = InventoryService.get_summary(db, biz)
    sales_summary = (
        SaleService.get_summary(db, biz) if "sale:read" in perms else None
    )
    purchases_summary = (
        PurchaseService.get_summary(db, biz) if "purchase:read" in perms else None
    )
    fin_summary = (
        FinanceService.get_summary(db, biz) if "finance:read" in perms else None
    )
    dash_analytics = (
        AnalyticsService.get_dashboard(
            db,
            biz,
            preset="this_month",
            precomputed_finance=fin_summary,
            precomputed_inventory_value=inv_summary.total_inventory_cost_value,
        )
        if "analytics:read" in perms
        else None
    )
    sms_balances = (
        SmsIntelligenceService.get_balance_summary(db, biz)
        if "sms:read" in perms
        else None
    )

    return ApiResponse(
        data=DashboardOverviewResponse(
            inventory_summary=inv_summary,
            sales_summary=sales_summary,
            purchases_summary=purchases_summary,
            finance_summary=fin_summary,
            dashboard_analytics=dash_analytics,
            sms_balances=sms_balances,
        )
    )
