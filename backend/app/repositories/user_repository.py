"""Repository for user identity records."""

import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.user import User


class UserRepository:
    """Database access methods for users."""

    @staticmethod
    def get_by_id(db: Session, user_id: uuid.UUID) -> User | None:
        return db.get(User, user_id)

    @staticmethod
    def get_by_auth_user_id(db: Session, auth_user_id: uuid.UUID) -> User | None:
        stmt = select(User).where(User.auth_user_id == auth_user_id)
        return db.scalar(stmt)

    @staticmethod
    def get_by_email(db: Session, email: str) -> User | None:
        stmt = select(User).where(User.email == email.strip().lower())
        return db.scalar(stmt)

    @staticmethod
    def create(
        db: Session,
        *,
        auth_user_id: uuid.UUID,
        email: str,
        full_name: str,
        phone: str | None = None,
    ) -> User:
        user = User(
            auth_user_id=auth_user_id,
            email=email.strip().lower(),
            full_name=full_name.strip(),
            phone=phone.strip() if phone else None,
            is_active=True,
        )
        db.add(user)
        db.flush()
        return user

    @staticmethod
    def save(db: Session, user: User) -> User:
        db.add(user)
        db.flush()
        return user
