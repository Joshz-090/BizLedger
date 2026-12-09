"""Initial Phase 1 schema, seed roles/permissions, ledger guards, and Supabase RLS.

Revision ID: 0001_initial_schema
Revises:
Create Date: 2026-12-07 22:00:00+00:00
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.orm import Session

from app.database.seed import seed_roles_and_permissions

revision: str = "0001_initial_schema"
down_revision: Union[str, Sequence[str], None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "users",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("auth_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("email", sa.String(length=320), nullable=False),
        sa.Column("full_name", sa.String(length=150), nullable=False),
        sa.Column("phone", sa.String(length=40), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("id", name="pk_users"),
        sa.UniqueConstraint("auth_user_id", name="uq_users_auth_user_id"),
        sa.UniqueConstraint("email", name="uq_users_email"),
    )
    op.create_index("ix_users_auth_user_id", "users", ["auth_user_id"], unique=True)
    op.create_index("ix_users_email", "users", ["email"], unique=True)

    op.create_table(
        "permissions",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("code", sa.String(length=100), nullable=False),
        sa.Column("description", sa.String(length=255), nullable=False),
        sa.PrimaryKeyConstraint("id", name="pk_permissions"),
        sa.UniqueConstraint("code", name="uq_permissions_code"),
    )

    op.create_table(
        "roles",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("code", sa.String(length=50), nullable=False),
        sa.Column("name", sa.String(length=100), nullable=False),
        sa.Column("description", sa.String(length=255), nullable=False),
        sa.Column("is_system", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.PrimaryKeyConstraint("id", name="pk_roles"),
        sa.UniqueConstraint("code", name="uq_roles_code"),
    )

    op.create_table(
        "role_permissions",
        sa.Column("role_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("permission_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["role_id"], ["roles.id"], name="fk_role_permissions_role_id_roles", ondelete="CASCADE"
        ),
        sa.ForeignKeyConstraint(
            ["permission_id"],
            ["permissions.id"],
            name="fk_role_permissions_permission_id_permissions",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("role_id", "permission_id", name="pk_role_permissions"),
    )

    op.create_table(
        "businesses",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=180), nullable=False),
        sa.Column("business_type", sa.String(length=100), nullable=False),
        sa.Column("phone", sa.String(length=40), nullable=True),
        sa.Column("email", sa.String(length=320), nullable=True),
        sa.Column("address", sa.Text(), nullable=True),
        sa.Column("city", sa.String(length=100), nullable=True),
        sa.Column("country", sa.String(length=100), nullable=False, server_default="Ethiopia"),
        sa.Column("default_currency", sa.String(length=3), nullable=False, server_default="ETB"),
        sa.Column(
            "allow_negative_stock", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column("owner_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("length(default_currency) = 3", name="currency_len_3"),
        sa.ForeignKeyConstraint(
            ["owner_user_id"],
            ["users.id"],
            name="fk_businesses_owner_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_businesses"),
    )
    op.create_index("ix_businesses_owner_user_id", "businesses", ["owner_user_id"], unique=False)

    op.create_table(
        "business_memberships",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("role_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="active"),
        sa.Column("invited_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('active', 'invited', 'suspended')",
            name="membership_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_business_memberships_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_business_memberships_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["role_id"],
            ["roles.id"],
            name="fk_business_memberships_role_id_roles",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["invited_by_user_id"],
            ["users.id"],
            name="fk_business_memberships_invited_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_business_memberships"),
        sa.UniqueConstraint("business_id", "user_id", name="uq_business_membership_user"),
    )
    op.create_index(
        "ix_business_memberships_business_id", "business_memberships", ["business_id"], unique=False
    )
    op.create_index(
        "ix_business_memberships_user_id", "business_memberships", ["user_id"], unique=False
    )
    op.create_index(
        "ix_business_memberships_user_status",
        "business_memberships",
        ["user_id", "status"],
        unique=False,
    )

    op.create_table(
        "product_categories",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("is_archived", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_product_categories_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_product_categories"),
    )
    op.create_index(
        "ix_product_categories_business_id", "product_categories", ["business_id"], unique=False
    )
    op.create_index(
        "ix_product_categories_business_archived",
        "product_categories",
        ["business_id", "is_archived"],
        unique=False,
    )
    op.create_index(
        "uq_active_category_name_per_business",
        "product_categories",
        ["business_id", sa.text("lower(name)")],
        unique=True,
        postgresql_where=sa.text("is_archived = false"),
        sqlite_where=sa.text("is_archived = 0"),
    )

    op.create_table(
        "products",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("category_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("name", sa.String(length=180), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("sku", sa.String(length=80), nullable=False),
        sa.Column("barcode", sa.String(length=120), nullable=True),
        sa.Column("unit", sa.String(length=20), nullable=False, server_default="piece"),
        sa.Column(
            "purchase_cost", sa.Numeric(precision=14, scale=2), nullable=False, server_default="0.00"
        ),
        sa.Column(
            "selling_price", sa.Numeric(precision=14, scale=2), nullable=False, server_default="0.00"
        ),
        sa.Column(
            "min_stock_threshold",
            sa.Numeric(precision=14, scale=3),
            nullable=False,
            server_default="0.000",
        ),
        sa.Column(
            "current_stock",
            sa.Numeric(precision=14, scale=3),
            nullable=False,
            server_default="0.000",
        ),
        sa.Column("is_archived", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "unit IN ('piece', 'kg', 'g', 'l', 'ml', 'box', 'packet', 'carton')",
            name="product_unit_valid",
        ),
        sa.CheckConstraint("purchase_cost >= 0", name="purchase_cost_non_negative"),
        sa.CheckConstraint("selling_price >= 0", name="selling_price_non_negative"),
        sa.CheckConstraint(
            "min_stock_threshold >= 0", name="min_stock_non_negative"
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_products_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["category_id"],
            ["product_categories.id"],
            name="fk_products_category_id_product_categories",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_products"),
        sa.UniqueConstraint("business_id", "sku", name="uq_products_business_sku"),
    )
    op.create_index("ix_products_business_id", "products", ["business_id"], unique=False)
    op.create_index("ix_products_category_id", "products", ["category_id"], unique=False)
    op.create_index(
        "ix_products_business_archived_name",
        "products",
        ["business_id", "is_archived", "name"],
        unique=False,
    )
    op.create_index(
        "ix_products_business_barcode",
        "products",
        ["business_id", "barcode"],
        unique=False,
        postgresql_where=sa.text("barcode IS NOT NULL"),
        sqlite_where=sa.text("barcode IS NOT NULL"),
    )

    op.create_table(
        "inventory_movements",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("product_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("movement_type", sa.String(length=32), nullable=False),
        sa.Column("quantity_delta", sa.Numeric(precision=14, scale=3), nullable=False),
        sa.Column("quantity_before", sa.Numeric(precision=14, scale=3), nullable=False),
        sa.Column("quantity_after", sa.Numeric(precision=14, scale=3), nullable=False),
        sa.Column("unit_cost", sa.Numeric(precision=14, scale=2), nullable=True),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("reference_type", sa.String(length=50), nullable=True),
        sa.Column("reference_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("idempotency_key", sa.String(length=120), nullable=True),
        sa.Column("performed_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "movement_type IN ('opening_stock', 'adjustment_in', 'adjustment_out', 'sale', "
            "'purchase', 'sale_return', 'purchase_return', 'transfer_in', 'transfer_out')",
            name="movement_type_valid",
        ),
        sa.CheckConstraint("quantity_delta <> 0", name="quantity_delta_nonzero"),
        sa.CheckConstraint(
            "unit_cost IS NULL OR unit_cost >= 0",
            name="unit_cost_non_negative",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_inventory_movements_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["product_id"],
            ["products.id"],
            name="fk_inventory_movements_product_id_products",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["performed_by_user_id"],
            ["users.id"],
            name="fk_inventory_movements_performed_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_inventory_movements"),
    )
    op.create_index(
        "ix_inventory_movements_business_id", "inventory_movements", ["business_id"], unique=False
    )
    op.create_index(
        "ix_inventory_movements_product_id", "inventory_movements", ["product_id"], unique=False
    )
    op.create_index(
        "ix_inventory_movements_performed_by_user_id",
        "inventory_movements",
        ["performed_by_user_id"],
        unique=False,
    )
    op.create_index(
        "ix_inventory_movements_created_at", "inventory_movements", ["created_at"], unique=False
    )
    op.create_index(
        "ix_inventory_movements_business_product_created",
        "inventory_movements",
        ["business_id", "product_id", "created_at"],
        unique=False,
    )
    op.create_index(
        "uq_inventory_movements_business_idempotency",
        "inventory_movements",
        ["business_id", "idempotency_key"],
        unique=True,
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
    )

    bind = op.get_bind()
    session = Session(bind=bind)
    try:
        seed_roles_and_permissions(session)
        session.commit()
    except Exception:
        session.rollback()
        raise

    if bind.dialect.name == "postgresql":
        # Append-only guard for inventory_movements
        op.execute(
            """
            CREATE OR REPLACE FUNCTION prevent_inventory_movement_mutation()
            RETURNS trigger AS $$
            BEGIN
                RAISE EXCEPTION 'inventory_movements is append-only and cannot be modified or deleted';
            END;
            $$ LANGUAGE plpgsql;

            CREATE TRIGGER trg_inventory_movements_immutable
            BEFORE UPDATE OR DELETE ON inventory_movements
            FOR EACH ROW
            EXECUTE FUNCTION prevent_inventory_movement_mutation();
            """
        )

        # Supabase Row Level Security (applied when Supabase auth.uid() exists)
        op.execute(
            """
            DO $$
            BEGIN
                IF to_regprocedure('auth.uid()') IS NOT NULL THEN
                    CREATE OR REPLACE FUNCTION public.is_business_member(target_business_id uuid)
                    RETURNS boolean
                    LANGUAGE sql
                    STABLE
                    SECURITY DEFINER
                    SET search_path = public
                    AS $fn$
                        SELECT EXISTS (
                            SELECT 1
                            FROM public.business_memberships bm
                            JOIN public.users u ON u.id = bm.user_id
                            WHERE bm.business_id = target_business_id
                              AND bm.status = 'active'
                              AND u.auth_user_id = auth.uid()
                        );
                    $fn$;

                    ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.businesses ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.business_memberships ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.product_categories ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.inventory_movements ENABLE ROW LEVEL SECURITY;

                    CREATE POLICY users_self_select ON public.users
                        FOR SELECT USING (auth_user_id = auth.uid());

                    CREATE POLICY businesses_member_select ON public.businesses
                        FOR SELECT USING (public.is_business_member(id));

                    CREATE POLICY memberships_member_select ON public.business_memberships
                        FOR SELECT USING (public.is_business_member(business_id));

                    CREATE POLICY categories_member_all ON public.product_categories
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY products_member_all ON public.products
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY movements_member_select ON public.inventory_movements
                        FOR SELECT USING (public.is_business_member(business_id));

                    CREATE POLICY movements_member_insert ON public.inventory_movements
                        FOR INSERT WITH CHECK (public.is_business_member(business_id));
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
                    DROP POLICY IF EXISTS movements_member_insert ON public.inventory_movements;
                    DROP POLICY IF EXISTS movements_member_select ON public.inventory_movements;
                    DROP POLICY IF EXISTS products_member_all ON public.products;
                    DROP POLICY IF EXISTS categories_member_all ON public.product_categories;
                    DROP POLICY IF EXISTS memberships_member_select ON public.business_memberships;
                    DROP POLICY IF EXISTS businesses_member_select ON public.businesses;
                    DROP POLICY IF EXISTS users_self_select ON public.users;
                    DROP FUNCTION IF EXISTS public.is_business_member(uuid);
                END IF;
            END $$;
            DROP TRIGGER IF EXISTS trg_inventory_movements_immutable ON inventory_movements;
            DROP FUNCTION IF EXISTS prevent_inventory_movement_mutation();
            """
        )

    op.drop_table("inventory_movements")
    op.drop_table("products")
    op.drop_table("product_categories")
    op.drop_table("business_memberships")
    op.drop_table("businesses")
    op.drop_table("role_permissions")
    op.drop_table("roles")
    op.drop_table("permissions")
    op.drop_table("users")
