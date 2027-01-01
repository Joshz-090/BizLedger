"""Stage 2 tests: schema integrity, seeded roles, composite tenant FKs, ledger math, and Alembic migrations."""

from decimal import Decimal
import uuid

from alembic import command
from alembic.config import Config
import pytest
from sqlalchemy import create_engine, inspect, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.models import (
    Business,
    BusinessMembership,
    InventoryMovement,
    Product,
    ProductCategory,
    Role,
    User,
)
from app.permissions.constants import PERMISSIONS, ROLES
from app.services.inventory_service import InventoryService


def test_seeded_roles_and_permissions(db_session: Session) -> None:
    roles = {r.code: r for r in db_session.scalars(select(Role)).all()}
    assert set(roles.keys()) == {r.code for r in ROLES}

    owner_perm_codes = {p.code for p in roles["owner"].permissions}
    assert owner_perm_codes == {p.code for p in PERMISSIONS}

    cashier_perm_codes = {p.code for p in roles["cashier"].permissions}
    assert "product:read" in cashier_perm_codes
    assert "inventory:adjust" not in cashier_perm_codes


def test_alembic_upgrade_and_downgrade_roundtrip(tmp_path, monkeypatch) -> None:
    db_path = tmp_path / "alembic_roundtrip.db"
    monkeypatch.setenv("DATABASE_URL", f"sqlite:///{db_path}")

    from app.core.config import get_settings

    get_settings.cache_clear()
    alembic_cfg = Config("alembic.ini")
    command.upgrade(alembic_cfg, "head")

    engine = create_engine(f"sqlite:///{db_path}")
    inspector = inspect(engine)
    tables = set(inspector.get_table_names())
    assert {
        "users",
        "roles",
        "permissions",
        "role_permissions",
        "businesses",
        "business_memberships",
        "product_categories",
        "products",
        "inventory_movements",
    }.issubset(tables)

    business_cols = {c["name"] for c in inspector.get_columns("businesses")}
    assert {"description", "timezone"}.issubset(business_cols)
    category_cols = {c["name"] for c in inspector.get_columns("product_categories")}
    assert "parent_category_id" in category_cols
    movement_cols = {c["name"] for c in inspector.get_columns("inventory_movements")}
    assert "notes" in movement_cols
    product_cols = {c["name"] for c in inspector.get_columns("products")}
    assert "image_url" in product_cols
    assert {"business_invitations", "audit_logs"}.issubset(tables)
    assert {
        "customers",
        "suppliers",
        "sales",
        "sale_items",
        "sale_payments",
        "purchases",
        "purchase_items",
        "purchase_payments",
        "chart_of_accounts",
        "financial_periods",
        "journal_entries",
        "journal_entry_lines",
        "financial_accounts",
        "account_transfers",
        "income_categories",
        "income_records",
        "expense_categories",
        "expense_records",
        "expense_payments",
        "financial_adjustments",
        "ai_conversations",
        "ai_messages",
        "ai_usage_logs",
        "sms_processing_sources",
        "transaction_message_candidates",
        "transaction_detection_results",
        "transaction_match_suggestions",
        "integration_providers",
        "business_integrations",
        "integration_events",
        "integration_sync_logs",
        "notifications",
        "notification_preferences",
    }.issubset(tables)
    assert "weighted_avg_cost" in product_cols
    assert "due_date" in {c["name"] for c in inspector.get_columns("sales")}
    assert "cogs_amount" in {c["name"] for c in inspector.get_columns("sale_items")}
    assert "financial_account_id" in {c["name"] for c in inspector.get_columns("sale_payments")}

    # Verify every Alembic revision ID fits PostgreSQL alembic_version VARCHAR(32)
    from alembic.script import ScriptDirectory

    script_dir = ScriptDirectory.from_config(alembic_cfg)
    for rev in script_dir.walk_revisions():
        assert len(rev.revision) <= 32, f"Revision ID exceeds 32 chars: {rev.revision}"

    # Verify downgrade to 0001 and re-upgrade to head both work cleanly
    command.downgrade(alembic_cfg, "0001_initial_schema")
    command.upgrade(alembic_cfg, "head")

    engine.dispose()
    get_settings.cache_clear()


