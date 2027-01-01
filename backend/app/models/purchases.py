"""Purchase, purchase items, and purchase payment ORM models."""

from datetime import datetime
from decimal import Decimal
import uuid

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    Uuid,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, TimestampMixin, UUIDPrimaryKeyMixin, utc_now
from app.permissions.constants import (
    VALID_PAYMENT_METHODS,
    VALID_PAYMENT_RECORD_STATUSES,
    VALID_PAYMENT_STATUSES,
    VALID_PURCHASE_STATUSES,
)

_PURCHASE_STATUS_SQL = ", ".join(f"'{s}'" for s in VALID_PURCHASE_STATUSES)
_PAYMENT_STATUS_SQL = ", ".join(f"'{s}'" for s in VALID_PAYMENT_STATUSES)
_PAYMENT_METHOD_SQL = ", ".join(f"'{s}'" for s in VALID_PAYMENT_METHODS)
_PAYMENT_REC_STATUS_SQL = ", ".join(f"'{s}'" for s in VALID_PAYMENT_RECORD_STATUSES)


class Purchase(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Business-scoped supplier purchase order / invoice header."""

    __tablename__ = "purchases"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    reference_number: Mapped[str] = mapped_column(String(40), nullable=False)
    supplier_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True, index=True
    )
    purchase_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    due_date: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="draft")
    currency: Mapped[str] = mapped_column(String(3), nullable=False, default="ETB")
    subtotal: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    discount_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    tax_rate: Mapped[Decimal] = mapped_column(
        Numeric(6, 4), nullable=False, default=Decimal("0.0000")
    )
    tax_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    grand_total: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    amount_paid: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    outstanding_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    payment_status: Mapped[str] = mapped_column(
        String(20), nullable=False, default="unpaid"
    )
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    idempotency_key: Mapped[str | None] = mapped_column(String(100), nullable=True)
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    ordered_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    received_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True,
    )
    received_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    cancelled_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True,
    )
    cancelled_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    cancellation_reason: Mapped[str | None] = mapped_column(String(300), nullable=True)

    supplier = relationship(
        "Supplier",
        foreign_keys=[business_id, supplier_id],
        overlaps="purchases",
    )
    created_by = relationship("User", foreign_keys=[created_by_user_id])
    items = relationship(
        "PurchaseItem",
        back_populates="purchase",
        foreign_keys="PurchaseItem.purchase_id",
        order_by="PurchaseItem.created_at.asc()",
    )
    payments = relationship(
        "PurchasePayment",
        back_populates="purchase",
        foreign_keys="PurchasePayment.purchase_id",
        order_by="PurchasePayment.payment_date.desc()",
    )

    __table_args__ = (
        UniqueConstraint("business_id", "id", name="uq_purchases_business_id_id"),
        UniqueConstraint(
            "business_id", "reference_number", name="uq_purchases_business_ref_number"
        ),
        ForeignKeyConstraint(
            ["business_id", "supplier_id"],
            ["suppliers.business_id", "suppliers.id"],
            ondelete="RESTRICT",
            name="fk_purchases_same_business_supplier",
        ),
        CheckConstraint(
            f"status IN ({_PURCHASE_STATUS_SQL})", name="purchase_status_valid"
        ),
        CheckConstraint(
            f"payment_status IN ({_PAYMENT_STATUS_SQL})",
            name="purchase_payment_status_valid",
        ),
        CheckConstraint("subtotal >= 0", name="purchase_subtotal_non_negative"),
        CheckConstraint("discount_amount >= 0", name="purchase_discount_non_negative"),
        CheckConstraint("tax_rate >= 0", name="purchase_tax_rate_non_negative"),
        CheckConstraint("tax_amount >= 0", name="purchase_tax_amount_non_negative"),
        CheckConstraint("grand_total >= 0", name="purchase_grand_total_non_negative"),
        CheckConstraint("amount_paid >= 0", name="purchase_amount_paid_non_negative"),
        CheckConstraint(
            "outstanding_amount >= 0", name="purchase_outstanding_non_negative"
        ),
        Index(
            "uq_purchases_business_idempotency",
            business_id,
            idempotency_key,
            unique=True,
            postgresql_where=text("idempotency_key IS NOT NULL"),
            sqlite_where=text("idempotency_key IS NOT NULL"),
        ),
        Index("ix_purchases_business_date", "business_id", "purchase_date"),
        Index(
            "ix_purchases_business_status", "business_id", "status", "payment_status"
        ),
    )


class PurchaseItem(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Line item belonging to a supplier purchase."""

    __tablename__ = "purchase_items"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    purchase_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    product_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    product_name_snapshot: Mapped[str] = mapped_column(String(180), nullable=False)
    sku_snapshot: Mapped[str] = mapped_column(String(80), nullable=False)
    unit_snapshot: Mapped[str] = mapped_column(String(20), nullable=False)
    quantity: Mapped[Decimal] = mapped_column(Numeric(14, 3), nullable=False)
    unit_cost: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    discount_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    tax_rate: Mapped[Decimal] = mapped_column(
        Numeric(6, 4), nullable=False, default=Decimal("0.0000")
    )
    tax_amount: Mapped[Decimal] = mapped_column(
        Numeric(14, 2), nullable=False, default=Decimal("0.00")
    )
    line_subtotal: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    line_total: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)

    purchase = relationship(
        "Purchase",
        back_populates="items",
        foreign_keys=[purchase_id],
        overlaps="supplier",
    )
    product = relationship(
        "Product",
        foreign_keys=[product_id],
        overlaps="purchase",
    )

    __table_args__ = (
        ForeignKeyConstraint(
            ["business_id", "purchase_id"],
            ["purchases.business_id", "purchases.id"],
            ondelete="RESTRICT",
            name="fk_purchase_items_same_business_purchase",
        ),
        ForeignKeyConstraint(
            ["business_id", "product_id"],
            ["products.business_id", "products.id"],
            ondelete="RESTRICT",
            name="fk_purchase_items_same_business_product",
        ),
        CheckConstraint("quantity > 0", name="purchase_item_quantity_positive"),
        CheckConstraint("unit_cost >= 0", name="purchase_item_unit_cost_non_negative"),
        CheckConstraint(
            "discount_amount >= 0", name="purchase_item_discount_non_negative"
        ),
        CheckConstraint("tax_rate >= 0", name="purchase_item_tax_rate_non_negative"),
        CheckConstraint(
            "tax_amount >= 0", name="purchase_item_tax_amount_non_negative"
        ),
        CheckConstraint(
            "line_subtotal >= 0", name="purchase_item_subtotal_non_negative"
        ),
        CheckConstraint("line_total >= 0", name="purchase_item_total_non_negative"),
        Index("ix_purchase_items_purchase_id", "purchase_id"),
        Index("ix_purchase_items_product_id", "product_id"),
    )


