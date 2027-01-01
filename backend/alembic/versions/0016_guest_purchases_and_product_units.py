"""Allow nullable supplier_id on purchases (guest purchases) and add number/unitless product units.

Revision ID: 0016_guest_purchases_units
Revises: 0015_performance_indexes
Create Date: 2027-01-01 14:05:00.000000
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0016_guest_purchases_units"
down_revision: Union[str, Sequence[str], None] = "0015_performance_indexes"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

_OLD_UNIT_SQL = (
    "unit IN ('piece', 'kg', 'g', 'l', 'ml', 'box', 'packet', 'carton')"
)
_NEW_UNIT_SQL = (
    "unit IN ('piece', 'kg', 'g', 'l', 'ml', 'box', 'packet', 'carton', 'number', 'unitless')"
)


def upgrade() -> None:
    with op.batch_alter_table("purchases") as batch_op:
        batch_op.alter_column(
            "supplier_id",
            existing_type=sa.Uuid(as_uuid=True),
            nullable=True,
        )

    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_constraint("product_unit_valid", type_="check")
        batch_op.create_check_constraint("product_unit_valid", _NEW_UNIT_SQL)


def downgrade() -> None:
    with op.batch_alter_table("products") as batch_op:
        batch_op.drop_constraint("product_unit_valid", type_="check")
        batch_op.create_check_constraint("product_unit_valid", _OLD_UNIT_SQL)

    with op.batch_alter_table("purchases") as batch_op:
        batch_op.alter_column(
            "supplier_id",
            existing_type=sa.Uuid(as_uuid=True),
            nullable=False,
        )
