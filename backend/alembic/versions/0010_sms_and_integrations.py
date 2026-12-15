"""Phase 7 SMS Intelligence and Smart Integrations schema.

Revision ID: 0010_sms_and_integrations
Revises: 0009_ai_assistant
Create Date: 2026-12-15 12:00:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0010_sms_and_integrations"
down_revision: Union[str, Sequence[str], None] = "0009_ai_assistant"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "sms_processing_sources",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("source_type", sa.String(length=40), nullable=False),
        sa.Column("is_enabled", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column(
            "consent_granted", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column("consent_granted_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("consent_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column(
            "retention_days", sa.Integer(), nullable=False, server_default="90"
        ),
        sa.Column("filter_otp", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column(
            "auto_detect_duplicates",
            sa.Boolean(),
            nullable=False,
            server_default=sa.true(),
        ),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "source_type IN ('manual_paste', 'share_sheet', 'csv_import', 'provider_webhook', 'android_sms_limited')",
            name="sms_source_type_valid",
        ),
        sa.CheckConstraint(
            "retention_days >= 1 AND retention_days <= 3650",
            name="sms_retention_days_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_sms_source_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["consent_by_user_id"],
            ["users.id"],
            name="fk_sms_source_user",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_sms_processing_sources"),
        sa.UniqueConstraint(
            "business_id", "source_type", name="uq_sms_source_biz_type"
        ),
        sa.UniqueConstraint("business_id", "id", name="uq_sms_source_biz_id"),
    )

    op.create_table(
        "transaction_message_candidates",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("source_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("submitted_by_user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("input_method", sa.String(length=40), nullable=False),
        sa.Column("message_hash", sa.String(length=64), nullable=False),
        sa.Column("sanitized_preview", sa.String(length=400), nullable=False),
        sa.Column("sender_label", sa.String(length=120), nullable=True),
        sa.Column(
            "status", sa.String(length=20), nullable=False, server_default="pending"
        ),
        sa.Column(
            "is_otp_filtered", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column("received_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('pending', 'confirmed', 'rejected', 'duplicate', 'ignored_otp')",
            name="tx_cand_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_tx_cand_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["submitted_by_user_id"],
            ["users.id"],
            name="fk_tx_cand_user",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "source_id"],
            ["sms_processing_sources.business_id", "sms_processing_sources.id"],
            name="fk_tx_cand_source_tenant",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_transaction_message_candidates"),
        sa.UniqueConstraint("business_id", "id", name="uq_tx_candidate_biz_id"),
    )
    op.create_index(
        "ix_tx_cand_biz_status_created",
        "transaction_message_candidates",
        ["business_id", "status", "created_at"],
    )
    op.create_index(
        "ix_tx_cand_biz_hash",
        "transaction_message_candidates",
        ["business_id", "message_hash"],
    )

    op.create_table(
        "transaction_detection_results",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("candidate_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column(
            "is_financial_transaction",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
        sa.Column(
            "transaction_category",
            sa.String(length=40),
            nullable=False,
            server_default="unknown",
        ),
        sa.Column(
            "direction", sa.String(length=20), nullable=False, server_default="unknown"
        ),
        sa.Column("amount", sa.Numeric(14, 2), nullable=True),
        sa.Column("fee_amount", sa.Numeric(14, 2), nullable=True),
        sa.Column("currency", sa.String(length=3), nullable=True),
        sa.Column("counterparty_name", sa.String(length=160), nullable=True),
        sa.Column("account_hint", sa.String(length=80), nullable=True),
        sa.Column("provider_name", sa.String(length=80), nullable=True),
        sa.Column("transaction_reference", sa.String(length=120), nullable=True),
        sa.Column("transaction_date", sa.DateTime(timezone=True), nullable=True),
        sa.Column("description", sa.String(length=300), nullable=True),
        sa.Column(
            "confidence_score",
            sa.Numeric(5, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column(
            "parser_method",
            sa.String(length=30),
            nullable=False,
            server_default="deterministic",
        ),
        sa.Column("duplicate_warning", sa.String(length=300), nullable=True),
        sa.Column("duplicate_of_candidate_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column(
            "duplicate_of_record_type", sa.String(length=40), nullable=True
        ),
        sa.Column("duplicate_of_record_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("confirmed_action_type", sa.String(length=40), nullable=True),
        sa.Column("confirmed_record_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("confirmed_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("confirmed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("rejection_reason", sa.String(length=300), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "transaction_category IN ('customer_payment', 'supplier_payment', 'bank_transfer', 'mobile_money_transaction', 'bank_deposit', 'bank_withdrawal', 'transaction_fee', 'unknown')",
            name="tx_detect_category_valid",
        ),
        sa.CheckConstraint(
            "direction IN ('inflow', 'outflow', 'transfer', 'fee', 'unknown')",
            name="tx_detect_direction_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "candidate_id"],
            [
                "transaction_message_candidates.business_id",
                "transaction_message_candidates.id",
            ],
            name="fk_tx_detect_cand_tenant",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["confirmed_by_user_id"],
            ["users.id"],
            name="fk_tx_detect_conf_user",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_transaction_detection_results"),
        sa.UniqueConstraint("candidate_id", name="uq_tx_detection_candidate"),
    )
    op.create_index(
        "ix_tx_detect_biz_ref",
        "transaction_detection_results",
        ["business_id", "transaction_reference"],
    )

    op.create_table(
        "transaction_match_suggestions",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("candidate_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("match_type", sa.String(length=40), nullable=False),
        sa.Column("target_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("target_label", sa.String(length=200), nullable=False),
        sa.Column("outstanding_amount", sa.Numeric(14, 2), nullable=True),
        sa.Column(
            "confidence_score",
            sa.Numeric(5, 2),
            nullable=False,
            server_default="0.00",
        ),
        sa.Column("reason", sa.String(length=250), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["business_id", "candidate_id"],
            [
                "transaction_message_candidates.business_id",
                "transaction_message_candidates.id",
            ],
            name="fk_tx_match_cand_tenant",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_transaction_match_suggestions"),
    )
    op.create_index(
        "ix_tx_match_cand", "transaction_match_suggestions", ["candidate_id"]
    )

    op.create_table(
        "integration_providers",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("code", sa.String(length=50), nullable=False),
        sa.Column("name", sa.String(length=120), nullable=False),
        sa.Column("category", sa.String(length=40), nullable=False),
        sa.Column(
            "is_sandbox_supported", sa.Boolean(), nullable=False, server_default=sa.true()
        ),
        sa.Column(
            "is_live_supported", sa.Boolean(), nullable=False, server_default=sa.false()
        ),
        sa.Column(
            "capabilities_json", sa.Text(), nullable=False, server_default="[]"
        ),
        sa.Column("limitations_note", sa.Text(), nullable=False, server_default=""),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("id", name="pk_integration_providers"),
        sa.UniqueConstraint("code", name="uq_integration_provider_code"),
    )

    op.create_table(
        "business_integrations",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("provider_code", sa.String(length=50), nullable=False),
        sa.Column("display_name", sa.String(length=120), nullable=False),
        sa.Column(
            "environment", sa.String(length=20), nullable=False, server_default="sandbox"
        ),
        sa.Column(
            "status", sa.String(length=20), nullable=False, server_default="inactive"
        ),
        sa.Column("encrypted_config_json", sa.Text(), nullable=True),
        sa.Column("masked_config_summary", sa.Text(), nullable=True),
        sa.Column("webhook_secret_hash", sa.String(length=128), nullable=True),
        sa.Column("last_synced_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "environment IN ('sandbox', 'production')", name="biz_int_env_valid"
        ),
        sa.CheckConstraint(
            "status IN ('inactive', 'active', 'error')", name="biz_int_status_valid"
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_biz_int_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_biz_int_user",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_business_integrations"),
        sa.UniqueConstraint(
            "business_id", "provider_code", name="uq_biz_integration_provider"
        ),
        sa.UniqueConstraint("business_id", "id", name="uq_biz_integration_id"),
    )

    op.create_table(
        "integration_events",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("integration_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("provider_code", sa.String(length=50), nullable=False),
        sa.Column("external_event_id", sa.String(length=120), nullable=False),
        sa.Column("event_type", sa.String(length=80), nullable=False),
        sa.Column(
            "signature_verified",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
        sa.Column("payload_json", sa.Text(), nullable=False),
        sa.Column(
            "status", sa.String(length=20), nullable=False, server_default="received"
        ),
        sa.Column("error_message", sa.String(length=400), nullable=True),
        sa.Column("processed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "status IN ('received', 'processed', 'duplicate', 'failed')",
            name="int_event_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_int_event_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "integration_id"],
            ["business_integrations.business_id", "business_integrations.id"],
            name="fk_int_event_biz_tenant",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_integration_events"),
        sa.UniqueConstraint(
            "business_id",
            "provider_code",
            "external_event_id",
            name="uq_int_event_idemp",
        ),
    )
    op.create_index(
        "ix_int_events_biz_created",
        "integration_events",
        ["business_id", "created_at"],
    )

    op.create_table(
        "integration_sync_logs",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("business_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("integration_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("direction", sa.String(length=20), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column(
            "records_processed", sa.Integer(), nullable=False, server_default="0"
        ),
        sa.Column(
            "records_failed", sa.Integer(), nullable=False, server_default="0"
        ),
        sa.Column("message", sa.String(length=400), nullable=False),
        sa.Column("created_by_user_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "direction IN ('import', 'export', 'webhook', 'sync')",
            name="int_sync_dir_valid",
        ),
        sa.CheckConstraint(
            "status IN ('success', 'partial', 'failed')",
            name="int_sync_status_valid",
        ),
        sa.ForeignKeyConstraint(
            ["business_id"],
            ["businesses.id"],
            name="fk_int_sync_biz",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["business_id", "integration_id"],
            ["business_integrations.business_id", "business_integrations.id"],
            name="fk_int_sync_biz_tenant",
            ondelete="SET NULL",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_int_sync_user",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_integration_sync_logs"),
    )
    op.create_index(
        "ix_int_sync_biz_created",
        "integration_sync_logs",
        ["business_id", "created_at"],
    )

    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        for tbl in (
            "sms_processing_sources",
            "transaction_message_candidates",
            "transaction_detection_results",
            "transaction_match_suggestions",
            "business_integrations",
            "integration_events",
            "integration_sync_logs",
        ):
            op.execute(f"ALTER TABLE {tbl} ENABLE ROW LEVEL SECURITY;")
            op.execute(
                f"CREATE POLICY tenant_isolation_policy ON {tbl} "
                f"USING (public.is_business_member(business_id)) "
                f"WITH CHECK (public.is_business_member(business_id));"
            )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        for tbl in (
            "integration_sync_logs",
            "integration_events",
            "business_integrations",
            "transaction_match_suggestions",
            "transaction_detection_results",
            "transaction_message_candidates",
            "sms_processing_sources",
        ):
            op.execute(f"DROP POLICY IF EXISTS tenant_isolation_policy ON {tbl};")

    op.drop_index("ix_int_sync_biz_created", table_name="integration_sync_logs")
    op.drop_table("integration_sync_logs")
    op.drop_index("ix_int_events_biz_created", table_name="integration_events")
    op.drop_table("integration_events")
    op.drop_table("business_integrations")
    op.drop_table("integration_providers")
    op.drop_index("ix_tx_match_cand", table_name="transaction_match_suggestions")
    op.drop_table("transaction_match_suggestions")
    op.drop_index("ix_tx_detect_biz_ref", table_name="transaction_detection_results")
    op.drop_table("transaction_detection_results")
    op.drop_index("ix_tx_cand_biz_hash", table_name="transaction_message_candidates")
    op.drop_index("ix_tx_cand_biz_status_created", table_name="transaction_message_candidates")
    op.drop_table("transaction_message_candidates")
    op.drop_table("sms_processing_sources")
