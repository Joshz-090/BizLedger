"""Product category and product catalog models."""

import uuid
from decimal import Decimal

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    Uuid,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, TimestampMixin, UUIDPrimaryKeyMixin
from app.permissions.constants import VALID_PRODUCT_UNITS

_UNIT_SQL = ", ".join(f"'{unit}'" for unit in VALID_PRODUCT_UNITS)


class ProductCategory(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Business-scoped product category supporting soft archiving."""

    __tablename__ = "product_categories"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    parent_category_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        nullable=True,
        index=True,
    )
    is_archived: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)

    parent = relationship(
        "ProductCategory",
        remote_side="ProductCategory.id",
        foreign_keys=[parent_category_id],
    )
    products = relationship("Product", back_populates="category", passive_deletes=True)

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_product_categories_business_id_id"),
        ForeignKeyConstraint(
            ["business_id", "parent_category_id"],
            ["product_categories.business_id", "product_categories.id"],
            ondelete="RESTRICT",
            name="fk_product_categories_same_business_parent",
        ),
        CheckConstraint(
            "parent_category_id IS NULL OR parent_category_id <> id",
            name="category_not_self_parent",
        ),
        Index(
            "uq_active_category_name_per_business",
            business_id,
            func.lower(name),
            unique=True,
            postgresql_where=text("is_archived = false"),
            sqlite_where=text("is_archived = 0"),
        ),
        Index("ix_product_categories_business_archived", "business_id", "is_archived"),
    )


class Product(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Business-scoped product with exact decimal pricing and stock balance."""

    __tablename__ = "products"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    category_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        nullable=True,
        index=True,
    )
    name: Mapped[str] = mapped_column(String(180), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    sku: Mapped[str] = mapped_column(String(80), nullable=False)
    barcode: Mapped[str | None] = mapped_column(String(120), nullable=True)
    unit: Mapped[str] = mapped_column(String(20), nullable=False, default="piece")
    purchase_cost: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    weighted_avg_cost: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    selling_price: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    min_stock_threshold: Mapped[Decimal] = mapped_column(
        Numeric(14, 3), nullable=False, default=Decimal("0.000")
    )
    current_stock: Mapped[Decimal] = mapped_column(
        Numeric(14, 3), nullable=False, default=Decimal("0.000")
    )
    image_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    is_archived: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)

    category = relationship(
        "ProductCategory",
        back_populates="products",
        foreign_keys=[category_id],
        primaryjoin="Product.category_id == ProductCategory.id",
    )
    movements = relationship(
        "InventoryMovement",
        back_populates="product",
        passive_deletes=True,
    )

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_products_business_id_id"),
        UniqueConstraint("business_id", "sku", name="uq_products_business_sku"),
        Index(
            "uq_products_business_sku_lower",
            business_id,
            func.lower(sku),
            unique=True,
        ),
        ForeignKeyConstraint(
            ["business_id", "category_id"],
            ["product_categories.business_id", "product_categories.id"],
            ondelete="RESTRICT",
            name="fk_products_same_business_category",
        ),
        CheckConstraint(f"unit IN ({_UNIT_SQL})", name="product_unit_valid"),
        CheckConstraint("purchase_cost >= 0", name="purchase_cost_non_negative"),
        CheckConstraint("selling_price >= 0", name="selling_price_non_negative"),
        CheckConstraint("min_stock_threshold >= 0", name="min_stock_non_negative"),
        Index("ix_products_business_archived_name", "business_id", "is_archived", "name"),
        Index(
            "ix_products_business_barcode",
            "business_id",
            "barcode",
            postgresql_where=text("barcode IS NOT NULL"),
            sqlite_where=text("barcode IS NOT NULL"),
        ),
    )
