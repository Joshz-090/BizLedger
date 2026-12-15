"""Idempotent realistic Ethiopian SME demo data seeder executed via domain services."""

import argparse
from datetime import datetime, timedelta, timezone
from decimal import Decimal
import uuid

from sqlalchemy import func, select

from app.ai.proposal_service import AIProposalService
from app.database.seed import seed_roles_and_permissions
from app.database.session import get_session_factory
from app.models import Business, BusinessMembership, Product, ProductCategory, User
from app.permissions.constants import ROLES
from app.permissions.guard import BusinessContext
from app.schemas.ai import AIActionProposalCreateRequest
from app.schemas.business import BusinessCreateRequest
from app.schemas.catalog import CategoryCreateRequest, ProductCreateRequest
from app.schemas.finance import ExpenseCreateRequest, IncomeCreateRequest
from app.schemas.integrations import SmsSourceConfigUpdateRequest, SmsSubmitMessageRequest
from app.schemas.partners import CustomerCreateRequest, SupplierCreateRequest
from app.schemas.purchases import InitialPaymentInput as PurchasePayInput
from app.schemas.purchases import PurchaseCreateRequest, PurchaseItemInput
from app.schemas.sales import InitialPaymentInput as SalePayInput
from app.schemas.sales import SaleCreateRequest, SaleItemInput
from app.services.business_service import BusinessService
from app.services.category_service import CategoryService
from app.services.finance_service import FinanceService
from app.services.notification_service import NotificationService
from app.services.partner_service import CustomerService, SupplierService
from app.services.product_service import ProductService
from app.services.purchase_service import PurchaseService
from app.services.sale_service import SaleService
from app.services.sms_intelligence_service import SmsIntelligenceService


