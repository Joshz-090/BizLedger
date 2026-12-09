"""Stage 2 schema refinements: profile avatar, business timezone/description, nested categories, composite tenant FKs, and movement types.

Revision ID: 0002_stage2_schema_refinements
Revises: 0001_initial_schema
Create Date: 2026-12-09 10:15:00+00:00
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0002_stage2_schema_refinements"
down_revision: Union[str, Sequence[str], None] = "0001_initial_schema"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

_NEW_MOVEMENT_CHECK = (
    "movement_type IN ('opening_stock', 'stock_in', 'stock_out', 'adjustment_in', "
    "'adjustment_out', 'sale', 'purchase', 'sale_return', 'purchase_return', "
    "'transfer_in', 'transfer_out')"
)
_OLD_MOVEMENT_CHECK = (
    "movement_type IN ('opening_stock', 'adjustment_in', 'adjustment_out', 'sale', "
    "'purchase', 'sale_return', 'purchase_return', 'transfer_in', 'transfer_out')"
)


def upgrade() -> None:
    # 1. User avatar_url
    with op.batch_alter_table("users") as batch_op:
        batch_op.add_column(sa.Column("avatar_url", sa.String(length=500), nullable=True))

    # 2. Business description & timezone
    with op.batch_alter_table("businesses") as batch_op:
        batch_op.add_column(sa.Column("description", sa.Text(), nullable=True))
        batch_op.add_column(
            sa.Column(
                "timezone",
                sa.String(length=64),
                nullable=False,
                server_default="Africa/Addis_Ababa",
            )
        )

    # 3. Membership joined_at
    with op.batch_alter_table("business_memberships") as batch_op:
        batch_op.add_column(
            sa.Column("joined_at", sa.DateTime(timezone=True), nullable=True)
        )
    op.execute("UPDATE business_memberships SET joined_at = created_at WHERE joined_at IS NULL")

    # 4. Product categories: nested parent_category_id + same-business composite FK
    with op.batch_alter_table("product_categories") as batch_op:
        batch_op.add_column(
            sa.Column("parent_category_id", sa.Uuid(as_uuid=True), nullable=True)
        )
        batch_op.create_index(
            "ix_product_categories_parent_category_id",
            ["parent_category_id"],
            unique=False,
        )
        batch_op.create_unique_constraint(
            "uq_product_categories_business_id_id", ["business_id", "id"]
        )

    with op.batch_alter_table("product_categories") as batch_op:
        batch_op.create_foreign_key(
            "fk_product_categories_same_business_parent",
            "product_categories",
            ["business_id", "parent_category_id"],
            ["business_id", "id"],
            ondelete="RESTRICT",
        )
        batch_op.create_check_constraint(
            "category_not_self_parent",
            "parent_category_id IS NULL OR parent_category_id <> id",
        )

    # 5. Products: same-business category composite FK + case-insensitive SKU uniqueness
    with op.batch_alter_table("products") as batch_op:
        batch_op.create_unique_constraint("uq_products_business_id_id", ["business_id", "id"])
        batch_op.drop_constraint(
            "fk_products_category_id_product_categories", type_="foreignkey"
        )
        batch_op.create_foreign_key(
            "fk_products_same_business_category",
            "product_categories",
            ["business_id", "category_id"],
            ["business_id", "id"],
            ondelete="RESTRICT",
        )

    op.create_index(
        "uq_products_business_sku_lower",
        "products",
        ["business_id", sa.text("lower(sku)")],
        unique=True,
    )

    # 6. Inventory movements: notes, stock_in/stock_out types, same-business product composite FK
    with op.batch_alter_table("inventory_movements") as batch_op:
        batch_op.add_column(sa.Column("notes", sa.Text(), nullable=True))
        batch_op.drop_constraint(
            "fk_inventory_movements_product_id_products", type_="foreignkey"
        )
        batch_op.create_foreign_key(
            "fk_inventory_movements_same_business_product",
            "products",
            ["business_id", "product_id"],
            ["business_id", "id"],
            ondelete="RESTRICT",
        )
        batch_op.drop_constraint(
            op.f("ck_inventory_movements_movement_type_valid"), type_="check"
        )
        batch_op.create_check_constraint("movement_type_valid", _NEW_MOVEMENT_CHECK)


def downgrade() -> None:
    with op.batch_alter_table("inventory_movements") as batch_op:
        batch_op.drop_constraint(
            op.f("ck_inventory_movements_movement_type_valid"), type_="check"
        )
        batch_op.create_check_constraint("movement_type_valid", _OLD_MOVEMENT_CHECK)
        batch_op.drop_constraint(
            "fk_inventory_movements_same_business_product", type_="foreignkey"
        )
        batch_op.create_foreign_key(
            "fk_inventory_movements_product_id_products",
            "products",
            ["product_id"],
            ["id"],
            ondelete="RESTRICT",
        )
        batch_op.drop_column("notes")

    op.execute("DROP INDEX IF EXISTS uq_products_business_sku_lower")

    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_constraint("fk_products_same_business_category", type_="foreignkey")
        batch_op.create_foreign_key(
            "fk_products_category_id_product_categories",
            "product_categories",
            ["category_id"],
            ["id"],
            ondelete="RESTRICT",
        )
        batch_op.drop_constraint("uq_products_business_id_id", type_="unique")

    with op.batch_alter_table("product_categories") as batch_op:
        batch_op.drop_constraint(
            op.f("ck_product_categories_category_not_self_parent"), type_="check"
        )
        batch_op.drop_constraint(
            "fk_product_categories_same_business_parent", type_="foreignkey"
        )

    with op.batch_alter_table("product_categories") as batch_op:
        batch_op.drop_constraint("uq_product_categories_business_id_id", type_="unique")
        batch_op.drop_index("ix_product_categories_parent_category_id")
        batch_op.drop_column("parent_category_id")

    with op.batch_alter_table("business_memberships") as batch_op:
        batch_op.drop_column("joined_at")

    with op.batch_alter_table("businesses") as batch_op:
        batch_op.drop_column("timezone")
        batch_op.drop_column("description")

    with op.batch_alter_table("users") as batch_op:
        batch_op.drop_column("avatar_url")