def test_duplicate_membership_and_cross_business_fk_blocked(db_session: Session) -> None:
    user1 = User(
        auth_user_id=uuid.uuid4(),
        email="u1@bizledger.et",
        full_name="Abebe Bikila",
        avatar_url="https://example.com/u1.png",
    )
    user2 = User(
        auth_user_id=uuid.uuid4(),
        email="u2@bizledger.et",
        full_name="Tigist Assefa",
    )
    db_session.add_all([user1, user2])
    db_session.flush()

    biz_a = Business(
        name="Addis Spice Trading",
        business_type="Retail",
        description="Wholesale & retail spices",
        owner_user_id=user1.id,
        default_currency="ETB",
        timezone="Africa/Addis_Ababa",
    )
    biz_b = Business(
        name="Hawassa Coffee Co",
        business_type="Cafe",
        owner_user_id=user2.id,
    )
    db_session.add_all([biz_a, biz_b])
    db_session.flush()

    owner_role = db_session.scalar(select(Role).where(Role.code == "owner"))
    manager_role = db_session.scalar(select(Role).where(Role.code == "manager"))
    assert owner_role is not None and manager_role is not None

    m1 = BusinessMembership(
        business_id=biz_a.id,
        user_id=user1.id,
        role_id=owner_role.id,
        status="active",
    )
    db_session.add(m1)
    db_session.commit()

    # Duplicate membership for same (business_id, user_id) must fail at DB level
    dup_member = BusinessMembership(
        business_id=biz_a.id,
        user_id=user1.id,
        role_id=manager_role.id,
        status="active",
    )
    db_session.add(dup_member)
    with pytest.raises(IntegrityError):
        db_session.flush()
    db_session.rollback()

    # Re-create clean categories in A and B
    cat_a = ProductCategory(business_id=biz_a.id, name="Spices")
    cat_b = ProductCategory(business_id=biz_b.id, name="Roasted Coffee")
    db_session.add_all([cat_a, cat_b])
    db_session.commit()

    # Nested category in same business succeeds
    sub_cat_a = ProductCategory(
        business_id=biz_a.id, parent_category_id=cat_a.id, name="Chili Blends"
    )
    db_session.add(sub_cat_a)
    db_session.commit()

    # Self-parenting category blocked by check constraint
    self_cat = ProductCategory(id=uuid.uuid4(), business_id=biz_a.id, name="Self")
    self_cat.parent_category_id = self_cat.id
    db_session.add(self_cat)
    with pytest.raises(IntegrityError):
        db_session.flush()
    db_session.rollback()

    # Cross-business product -> category blocked at DB level by composite FK
    cat_b_reloaded = db_session.scalar(
        select(ProductCategory).where(ProductCategory.name == "Roasted Coffee")
    )
    biz_a_reloaded = db_session.scalar(
        select(Business).where(Business.name == "Addis Spice Trading")
    )
    assert cat_b_reloaded is not None and biz_a_reloaded is not None

    cross_product = Product(
        business_id=biz_a_reloaded.id,
        category_id=cat_b_reloaded.id,
        name="Cross Tenant Violation",
        sku="CROSS-1",
        unit="kg",
    )
    db_session.add(cross_product)
    with pytest.raises(IntegrityError):
        db_session.flush()
    db_session.rollback()