def seed_demo_business(*, email: str, business_name: str = "Abay Demo Trading") -> None:
    factory = get_session_factory()
    with factory() as db:
        seed_roles_and_permissions(db)
        db.commit()

        user = db.scalar(select(User).where(func.lower(User.email) == email.strip().lower()))
        if user is None:
            raise SystemExit(
                f"User '{email}' not found in public.users. Log in once via Supabase Auth first."
            )

        existing = db.scalar(
            select(Business)
            .join(BusinessMembership, BusinessMembership.business_id == Business.id)
            .where(
                BusinessMembership.user_id == user.id,
                Business.name == business_name,
                Business.is_active.is_(True),
            )
        )
        if existing is not None:
            prod_count = db.scalar(
                select(func.count(Product.id)).where(Product.business_id == existing.id)
            ) or 0
            if prod_count > 0:
                print(f"Demo business '{business_name}' (id={existing.id}) already seeded with {prod_count} products for {email}.")
                return
            biz = existing
        else:
            biz_resp = BusinessService.create_business(
                db,
                actor_user=user,
                payload=BusinessCreateRequest(
                    name=business_name,
                    business_type="Wholesale & Retail",
                    description="Demo Ethiopian FMCG, Coffee & Grains distributor seeded for live walkthroughs.",
                    phone="+251911223300",
                    email="sales@abaydemo.et",
                    address="Bole Medhanialem, House 142",
                    city="Addis Ababa",
                    country="Ethiopia",
                    default_currency="ETB",
                    timezone="Africa/Addis_Ababa",
                ),
            )
            biz = db.scalar(select(Business).where(Business.id == biz_resp.id))
        membership = db.scalar(
            select(BusinessMembership).where(
                BusinessMembership.business_id == biz.id,
                BusinessMembership.user_id == user.id,
            )
        )
        owner_perms = next(r.permissions for r in ROLES if r.code == "owner")
        ctx = BusinessContext(
            business=biz,
            membership=membership,
            role_code="owner",
            permissions=frozenset(owner_perms),
        )

        def _get_or_create_cat(name: str, desc: str) -> ProductCategory:
            row = db.scalar(
                select(ProductCategory).where(
                    ProductCategory.business_id == biz.id,
                    func.lower(ProductCategory.name) == name.lower(),
                )
            )
            if row is not None:
                return row
            return CategoryService.create_category(
                db, biz.id, CategoryCreateRequest(name=name, description=desc)
            )

        # 1. Categories
        cat_grains = _get_or_create_cat("Grains & Cereals", "Teff, lentils, and staples")
        cat_coffee = _get_or_create_cat("Beverages & Coffee", "Coffee beans and drinks")
        cat_oil = _get_or_create_cat("Cooking Essentials", "Oil, sugar, and pantry")

        # 2. Products (2 intentionally low-stock to showcase low-stock alerts & AI restock proposals)
        p_teff = ProductService.create_product(
            db,
            business=biz,
            actor_user=user,
            payload=ProductCreateRequest(
                name="White Magna Teff 50kg",
                sku="TEFF-50",
                category_id=cat_grains.id,
                unit="piece",
                purchase_cost=Decimal("4800.00"),
                selling_price=Decimal("5450.00"),
                min_stock_threshold=Decimal("5.000"),
                opening_stock=Decimal("24.000"),
                opening_stock_reason="Opening warehouse stock",
            ),
        )
        p_coffee = ProductService.create_product(
            db,
            business=biz,
            actor_user=user,
            payload=ProductCreateRequest(
                name="Yirgacheffe Roasted Coffee 1kg",
                sku="COF-1KG",
                category_id=cat_coffee.id,
                unit="kg",
                purchase_cost=Decimal("420.00"),
                selling_price=Decimal("650.00"),
                min_stock_threshold=Decimal("10.000"),
                opening_stock=Decimal("4.000"),
                opening_stock_reason="Opening roast batch",
            ),
        )
        p_oil = ProductService.create_product(
            db,
            business=biz,
            actor_user=user,
            payload=ProductCreateRequest(
                name="Sunflower Cooking Oil 5L",
                sku="OIL-5L",
                category_id=cat_oil.id,
                unit="piece",
                purchase_cost=Decimal("950.00"),
                selling_price=Decimal("1150.00"),
                min_stock_threshold=Decimal("8.000"),
                opening_stock=Decimal("30.000"),
                opening_stock_reason="Opening warehouse stock",
            ),
        )
        p_water = ProductService.create_product(
            db,
            business=biz,
            actor_user=user,
            payload=ProductCreateRequest(
                name="Bole Mineral Water 24x500ml",
                sku="WTR-24",
                category_id=cat_coffee.id,
                unit="carton",
                purchase_cost=Decimal("290.00"),
                selling_price=Decimal("380.00"),
                min_stock_threshold=Decimal("6.000"),
                opening_stock=Decimal("18.000"),
                opening_stock_reason="Opening warehouse stock",
            ),
        )
        p_lentils = ProductService.create_product(
            db,
            business=biz,
            actor_user=user,
            payload=ProductCreateRequest(
                name="Red Lentils (Misir)",
                sku="MISIR-KG",
                category_id=cat_grains.id,
                unit="kg",
                purchase_cost=Decimal("165.00"),
                selling_price=Decimal("210.00"),
                min_stock_threshold=Decimal("15.000"),
                opening_stock=Decimal("6.000"),
                opening_stock_reason="Opening stock",
            ),
        )
        p_sugar = ProductService.create_product(
            db,
            business=biz,
            actor_user=user,
            payload=ProductCreateRequest(
                name="Cane Sugar 1kg",
                sku="SUG-1KG",
                category_id=cat_oil.id,
                unit="packet",
                purchase_cost=Decimal("95.00"),
                selling_price=Decimal("125.00"),
                min_stock_threshold=Decimal("20.000"),
                opening_stock=Decimal("45.000"),
                opening_stock_reason="Opening warehouse stock",
            ),
        )

        # 3. Customers & Suppliers
        c_selam = CustomerService.create_customer(
            db,
            business=biz,
            actor_user=user,
            payload=CustomerCreateRequest(
                name="Selam Cafe PLC",
                phone="+251911203040",
                address="Bole Atlas, Addis Ababa",
                customer_type="organization",
                notes="Regular wholesale coffee & grain buyer",
            ),
        )
        c_addis = CustomerService.create_customer(
            db,
            business=biz,
            actor_user=user,
            payload=CustomerCreateRequest(
                name="Addis Bakery & Pastry",
                phone="+251913778899",
                address="Kazanchis",
                customer_type="organization",
            ),
        )
        CustomerService.create_customer(
            db,
            business=biz,
            actor_user=user,
            payload=CustomerCreateRequest(
                name="Dawit Bekele",
                phone="+251912334455",
                customer_type="individual",
            ),
        )

        s_adama = SupplierService.create_supplier(
            db,
            business=biz,
            actor_user=user,
            payload=SupplierCreateRequest(
                name="Adama Agro Union",
                contact_person="Tadesse Girma",
                phone="+251911887766",
                address="Adama",
            ),
        )
        s_kaffa = SupplierService.create_supplier(
            db,
            business=biz,
            actor_user=user,
            payload=SupplierCreateRequest(
                name="Kaffa Coffee Roasters",
                contact_person="Hanna Tesfaye",
                phone="+251914556677",
                address="Jimma Road",
            ),
        )

        now = datetime.now(timezone.utc)

        # 4. Purchases (1 received partial-paid creating AP, 1 open ordered PO)
        PurchaseService.create_purchase(
            db,
            business=biz,
            actor_user=user,
            payload=PurchaseCreateRequest(
                supplier_id=s_adama.id,
                purchase_date=now - timedelta(days=5),
                due_date=now + timedelta(days=10),
                status="received",
                notes="Weekly staple replenishment",
                items=[
                    PurchaseItemInput(product_id=p_teff.id, quantity=Decimal("5.000")),
                    PurchaseItemInput(product_id=p_oil.id, quantity=Decimal("10.000")),
                ],
                initial_payment=PurchasePayInput(
                    amount=Decimal("20000.00"),
                    payment_method="bank_transfer",
                    reference_number="CBE-PO-901",
                ),
            ),
        )
        PurchaseService.create_purchase(
            db,
            business=biz,
            actor_user=user,
            payload=PurchaseCreateRequest(
                supplier_id=s_kaffa.id,
                purchase_date=now - timedelta(days=1),
                due_date=now + timedelta(days=14),
                status="ordered",
                notes="Incoming Yirgacheffe batch",
                items=[
                    PurchaseItemInput(product_id=p_coffee.id, quantity=Decimal("20.000")),
                ],
            ),
        )

        # 5. Sales (Walk-in paid, Partial credit creating AR, Overdue unpaid AR)
        SaleService.create_sale(
            db,
            business=biz,
            actor_user=user,
            payload=SaleCreateRequest(
                sale_date=now - timedelta(days=3),
                status="completed",
                notes="Counter cash sale",
                items=[
                    SaleItemInput(product_id=p_oil.id, quantity=Decimal("4.000")),
                    SaleItemInput(product_id=p_water.id, quantity=Decimal("5.000")),
                ],
                initial_payment=SalePayInput(
                    amount=Decimal("6500.00"),
                    payment_method="cash",
                ),
            ),
        )
        SaleService.create_sale(
            db,
            business=biz,
            actor_user=user,
            payload=SaleCreateRequest(
                customer_id=c_selam.id,
                sale_date=now - timedelta(days=2),
                due_date=now + timedelta(days=7),
                status="completed",
                notes="Partial Telebirr deposit paid; balance ETB 8,350 due",
                items=[
                    SaleItemInput(product_id=p_teff.id, quantity=Decimal("3.000")),
                ],
                initial_payment=SalePayInput(
                    amount=Decimal("8000.00"),
                    payment_method="mobile_money",
                    reference_number="TB-772211",
                ),
            ),
        )
        SaleService.create_sale(
            db,
            business=biz,
            actor_user=user,
            payload=SaleCreateRequest(
                customer_id=c_addis.id,
                sale_date=now - timedelta(days=20),
                due_date=now - timedelta(days=5),
                status="completed",
                notes="Overdue credit invoice for overdue AR alert demo",
                items=[
                    SaleItemInput(product_id=p_sugar.id, quantity=Decimal("15.000")),
                    SaleItemInput(product_id=p_lentils.id, quantity=Decimal("4.000")),
                ],
            ),
        )

        # 6. Finance: Operating Expenses & Other Income
        exp_cats = FinanceService.list_expense_categories(db, biz)
        inc_cats = FinanceService.list_income_categories(db, biz)
        rent_cat = next((c for c in exp_cats if "rent" in c.name.lower()), exp_cats[0])
        util_cat = next((c for c in exp_cats if "util" in c.name.lower()), exp_cats[0])

        FinanceService.create_expense(
            db,
            business=biz,
            actor_user=user,
            payload=ExpenseCreateRequest(
                category_id=rent_cat.id,
                description="Bole Shop Monthly Rent",
                amount=Decimal("12000.00"),
                expense_date=now - timedelta(days=4),
                payment_method="bank_transfer",
                is_paid=True,
                status="posted",
            ),
        )
        FinanceService.create_expense(
            db,
            business=biz,
            actor_user=user,
            payload=ExpenseCreateRequest(
                category_id=util_cat.id,
                description="EEPCO Electricity Bill",
                amount=Decimal("850.00"),
                expense_date=now - timedelta(days=1),
                is_paid=False,
                status="posted",
            ),
        )
        FinanceService.create_income_record(
            db,
            business=biz,
            actor_user=user,
            payload=IncomeCreateRequest(
                category_id=inc_cats[0].id,
                description="Same-Day Delivery Fee Revenue",
                amount=Decimal("1500.00"),
                income_date=now - timedelta(days=1),
                payment_method="cash",
                status="posted",
            ),
        )

        # 7. Phase 6 AI Action Proposal (pending human review)
        AIProposalService.create_proposal(
            db,
            context=ctx,
            actor=user,
            payload=AIActionProposalCreateRequest(
                action_type="stock_adjustment",
                title="Restock Yirgacheffe Roasted Coffee 1kg (+12 kg)",
                rationale="Current stock (4.000 kg) is below minimum threshold (10.000 kg).",
                risk_level="medium",
                payload={
                    "product_id": str(p_coffee.id),
                    "direction": "in",
                    "movement_type": "stock_in",
                    "quantity": "12.000",
                    "reason": "AI restock proposal for low-stock item",
                },
            ),
        )

        # 8. Phase 7 SMS Intelligence (enable opt-in manual_paste + seed 2 Ethiopian transaction candidates)
        SmsIntelligenceService.update_source(
            db,
            business=biz,
            actor=user,
            source_type="manual_paste",
            payload=SmsSourceConfigUpdateRequest(is_enabled=True, consent_granted=True),
        )
        SmsIntelligenceService.submit_message(
            db,
            business=biz,
            actor=user,
            payload=SmsSubmitMessageRequest(
                input_method="manual_paste",
                sender_label="Telebirr",
                message_text=(
                    "Dear Customer, you have received ETB 8,350.00 from Selam Cafe PLC (251911203040) "
                    "on 15/12/2026. Transaction ID: TB99482716. Fee ETB 0.00."
                ),
            ),
        )
        SmsIntelligenceService.submit_message(
            db,
            business=biz,
            actor=user,
            payload=SmsSubmitMessageRequest(
                input_method="manual_paste",
                sender_label="CBE",
                message_text=(
                    "Your Account 1000123456789 has been debited with ETB 12,000.00. "
                    "Ref: FT26349AB881. Balance is ETB 48,200.00."
                ),
            ),
        )

        # 9. Phase 8 Notifications Scan
        NotificationService.evaluate_business_alerts(db, business=biz)

        print(f"Seeded demo business '{biz.name}' (id={biz.id}) cleanly for {email}!")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Seed realistic Ethiopian demo data into BizLedger")
    parser.add_argument("--email", required=True, help="Registered user email")
    parser.add_argument("--business-name", default="Abay Demo Trading", help="Demo business name")
    args = parser.parse_args()
    seed_demo_business(email=args.email, business_name=args.business_name)
