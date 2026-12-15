"""Phase 2 Stage 1: Create customers and suppliers tables and update RBAC permissions.

Revision ID: 0004_customers_suppliers
Revises: 0003_invitations_audit
Create Date: 2026-06-01 00:00:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.orm import Session

from app.database.seed import seed_roles_and_permissions

revision: str = "0004_customers_suppliers"
down_revision: Union[str, Sequence[str], None] = "0003_invitations_audit"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "customers",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=180), nullable=False),
        sa.Column("phone", sa.String(length=40), nullable=True),
        sa.Column("email", sa.String(length=320), nullable=True),
        sa.Column("address", sa.Text(), nullable=True),
        sa.Column(
            "customer_type",
            sa.String(length=20),
            nullable=False,
            server_default="individual",
        ),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "customer_type IN ('individual', 'organization')",
            name="customer_type_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_customers_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_customers_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_customers"),
        sa.UniqueConstraint("business_id", "id", name="uq_customers_business_id_id"),
    )
    op.create_index("ix_customers_business_id", "customers", ["business_id"], unique=False)
    op.create_index(
        "ix_customers_created_by_user_id", "customers", ["created_by_user_id"], unique=False
    )
    op.create_index(
        "ix_customers_business_active_name",
        "customers",
        ["business_id", "is_active", "name"],
        unique=False,
    )
    op.create_index(
        "uq_active_customer_phone_per_business",
        "customers",
        ["business_id", sa.text("lower(phone)")],
        unique=True,
        postgresql_where=sa.text("is_active = true AND phone IS NOT NULL AND phone <> ''"),
        sqlite_where=sa.text("is_active = 1 AND phone IS NOT NULL AND phone <> ''"),
    )

    op.create_table(
        "suppliers",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=180), nullable=False),
        sa.Column("contact_person", sa.String(length=150), nullable=True),
        sa.Column("phone", sa.String(length=40), nullable=True),
        sa.Column("email", sa.String(length=320), nullable=True),
        sa.Column("address", sa.Text(), nullable=True),
        sa.Column("tax_id", sa.String(length=80), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_suppliers_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_suppliers_created_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_suppliers"),
        sa.UniqueConstraint("business_id", "id", name="uq_suppliers_business_id_id"),
    )
    op.create_index("ix_suppliers_business_id", "suppliers", ["business_id"], unique=False)
    op.create_index(
        "ix_suppliers_created_by_user_id", "suppliers", ["created_by_user_id"], unique=False
    )
    op.create_index(
        "ix_suppliers_business_active_name",
        "suppliers",
        ["business_id", "is_active", "name"],
        unique=False,
    )
    op.create_index(
        "uq_active_supplier_phone_per_business",
        "suppliers",
        ["business_id", sa.text("lower(phone)")],
        unique=True,
        postgresql_where=sa.text("is_active = true AND phone IS NOT NULL AND phone <> ''"),
        sqlite_where=sa.text("is_active = 1 AND phone IS NOT NULL AND phone <> ''"),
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
        op.execute(
            """
            DO $$
            BEGIN
                IF to_regprocedure('auth.uid()') IS NOT NULL THEN
                    ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;

                    CREATE POLICY customers_member_all ON public.customers
                        FOR ALL USING (public.is_business_member(business_id))
                        WITH CHECK (public.is_business_member(business_id));

                    CREATE POLICY suppliers_member_all ON public.suppliers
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
                    DROP POLICY IF EXISTS suppliers_member_all ON public.suppliers;
                    DROP POLICY IF EXISTS customers_member_all ON public.customers;
                END IF;
            END $$;
            """
        )

    op.drop_index("uq_active_supplier_phone_per_business", table_name="suppliers")
    op.drop_index("ix_suppliers_business_active_name", table_name="suppliers")
    op.drop_index("ix_suppliers_created_by_user_id", table_name="suppliers")
    op.drop_index("ix_suppliers_business_id", table_name="suppliers")
    op.drop_table("suppliers")

    op.drop_index("uq_active_customer_phone_per_business", table_name="customers")
    op.drop_index("ix_customers_business_active_name", table_name="customers")
    op.drop_index("ix_customers_created_by_user_id", table_name="customers")
    op.drop_index("ix_customers_business_id", table_name="customers")
    op.drop_table("customers")
