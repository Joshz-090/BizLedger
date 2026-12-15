"""Phase 2 Stage 2: Create sales, sale_items, and sale_payments tables.

Revision ID: 0005_sales
Revises: 0004_customers_suppliers
Create Date: 2026-06-01 00:05:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0005_sales"
down_revision: Union[str, Sequence[str], None] = "0004_customers_suppliers"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "sales",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("invoice_number", sa.String(length=40), nullable=False),
        sa.Column("customer_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("sale_date", sa.DateTime(timezone=True), nullable=False),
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
        sa.Column("completed_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("cancelled_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("cancelled_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("cancellation_reason", sa.String(length=300), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('draft', 'completed', 'cancelled')",
            name="sale_status_valid",
        ),
        sa.CheckConstraint(
            "payment_status IN ('unpaid', 'partial', 'paid', 'void')",
            name="sale_payment_status_valid",
        ),
        sa.CheckConstraint("subtotal >= 0", name="sale_subtotal_non_negative"),
        sa.CheckConstraint("discount_amount >= 0", name="sale_discount_non_negative"),
        sa.CheckConstraint("tax_rate >= 0", name="sale_tax_rate_non_negative"),
        sa.CheckConstraint("tax_amount >= 0", name="sale_tax_amount_non_negative"),
        sa.CheckConstraint("grand_total >= 0", name="sale_grand_total_non_negative"),
        sa.CheckConstraint("amount_paid >= 0", name="sale_amount_paid_non_negative"),
        sa.CheckConstraint(
            "outstanding_amount >= 0", name="sale_outstanding_non_negative"
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_sales_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "customer_id"],
            ["customers.business_id", "customers.id"],
            name="fk_sales_same_business_customer",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_sales_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["completed_by_user_id"],
            ["users.id"],
            name="fk_sales_completed_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["cancelled_by_user_id"],
            ["users.id"],
            name="fk_sales_cancelled_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_sales"),
        sa.UniqueConstraint("business_id", "id", name="uq_sales_business_id_id"),
        sa.UniqueConstraint(
            "business_id", "invoice_number", name="uq_sales_business_invoice_number"
        ),
    )
    op.create_index("ix_sales_business_id", "sales", ["business_id"], unique=False)
    op.create_index("ix_sales_customer_id", "sales", ["customer_id"], unique=False)
    op.create_index(
        "ix_sales_created_by_user_id", "sales", ["created_by_user_id"], unique=False
    )
    op.create_index("ix_sales_business_date", "sales", ["business_id", "sale_date"], unique=False)
    op.create_index(
        "ix_sales_business_status",
        "sales",
        ["business_id", "status", "payment_status"],
        unique=False,
    )
    op.create_index(
        "uq_sales_business_idempotency",
        "sales",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )

    op.create_table(
        "sale_items",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("sale_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("product_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("product_name_snapshot", sa.String(length=180), nullable=False),
        sa.Column("sku_snapshot", sa.String(length=80), nullable=False),
        sa.Column("unit_snapshot", sa.String(length=20), nullable=False),
        sa.Column("quantity", sa.Numeric(14, 3), nullable=False),
        sa.Column("unit_price", sa.Numeric(14, 2), nullable=False),
        sa.Column(
            "discount_amount", sa.Numeric(14, 2), nullable=False, server_default="0.00"
        ),
        sa.Column("tax_rate", sa.Numeric(6, 4), nullable=False, server_default="0.0000"),
        sa.Column("tax_amount", sa.Numeric(14, 2), nullable=False, server_default="0.00"),
        sa.Column("line_subtotal", sa.Numeric(14, 2), nullable=False),
        sa.Column("line_total", sa.Numeric(14, 2), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("quantity > 0", name="sale_item_quantity_positive"),
        sa.CheckConstraint("unit_price >= 0", name="sale_item_unit_price_non_negative"),
        sa.CheckConstraint("discount_amount >= 0", name="sale_item_discount_non_negative"),
        sa.CheckConstraint("tax_rate >= 0", name="sale_item_tax_rate_non_negative"),
        sa.CheckConstraint("tax_amount >= 0", name="sale_item_tax_amount_non_negative"),
        sa.CheckConstraint("line_subtotal >= 0", name="sale_item_subtotal_non_negative"),
        sa.CheckConstraint("line_total >= 0", name="sale_item_total_non_negative"),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_sale_items_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "sale_id"],
            ["sales.business_id", "sales.id"],
            name="fk_sale_items_same_business_sale",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "product_id"],
            ["products.business_id", "products.id"],
            name="fk_sale_items_same_business_product",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_sale_items"),
    )
    op.create_index("ix_sale_items_business_id", "sale_items", ["business_id"], unique=False)
    op.create_index("ix_sale_items_sale_id", "sale_items", ["sale_id"], unique=False)
    op.create_index("ix_sale_items_product_id", "sale_items", ["product_id"], unique=False)

    op.create_table(
        "sale_payments",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("sale_id", sa.Uuid(as_uuid=True), nullable=False),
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
        sa.CheckConstraint("amount > 0", name="sale_payment_amount_positive"),
        sa.CheckConstraint(
            "payment_method IN ('cash', 'bank_transfer', 'mobile_money', 'other')",
            name="sale_payment_method_valid",
        ),
        sa.CheckConstraint(
            "status IN ('posted', 'reversed')",
            name="sale_payment_record_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_sale_payments_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "sale_id"],
            ["sales.business_id", "sales.id"],
            name="fk_sale_payments_same_business_sale",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["recorded_by_user_id"],
            ["users.id"],
            name="fk_sale_payments_recorded_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["reversed_by_user_id"],
            ["users.id"],
            name="fk_sale_payments_reversed_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_sale_payments"),
    )
    op.create_index(
        "ix_sale_payments_business_id", "sale_payments", ["business_id"], unique=False
    )
    op.create_index("ix_sale_payments_sale_id", "sale_payments", ["sale_id"], unique=False)
    op.create_index(
        "ix_sale_payments_recorded_by_user_id",
        "sale_payments",
        ["recorded_by_user_id"],
        unique=False,
    )
    op.create_index(
        "ix_sale_payments_business_date",
        "sale_payments",
        ["business_id", "payment_date"],
        unique=False,
    )
    op.create_index(
        "uq_sale_payments_business_idempotency",
        "sale_payments",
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
                    ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.sale_items ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.sale_payments ENABLE ROW LEVEL SECURITY;

                    CREATE POLICY sales_member_all ON public.sales
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY sale_items_member_all ON public.sale_items
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY sale_payments_member_all ON public.sale_payments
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
                    DROP POLICY IF EXISTS sale_payments_member_all ON public.sale_payments;
                    DROP POLICY IF EXISTS sale_items_member_all ON public.sale_items;
                    DROP POLICY IF EXISTS sales_member_all ON public.sales;
                END IF;
            END $$;
            """
        )

    op.drop_index("uq_sale_payments_business_idempotency", table_name="sale_payments")
    op.drop_index("ix_sale_payments_business_date", table_name="sale_payments")
    op.drop_index("ix_sale_payments_recorded_by_user_id", table_name="sale_payments")
    op.drop_index("ix_sale_payments_sale_id", table_name="sale_payments")
    op.drop_index("ix_sale_payments_business_id", table_name="sale_payments")
    op.drop_table("sale_payments")

    op.drop_index("ix_sale_items_product_id", table_name="sale_items")
    op.drop_index("ix_sale_items_sale_id", table_name="sale_items")
    op.drop_index("ix_sale_items_business_id", table_name="sale_items")
    op.drop_table("sale_items")

    op.drop_index("uq_sales_business_idempotency", table_name="sales")
    op.drop_index("ix_sales_business_status", table_name="sales")
    op.drop_index("ix_sales_business_date", table_name="sales")
    op.drop_index("ix_sales_created_by_user_id", table_name="sales")
    op.drop_index("ix_sales_customer_id", table_name="sales")
    op.drop_index("ix_sales_business_id", table_name="sales")
    op.drop_table("sales")
