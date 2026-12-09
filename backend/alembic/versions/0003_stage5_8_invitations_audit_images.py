"""Stage 5-8 schema additions: business_invitations, audit_logs, products.image_url, and extended permissions.

Revision ID: 0003_stage5_8_invitations_audit_images
Revises: 0002_stage2_schema_refinements
Create Date: 2026-12-09 10:40:00+00:00
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.orm import Session

from app.database.seed import seed_roles_and_permissions

revision: str = "0003_invitations_audit"
down_revision: Union[str, Sequence[str], None] = "0002_stage2_schema_refinements"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "business_invitations",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("email", sa.String(length=320), nullable=False),
        sa.Column("role_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="pending"),
        sa.Column("token_hash", sa.String(length=64), nullable=False),
        sa.Column("invited_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("accepted_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("accepted_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('pending', 'accepted', 'revoked', 'expired')",
            name="invitation_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_business_invitations_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["role_id"],
            ["roles.id"],
            name="fk_business_invitations_role_id_roles",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["invited_by_user_id"],
            ["users.id"],
            name="fk_business_invitations_invited_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["accepted_by_user_id"],
            ["users.id"],
            name="fk_business_invitations_accepted_by_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_business_invitations"),
        sa.UniqueConstraint("token_hash", name="uq_business_invitations_token_hash"),
    )
    op.create_index(
        "ix_business_invitations_business_id",
        "business_invitations",
        ["business_id"],
        unique=False,
    )
    op.create_index(
        "ix_business_invitations_business_status",
        "business_invitations",
        ["business_id", "status"],
        unique=False,
    )
    op.create_index(
        "ix_business_invitations_email_status",
        "business_invitations",
        ["email", "status"],
        unique=False,
    )

    op.create_table(
        "audit_logs",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("actor_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("action", sa.String(length=100), nullable=False),
        sa.Column("target_type", sa.String(length=50), nullable=False),
        sa.Column("target_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("details_json", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_audit_logs_business_id_businesses",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["actor_user_id"],
            ["users.id"],
            name="fk_audit_logs_actor_user_id_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_audit_logs"),
    )
    op.create_index("ix_audit_logs_business_id", "audit_logs", ["business_id"], unique=False)
    op.create_index("ix_audit_logs_actor_user_id", "audit_logs", ["actor_user_id"], unique=False)
    op.create_index("ix_audit_logs_created_at", "audit_logs", ["created_at"], unique=False)
    op.create_index(
        "ix_audit_logs_business_created",
        "audit_logs",
        ["business_id", "created_at"],
        unique=False,
    )

    with op.batch_alter_table("products") as batch_op:
        batch_op.add_column(sa.Column("image_url", sa.String(length=500), nullable=True))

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
                    ALTER TABLE public.business_invitations ENABLE ROW LEVEL SECURITY;
                    ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

                    CREATE POLICY invitations_member_select ON public.business_invitations
                        FOR SELECT USING (public.is_business_member(business_id));

                    CREATE POLICY audit_logs_member_select ON public.audit_logs
                        FOR SELECT USING (public.is_business_member(business_id));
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
                    DROP POLICY IF EXISTS audit_logs_member_select ON public.audit_logs;
                    DROP POLICY IF EXISTS invitations_member_select ON public.business_invitations;
                END IF;
            END $$;
            """
        )

    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_column("image_url")

    op.drop_table("audit_logs")
    op.drop_table("business_invitations")
