"""Phase 8 Notifications, Preferences, and Performance Composite Indexes.

Revision ID: 0011_notifications_and_perf
Revises: 0010_sms_and_integrations
Create Date: 2026-12-15 14:00:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0011_notifications_and_perf"
down_revision: Union[str, Sequence[str], None] = "0010_sms_and_integrations"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "notifications",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("category", sa.String(length=40), nullable=False),
        sa.Column(
            "severity", sa.String(length=20), nullable=False, server_default="info"
        ),
        sa.Column("title", sa.String(length=160), nullable=False),
        sa.Column("message", sa.Text(), nullable=False),
        sa.Column("dedup_key", sa.String(length=160), nullable=True),
        sa.Column("target_type", sa.String(length=50), nullable=True),
        sa.Column("target_id", sa.String(length=80), nullable=True),
        sa.Column("is_read", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("read_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "category IN ('low_stock', 'payment_received', 'customer_debt', 'supplier_payable', 'sales_summary', 'agent_task', 'approval_request', 'sync_failure', 'system_alert')",
            name="notif_category_valid",
        ),
        sa.CheckConstraint(
            "severity IN ('info', 'warning', 'critical')",
            name="notif_severity_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_notif_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_notif_user",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_notifications"),
    )
    op.create_index(
        "uq_notif_biz_dedup",
        "notifications",
        ["business_id", "dedup_key"],
        unique=True,
        sqlite_where=sa.text("dedup_key IS NOT NULL"),
        postgresql_where=sa.text("dedup_key IS NOT NULL"),
    )
    op.create_index(
        "ix_notif_biz_read_created",
        "notifications",
        ["business_id", "is_read", "created_at"],
    )

    op.create_table(
        "notification_preferences",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("category", sa.String(length=40), nullable=False),
        sa.Column(
            "in_app_enabled", sa.Boolean(), nullable=False, server_default=sa.true()
        ),
        sa.Column(
            "email_enabled", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column(
            "push_enabled", sa.Boolean(), nullable=False, server_default=sa.true()
        ),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_notif_pref_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_notif_pref_user",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_notification_preferences"),
        sa.UniqueConstraint(
            "business_id", "user_id", "category", name="uq_notif_pref_biz_user_cat"
        ),
    )

    # Composite performance indexes for analytics, debt & stock queries
    op.create_index(
        "ix_sales_biz_status_date", "sales", ["business_id", "status", "sale_date"]
    )
    op.create_index(
        "ix_purchases_biz_status_date",
        "purchases",
        ["business_id", "status", "purchase_date"],
    )
    op.create_index(
        "ix_expenses_biz_status_date",
        "expense_records",
        ["business_id", "status", "expense_date"],
    )
    op.create_index(
        "ix_products_biz_arch_stock",
        "products",
        ["business_id", "is_archived", "current_stock"],
    )

    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        for tbl in ("notifications", "notification_preferences"):
            op.execute(f"ALTER TABLE {tbl} ENABLE ROW LEVEL SECURITY;")
            op.execute(
                f"CREATE POLICY tenant_isolation_policy ON {tbl} "
                f"USING (public.is_business_member(business_id)) "
                f"WITH CHECK (public.is_business_member(business_id));"
            )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        for tbl in ("notification_preferences", "notifications"):
            op.execute(f"DROP POLICY IF EXISTS tenant_isolation_policy ON {tbl};")

    op.drop_index("ix_products_biz_arch_stock", table_name="products")
    op.drop_index("ix_expenses_biz_status_date", table_name="expense_records")
    op.drop_index("ix_purchases_biz_status_date", table_name="purchases")
    op.drop_index("ix_sales_biz_status_date", table_name="sales")

    op.drop_table("notification_preferences")
    op.drop_index("ix_notif_biz_read_created", table_name="notifications")
    op.drop_index("uq_notif_biz_dedup", table_name="notifications")
    op.drop_table("notifications")
