"""Authentication and user profile endpoints."""

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database.session import get_db
from app.models.user import User
from app.schemas.common import ApiResponse
from app.schemas.user import UserProfileUpdateRequest, UserResponse
from app.services.user_service import UserService

router = APIRouter(prefix="/auth", tags=["Authentication"])


@router.get("/me", response_model=ApiResponse[UserResponse])
def get_my_profile(current_user: User = Depends(get_current_user)) -> ApiResponse[UserResponse]:
    """Return the authenticated user's BizLedger profile."""
    return ApiResponse(data=UserResponse.model_validate(current_user))


@router.patch("/me", response_model=ApiResponse[UserResponse])
def update_my_profile(
    payload: UserProfileUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ApiResponse[UserResponse]:
    """Update the authenticated user's profile."""
    updated = UserService.update_profile(
        db,
        current_user,
        full_name=payload.full_name,
        phone=payload.phone,
        phone_provided="phone" in payload.model_fields_set,
        avatar_url=payload.avatar_url,
        avatar_url_provided="avatar_url" in payload.model_fields_set,
    )
    return ApiResponse(
        data=UserResponse.model_validate(updated),
        message="Profile updated successfully",
    )