class PurchasePayment(UUIDPrimaryKeyMixin, TimestampMixin, Base):
    """Payment recorded against a supplier purchase."""

    __tablename__ = "purchase_payments"

    business_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("businesses.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    purchase_id: Mapped[uuid.UUID] = mapped_column(Uuid(as_uuid=True), nullable=False)
    financial_account_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True), nullable=True, index=True
    )
    amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    payment_method: Mapped[str] = mapped_column(
        String(30), nullable=False, default="cash"
    )
    payment_date: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
    reference_number: Mapped[str | None] = mapped_column(String(100), nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="posted")
    idempotency_key: Mapped[str | None] = mapped_column(String(100), nullable=True)
    recorded_by_user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    reversed_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=True,
    )
    reversed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    reversal_reason: Mapped[str | None] = mapped_column(String(300), nullable=True)

    purchase = relationship(
        "Purchase",
        back_populates="payments",
        foreign_keys=[purchase_id],
    )
    recorded_by = relationship("User", foreign_keys=[recorded_by_user_id])

    __table_args__ = (
        ForeignKeyConstraint(
            ["business_id", "purchase_id"],
            ["purchases.business_id", "purchases.id"],
            ondelete="RESTRICT",
            name="fk_purchase_payments_same_business_purchase",
        ),
        ForeignKeyConstraint(
            ["business_id", "financial_account_id"],
            ["financial_accounts.business_id", "financial_accounts.id"],
            ondelete="RESTRICT",
            name="fk_purchase_payments_same_business_acc",
        ),
        CheckConstraint("amount > 0", name="purchase_payment_amount_positive"),
        CheckConstraint(
            f"payment_method IN ({_PAYMENT_METHOD_SQL})",
            name="purchase_payment_method_valid",
        ),
        CheckConstraint(
            f"status IN ({_PAYMENT_REC_STATUS_SQL})",
            name="purchase_payment_record_status_valid",
        ),
        Index(
            "uq_purchase_payments_business_idempotency",
            business_id,
            idempotency_key,
            unique=True,
            postgresql_where=text("idempotency_key IS NOT NULL"),
            sqlite_where=text("idempotency_key IS NOT NULL"),
        ),
        Index("ix_purchase_payments_purchase_id", "purchase_id"),
        Index("ix_purchase_payments_business_date", "business_id", "payment_date"),
    )
