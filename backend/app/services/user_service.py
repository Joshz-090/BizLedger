"""User identity synchronization and profile service."""

from sqlalchemy.orm import Session

from app.core.exceptions import AuthorizationError
from app.core.security import AuthenticatedPrincipal
from app.models.user import User
from app.repositories.user_repository import UserRepository


class UserService:
    """Business logic for authenticated user provisioning and profile updates."""

    @staticmethod
    def sync_authenticated_user(db: Session, principal: AuthenticatedPrincipal) -> User:
        """Resolve or create an internal user mapped to the verified Supabase principal."""
        user = UserRepository.get_by_auth_user_id(db, principal.auth_user_id)
        if user is None:
            user = UserRepository.create(
                db,
                auth_user_id=principal.auth_user_id,
                email=principal.email,
                full_name=principal.full_name,
                phone=principal.phone,
            )
            db.commit()
            db.refresh(user)
            return user

        if not user.is_active:
            raise AuthorizationError("Your user account has been deactivated")

        changed = False
        if principal.email and user.email != principal.email:
            user.email = principal.email
            changed = True
        if not user.full_name and principal.full_name:
            user.full_name = principal.full_name
            changed = True

        if changed:
            UserRepository.save(db, user)
            db.commit()
            db.refresh(user)

        return user

    @staticmethod
    def update_profile(
        db: Session,
        actor_user: User,
        *,
        full_name: str | None = None,
        phone: str | None = None,
        phone_provided: bool = False,
        avatar_url: str | None = None,
        avatar_url_provided: bool = False,
    ) -> User:
        """Update the authenticated user's profile fields."""
        if full_name is not None:
            actor_user.full_name = full_name.strip()
        if phone_provided:
            actor_user.phone = phone.strip() if phone else None
        if avatar_url_provided:
            actor_user.avatar_url = avatar_url.strip() if avatar_url else None

        UserRepository.save(db, actor_user)
        db.commit()
        db.refresh(actor_user)
        return actor_user
