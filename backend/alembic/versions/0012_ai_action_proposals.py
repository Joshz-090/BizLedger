"""Phase 6 Agentic AI Action Proposals & Execution History.

Revision ID: 0012_ai_action_proposals
Revises: 0011_notifications_and_perf
Create Date: 2026-12-15 18:20:00.000000
"""

from typing import Sequence, Union
import uuid

from alembic import op
import sqlalchemy as sa

revision: str = "0012_ai_action_proposals"
down_revision: Union[str, Sequence[str], None] = "0011_notifications_and_perf"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "ai_action_proposals",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("conversation_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("requested_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("approved_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("action_type", sa.String(length=40), nullable=False),
        sa.Column("title", sa.String(length=180), nullable=False),
        sa.Column("rationale", sa.Text(), nullable=False),
        sa.Column(
            "risk_level", sa.String(length=20), nullable=False, server_default="medium"
        ),
        sa.Column("payload_json", sa.Text(), nullable=False),
        sa.Column("preview_json", sa.Text(), nullable=False, server_default="{}"),
        sa.Column(
            "status", sa.String(length=20), nullable=False, server_default="pending"
        ),
        sa.Column("idempotency_key", sa.String(length=120), nullable=True),
        sa.Column("rejection_reason", sa.String(length=500), nullable=True),
        sa.Column("result_summary", sa.String(length=500), nullable=True),
        sa.Column("result_reference_type", sa.String(length=50), nullable=True),
        sa.Column("result_reference_id", sa.String(length=80), nullable=True),
        sa.Column("approved_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("executed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "action_type IN ('stock_adjustment', 'expense_draft', 'purchase_draft')",
            name="ai_prop_action_type_valid",
        ),
        sa.CheckConstraint(
            "risk_level IN ('low', 'medium', 'high')",
            name="ai_prop_risk_valid",
        ),
        sa.CheckConstraint(
            "status IN ('pending', 'approved', 'rejected', 'executed', 'failed')",
            name="ai_prop_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_ai_prop_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "conversation_id"],
            ["ai_conversations.business_id", "ai_conversations.id"],
            name="fk_ai_prop_conv_tenant",
            ondelete="SET NULL",
        ),
        sa.ForeignKeyConstraint(
            ["requested_by_user_id"],
            ["users.id"],
            name="fk_ai_prop_req_user",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["approved_by_user_id"],
            ["users.id"],
            name="fk_ai_prop_app_user",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_ai_action_proposals"),
        sa.UniqueConstraint("business_id", "id", name="uq_ai_prop_biz_id"),
    )
    op.create_index(
        "uq_ai_prop_biz_idem",
        "ai_action_proposals",
        ["business_id", "idempotency_key"],
        unique=True,
        sqlite_where=sa.text("idempotency_key IS NOT NULL"),
        postgresql_where=sa.text("idempotency_key IS NOT NULL"),
    )
    op.create_index(
        "ix_ai_prop_biz_status_created",
        "ai_action_proposals",
        ["business_id", "status", "created_at"],
    )

    op.create_table(
        "ai_execution_history",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("proposal_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("executed_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("action_type", sa.String(length=40), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column("request_snapshot_json", sa.Text(), nullable=False),
        sa.Column("result_json", sa.Text(), nullable=True),
        sa.Column("error_message", sa.String(length=500), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('succeeded', 'failed')",
            name="ai_exec_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_ai_exec_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "proposal_id"],
            ["ai_action_proposals.business_id", "ai_action_proposals.id"],
            name="fk_ai_exec_prop_tenant",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["executed_by_user_id"],
            ["users.id"],
            name="fk_ai_exec_user",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_ai_execution_history"),
    )
    op.create_index(
        "ix_ai_exec_biz_created",
        "ai_execution_history",
        ["business_id", "created_at"],
    )

    bind = op.get_bind()
    # Seed Phase 6 permissions into existing DBs cleanly
    new_perms = [
        (
            str(uuid.uuid4()),
            "ai:propose",
            "Create AI action proposals awaiting human confirmation (no automatic execution)",
        ),
        (
            str(uuid.uuid4()),
            "ai:approve",
            "Approve, reject, and execute AI-proposed business actions",
        ),
    ]
    for pid, code, desc in new_perms:
        if bind.dialect.name == "postgresql":
            op.execute(
                sa.text(
                    "INSERT INTO permissions (id, code, description) "
                    "VALUES (CAST(:id AS uuid), :code, :desc) ON CONFLICT (code) DO NOTHING;"
                ).bindparams(id=pid, code=code, desc=desc)
            )
        else:
            op.execute(
                sa.text(
                    "INSERT OR IGNORE INTO permissions (id, code, description) "
                    "VALUES (:id, :code, :desc)"
                ).bindparams(id=pid, code=code, desc=desc)
            )

    role_perm_map = {
        "owner": ("ai:propose", "ai:approve"),
        "manager": ("ai:propose", "ai:approve"),
        "accountant": ("ai:propose",),
        "inventory_manager": ("ai:propose",),
    }
    for role_code, perm_codes in role_perm_map.items():
        for perm_code in perm_codes:
            if bind.dialect.name == "postgresql":
                op.execute(
                    sa.text(
                        "INSERT INTO role_permissions (role_id, permission_id) "
                        "SELECT r.id, p.id FROM roles r, permissions p "
                        "WHERE r.code = :rc AND p.code = :pc "
                        "ON CONFLICT DO NOTHING;"
                    ).bindparams(rc=role_code, pc=perm_code)
                )
            else:
                op.execute(
                    sa.text(
                        "INSERT OR IGNORE INTO role_permissions (role_id, permission_id) "
                        "SELECT r.id, p.id FROM roles r, permissions p "
                        "WHERE r.code = :rc AND p.code = :pc"
                    ).bindparams(rc=role_code, pc=perm_code)
                )

    if bind.dialect.name == "postgresql":
        for tbl in ("ai_action_proposals", "ai_execution_history"):
            op.execute(f"ALTER TABLE {tbl} ENABLE ROW LEVEL SECURITY;")
            op.execute(
                f"CREATE POLICY tenant_isolation_policy ON {tbl} "
                f"USING (public.is_business_member(business_id)) "
                f"WITH CHECK (public.is_business_member(business_id));"
            )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        for tbl in ("ai_execution_history", "ai_action_proposals"):
            op.execute(f"DROP POLICY IF EXISTS tenant_isolation_policy ON {tbl};")

    op.drop_index("ix_ai_exec_biz_created", table_name="ai_execution_history")
    op.drop_table("ai_execution_history")
    op.drop_index("ix_ai_prop_biz_status_created", table_name="ai_action_proposals")
    op.drop_index("uq_ai_prop_biz_idem", table_name="ai_action_proposals")
    op.drop_table("ai_action_proposals")
    op.execute(
        sa.text(
            "DELETE FROM permissions WHERE code IN ('ai:propose', 'ai:approve')"
        )
    )