def test_decimal_precision_restrict_and_ledger_reconciliation(db_session: Session) -> None:
    owner = User(
        auth_user_id=uuid.uuid4(),
        email="owner@bizledger.et",
        full_name="Abebe Bikila",
    )
    db_session.add(owner)
    db_session.flush()

    business = Business(
        name="Addis Spice Trading",
        business_type="Retail",
        owner_user_id=owner.id,
        default_currency="ETB",
    )
    db_session.add(business)
    db_session.flush()

    category = ProductCategory(business_id=business.id, name="Spices")
    db_session.add(category)
    db_session.flush()

    product = Product(
        business_id=business.id,
        category_id=category.id,
        name="Berbere Premium",
        sku="SPC-001",
        unit="kg",
        purchase_cost=Decimal("450.25"),
        selling_price=Decimal("620.50"),
        min_stock_threshold=Decimal("5.500"),
        current_stock=Decimal("10.250"),
    )
    db_session.add(product)
    db_session.flush()

    m1 = InventoryMovement(
        business_id=business.id,
        product_id=product.id,
        movement_type="opening_stock",
        quantity_delta=Decimal("12.750"),
        quantity_before=Decimal("0.000"),
        quantity_after=Decimal("12.750"),
        unit_cost=Decimal("450.25"),
        reason="Initial opening stock",
        notes="Batch #1",
        performed_by_user_id=owner.id,
    )
    m2 = InventoryMovement(
        business_id=business.id,
        product_id=product.id,
        movement_type="stock_out",
        quantity_delta=Decimal("-2.500"),
        quantity_before=Decimal("12.750"),
        quantity_after=Decimal("10.250"),
        reason="Sample pack dispatch",
        performed_by_user_id=owner.id,
    )
    db_session.add_all([m1, m2])
    db_session.commit()

    calculated_stock = InventoryService.calculate_stock_from_ledger(
        db_session, business.id, product.id
    )
    assert calculated_stock == Decimal("10.250")

    reloaded = db_session.get(Product, product.id)
    assert reloaded is not None
    assert reloaded.purchase_cost == Decimal("450.25")
    assert reloaded.selling_price == Decimal("620.50")
    assert reloaded.current_stock == calculated_stock

    # Deleting product with inventory movement must be blocked by ON DELETE RESTRICT
    db_session.delete(reloaded)
    with pytest.raises(IntegrityError):
        db_session.commit()
    db_session.rollback()


def test_invalid_product_unit_and_zero_movement_rejected(db_session: Session) -> None:
    owner = User(auth_user_id=uuid.uuid4(), email="u2@bizledger.et", full_name="Sara Tadesse")
    db_session.add(owner)
    db_session.flush()

    business = Business(
        name="Merkato Supply",
        business_type="Wholesale",
        owner_user_id=owner.id,
    )
    db_session.add(business)
    db_session.commit()

    bad_product = Product(
        business_id=business.id,
        name="Invalid Unit Item",
        sku="BAD-1",
        unit="gallon",
        purchase_cost=Decimal("10.00"),
        selling_price=Decimal("15.00"),
    )
    db_session.add(bad_product)
    with pytest.raises(IntegrityError):
        db_session.flush()
    db_session.rollback()

    good_product = Product(
        business_id=business.id,
        name="Valid Item",
        sku="GOOD-1",
        unit="piece",
        purchase_cost=Decimal("10.00"),
        selling_price=Decimal("15.00"),
    )
    db_session.add(good_product)
    db_session.flush()

    zero_movement = InventoryMovement(
        business_id=business.id,
        product_id=good_product.id,
        movement_type="adjustment_in",
        quantity_delta=Decimal("0.000"),
        quantity_before=Decimal("0.000"),
        quantity_after=Decimal("0.000"),
        reason="Invalid zero quantity",
        performed_by_user_id=owner.id,
    )
    db_session.add(zero_movement)
    with pytest.raises(IntegrityError):
        db_session.flush()
    db_session.rollback()


def test_phase2_cross_business_composite_fk_blocked(db_session: Session) -> None:
    from app.models import Customer, Sale

    owner = User(
        auth_user_id=uuid.uuid4(), email="fk_owner@bizledger.et", full_name="Owner"
    )
    db_session.add(owner)
    db_session.flush()

    biz_a = Business(name="Biz A", business_type="Retail", owner_user_id=owner.id)
    biz_b = Business(name="Biz B", business_type="Retail", owner_user_id=owner.id)
    db_session.add_all([biz_a, biz_b])
    db_session.flush()

    cust_b = Customer(business_id=biz_b.id, name="Customer B")
    db_session.add(cust_b)
    db_session.commit()

    cross_sale = Sale(
        business_id=biz_a.id,
        invoice_number="INV-00001",
        customer_id=cust_b.id,
        created_by_user_id=owner.id,
    )
    db_session.add(cross_sale)
    with pytest.raises(IntegrityError):
        db_session.flush()
    db_session.rollback()
