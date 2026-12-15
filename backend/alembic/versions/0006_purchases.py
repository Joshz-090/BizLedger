"""Phase 2 Stage 4: Create purchases, purchase_items, and purchase_payments tables.

Revision ID: 0006_purchases
Revises: 0005_sales
Create Date: 2026-06-01 00:10:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0006_purchases"
down_revision: Union[str, Sequence[str], None] = "0005_sales"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "purchases",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("reference_number", sa.String(length=40), nullable=False),
        sa.Column("supplier_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("purchase_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="draft"),
        sa.Column("currency", sa.String(length=3), nullable=False, server_default="ETB"),
        sa.Column("subtotal", sa.Numeric(14, 2), nullable=False, server_default="0.00"),
        sa.Column(
            "discount_amount", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column("tax_rate", sa.Numeric(6, 4), nullable=False, server_default="0.0000"),
        sa.Column("tax_amount", sa.Numeric(14, 2), nullable=False, server_default="0.00"),
        sa.Column("grand_total", sa.Numeric(14, 2), nullable=False, server_default="0.00"),
        sa.Column("amount_paid", sa.Numeric(14, 2), nullable=False, server_default="0.00"),
        sa.Column(
            "outstanding_amount",
            sa.Numeric(14, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column(
            "payment_status", sa.String(length=20), nullable=False, server_default="unpaid"
        ),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("idempotency_key", sa.String(length=100), nullable=True),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("ordered_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("received_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("received_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("cancelled_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("cancelled_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("cancellation_reason", sa.String(length=300), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('draft', 'ordered', 'received', 'cancelled')",
            name="purchase_status_valid",
        ),
        sa.CheckConstraint(
            "payment_status IN ('unpaid', 'partial', 'paid', 'void')",
            name="purchase_payment_status_valid",
        ),
        sa.CheckConstraint("subtotal >= 0", name="purchase_subtotal_non_negative"),
        sa.CheckConstraint("discount_amount >= 0", name="purchase_discount_non_negative"),
        sa.CheckConstraint("tax_rate >= 0", name="purchase_tax_rate_non_negative"),
        sa.CheckConstraint("tax_amount >= 0", name="purchase_tax_amount_non_negative"),
        sa.CheckConstraint("grand_total >= 0", name="purchase_grand_total_non_negative"),
        sa.CheckConstraint("amount_paid >= 0", name="purchase_amount_paid_non_negative"),
        sa.CheckConstraint(
            "outstanding_amount >= 0", name="purchase_outstanding_non_negative"
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_purchases_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "supplier_id"],
            ["suppliers.business_id", "suppliers.id"],
            name="fk_purchases_same_business_supplier",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_purchases_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["received_by_user_id"],
            ["users.id"],
            name="fk_purchases_received_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["cancelled_by_user_id"],
            ["users.id"],
            name="fk_purchases_cancelled_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_purchases"),
        sa.UniqueConstraint("business_id", "id", name="uq_purchases_business_id_id"),
        sa.UniqueConstraint(
            "business_id", "reference_number", name="uq_purchases_business_ref_number"
        ),
    )
    op.create_index(
        "ix_purchases_business_id", "purchases", ["business_id"], unique=False
    )
    op.create_index(
        "ix_purchases_supplier_id", "purchases", ["supplier_id"], unique=False
    )
    op.create_index(
        "ix_purchases_created_by_user_id",
        "purchases",
        ["created_by_user_id"],
        unique=False,
    )
    op.create_index(
        "ix_purchases_business_date",
        "purchases",
        ["business_id", "purchase_date"],
        unique=False,
    )
    op.create_index(
        "ix_purchases_business_status",
        "purchases",
        ["business_id", "status", "payment_status"],
        unique=False,
    )
    op.create_index(
        "uq_purchases_business_idempotency",
        "purchases",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )

    op.create_table(
        "purchase_items",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("purchase_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("product_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("product_name_snapshot", sa.String(length=180), nullable=False),
        sa.Column("sku_snapshot", sa.String(length=80), nullable=False),
        sa.Column("unit_snapshot", sa.String(length=20), nullable=False),
        sa.Column("quantity", sa.Numeric(14, 3), nullable=False),
        sa.Column("unit_cost", sa.Numeric(14, 2), nullable=False),
        sa.Column(
            "discount_amount", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column("tax_rate", sa.Numeric(6, 4), nullable=False, server_default="0.0000"),
        sa.Column("tax_amount", sa.Numeric(14, 2), nullable=False, server_default="0.00"),
        sa.Column("line_subtotal", sa.Numeric(14, 2), nullable=False),
        sa.Column("line_total", sa.Numeric(14, 2), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("quantity > 0", name="purchase_item_quantity_positive"),
        sa.CheckConstraint("unit_cost >= 0", name="purchase_item_unit_cost_non_negative"),
        sa.CheckConstraint(
            "discount_amount >= 0", name="purchase_item_discount_non_negative"
        ),
        sa.CheckConstraint("tax_rate >= 0", name="purchase_item_tax_rate_non_negative"),
        sa.CheckConstraint(
            "tax_amount >= 0", name="purchase_item_tax_amount_non_negative"
        ),
        sa.CheckConstraint(
            "line_subtotal >= 0", name="purchase_item_subtotal_non_negative"
        ),
        sa.CheckConstraint("line_total >= 0", name="purchase_item_total_non_negative"),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_purchase_items_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "purchase_id"],
            ["purchases.business_id", "purchases.id"],
            name="fk_purchase_items_same_business_purchase",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "product_id"],
            ["products.business_id", "products.id"],
            name="fk_purchase_items_same_business_product",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_purchase_items"),
    )
    op.create_index(
        "ix_purchase_items_business_id", "purchase_items", ["business_id"], unique=False
    )
    op.create_index(
        "ix_purchase_items_purchase_id", "purchase_items", ["purchase_id"], unique=False
    )
    op.create_index(
        "ix_purchase_items_product_id", "purchase_items", ["product_id"], unique=False
    )

    op.create_table(
        "purchase_payments",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("purchase_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("amount", sa.Numeric(14, 2), nullable=False),
        sa.Column(
            "payment_method", sa.String(length=30), nullable=False, server_default="cash"
        ),
        sa.Column("payment_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("reference_number", sa.String(length=100), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="posted"),
        sa.Column("idempotency_key", sa.String(length=100), nullable=True),
        sa.Column("recorded_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("reversed_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("reversed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("reversal_reason", sa.String(length=300), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("amount > 0", name="purchase_payment_amount_positive"),
        sa.CheckConstraint(
            "payment_method IN ('cash', 'bank_transfer', 'mobile_money', 'other')",
            name="purchase_payment_method_valid",
        ),
        sa.CheckConstraint(
            "status IN ('posted', 'reversed')",
            name="purchase_payment_record_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_purchase_payments_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "purchase_id"],
            ["purchases.business_id", "purchases.id"],
            name="fk_purchase_payments_same_business_purchase",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["recorded_by_user_id"],
            ["users.id"],
            name="fk_purchase_payments_recorded_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["reversed_by_user_id"],
            ["users.id"],
            name="fk_purchase_payments_reversed_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_purchase_payments"),
    )
    op.create_index(
        "ix_purchase_payments_business_id",
        "purchase_payments",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_purchase_payments_purchase_id",
        "purchase_payments",
        ["purchase_id"],
        unique=False,
    )
    op.create_index(
        "ix_purchase_payments_recorded_by_user_id",
        "purchase_payments",
        ["recorded_by_user_id"],
        unique=False,
    )
    op.create_index(
        "ix_purchase_payments_business_date",
        "purchase_payments",
        ["business_id", "payment_date"],
        unique=False,
    )
    op.create_index(
        "uq_purchase_payments_business_idempotency",
        "purchase_payments",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )

    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute(
            """
            DO $$
            BEGIN
                IF to_regprocedure('auth.uid()') IS NOT NULL THEN
                    ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.purchase_items ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.purchase_payments ENABLE ROW LEVEL SECURITY;

                    CREATE POLICY purchases_member_all ON public.purchases
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY purchase_items_member_all ON public.purchase_items
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY purchase_payments_member_all ON public.purchase_payments
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));
                END IF;
            END $$;
            """
        )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute(
            """
            DO $$
            BEGIN
                IF to_regprocedure('auth.uid()') IS NOT NULL THEN
                    DROP POLICY IF EXISTS purchase_payments_member_all ON public.purchase_payments;
                    DROP POLICY IF EXISTS purchase_items_member_all ON public.purchase_items;
                    DROP POLICY IF EXISTS purchases_member_all ON public.purchases;
                END IF;
            END $$;
            """
        )

    op.drop_index(
        "uq_purchase_payments_business_idempotency", table_name="purchase_payments"
    )
    op.drop_index("ix_purchase_payments_business_date", table_name="purchase_payments")
    op.drop_index(
        "ix_purchase_payments_recorded_by_user_id", table_name="purchase_payments"
    )
    op.drop_index("ix_purchase_payments_purchase_id", table_name="purchase_payments")
    op.drop_index("ix_purchase_payments_business_id", table_name="purchase_payments")
    op.drop_table("purchase_payments")

    op.drop_index("ix_purchase_items_product_id", table_name="purchase_items")
    op.drop_index("ix_purchase_items_purchase_id", table_name="purchase_items")
    op.drop_index("ix_purchase_items_business_id", table_name="purchase_items")
    op.drop_table("purchase_items")

    op.drop_index("uq_purchases_business_idempotency", table_name="purchases")
    op.drop_index("ix_purchases_business_status", table_name="purchases")
    op.drop_index("ix_purchases_business_date", table_name="purchases")
    op.drop_index("ix_purchases_created_by_user_id", table_name="purchases")
    op.drop_index("ix_purchases_supplier_id", table_name="purchases")
    op.drop_index("ix_purchases_business_id", table_name="purchases")
    op.drop_table("purchases")
