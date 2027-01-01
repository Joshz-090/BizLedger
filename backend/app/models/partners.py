"""Business-scoped Customer and Supplier ORM models."""

from decimal import Decimal
import uuid

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    ForeignKey,
    Index,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    Uuid,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.database.base import Base, TimestampMixin, UUIDPrimaryKeyMixin
from app.permissions.constants import VALID_CUSTOMER_TYPES

_CUSTOMER_TYPE_SQL = ", ".join(f"'{item}'" for item in VALID_CUSTOMER_TYPES)


class Customer(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Business-scoped customer entity."""

    __tablename__ = "customers"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    name: Mapped[str] = mapped_column(String(180), nullable=False)
    phone: Mapped[str | None] = mapped_column(String(40), nullable=True)
    email: Mapped[str | None] = mapped_column(String(320), nullable=True)
    address: Mapped[str | None] = mapped_column(Text, nullable=True)
    customer_type: Mapped[str] = mapped_column(
        String(20), nullable=False, default="individual"
    )
    credit_limit: Mapped[Decimal | None] = mapped_column(
        Numeric(14, 2), nullable=True
    )
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    created_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True,
        index=True,
    )

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_customers_business_id_id"),
        CheckConstraint(
            f"customer_type IN ({_CUSTOMER_TYPE_SQL})",
            name="customer_type_valid",
        ),
        CheckConstraint(
            "credit_limit IS NULL OR credit_limit >= 0",
            name="customer_credit_limit_non_negative",
        ),
        Index(
            "uq_active_customer_phone_per_business",
            business_id,
            func.lower(phone),
            unique=True,
            postgresql_where=text("is_active = true AND phone IS NOT NULL AND phone <> ''"),
            sqlite_where=text("is_active = 1 AND phone IS NOT NULL AND phone <> ''"),
        ),
        Index("ix_customers_business_active_name", "business_id", "is_active", "name"),
    )


class Supplier(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Business-scoped supplier entity."""

    __tablename__ = "suppliers"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    name: Mapped[str] = mapped_column(String(180), nullable=False)
    contact_person: Mapped[str | None] = mapped_column(String(150), nullable=True)
    phone: Mapped[str | None] = mapped_column(String(40), nullable=True)
    email: Mapped[str | None] = mapped_column(String(320), nullable=True)
    address: Mapped[str | None] = mapped_column(Text, nullable=True)
    tax_id: Mapped[str | None] = mapped_column(String(80), nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    created_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True,
        index=True,
    )

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_suppliers_business_id_id"),
        Index(
            "uq_active_supplier_phone_per_business",
            business_id,
            func.lower(phone),
            unique=True,
            postgresql_where=text("is_active = true AND phone IS NOT NULL AND phone <> ''"),
            sqlite_where=text("is_active = 1 AND phone IS NOT NULL AND phone <> ''"),
        ),
        Index("ix_suppliers_business_active_name", "business_id", "is_active", "name"),
    )
