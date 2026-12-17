"""Ledger-based inventory service reusable across Phase 1 and future modules."""

from decimal import Decimal, ROUND_HALF_UP
import uuid

from sqlalchemy import case, func, select
from sqlalchemy.orm import Session, joinedload

from app.core.exceptions import (
    InsufficientStockError,
    NotFoundError,
    ValidationDomainError,
)
from app.models.business import Business
from app.models.catalog import Product, ProductCategory
from app.models.inventory import InventoryMovement
from app.models.user import User
from app.repositories.category_repository import CategoryRepository
from app.repositories.inventory_repository import InventoryRepository
from app.repositories.product_repository import ProductRepository
from app.schemas.catalog import ProductResponse
from app.schemas.inventory import (
    InventoryMovementResponse,
    InventorySummaryResponse,
    StockAdjustmentRequest,
)


def to_product_response(product: Product) -> ProductResponse:
    """Map ORM Product to ProductResponse with computed low-stock status."""
    current_stock = Decimal(product.current_stock)
    min_threshold = Decimal(product.min_stock_threshold)
    return ProductResponse(
        id=product.id,
        business_id=product.business_id,
        category_id=product.category_id,
        category_name=product.category.name if product.category else None,
        name=product.name,
        description=product.description,
        sku=product.sku,
        barcode=product.barcode,
        unit=product.unit,
        purchase_cost=Decimal(product.purchase_cost),
        weighted_avg_cost=Decimal(product.weighted_avg_cost),
        selling_price=Decimal(product.selling_price),
        min_stock_threshold=min_threshold,
        current_stock=current_stock,
        is_low_stock=current_stock <= min_threshold,
        image_url=product.image_url,
        is_archived=product.is_archived,
        created_at=product.created_at,
        updated_at=product.updated_at,
    )


def to_movement_response(movement: InventoryMovement) -> InventoryMovementResponse:
    """Map ORM InventoryMovement to InventoryMovementResponse."""
    return InventoryMovementResponse(
        id=movement.id,
        business_id=movement.business_id,
        product_id=movement.product_id,
        product_name=movement.product.name,
        product_sku=movement.product.sku,
        product_unit=movement.product.unit,
        movement_type=movement.movement_type,
        quantity_delta=Decimal(movement.quantity_delta),
        quantity_before=Decimal(movement.quantity_before),
        quantity_after=Decimal(movement.quantity_after),
        unit_cost=Decimal(movement.unit_cost) if movement.unit_cost is not None else None,
        reason=movement.reason,
        notes=movement.notes,
        reference_type=movement.reference_type,
        reference_id=movement.reference_id,
        idempotency_key=movement.idempotency_key,
        performed_by_user_id=movement.performed_by_user_id,
        performed_by_name=movement.performed_by.full_name or movement.performed_by.email,
        created_at=movement.created_at,
    )


class InventoryService:
    """Service managing immutable stock movements and stock balances."""

    @staticmethod
    def record_movement(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        product_id: uuid.UUID,
        movement_type: str,
        quantity_delta: Decimal,
        reason: str,
        notes: str | None = None,
        unit_cost: Decimal | None = None,
        reference_type: str | None = None,
        reference_id: uuid.UUID | None = None,
        idempotency_key: str | None = None,
        allow_archived_product: bool = False,
        auto_commit: bool = True,
    ) -> InventoryMovement:
        """Append a stock movement and atomically update product.current_stock."""
        if quantity_delta == Decimal("0"):
            raise ValidationDomainError("Quantity delta must be non-zero")

        if idempotency_key:
            existing = InventoryRepository.get_by_idempotency_key(
                db, business.id, idempotency_key
            )
            if existing is not None:
                return existing

        product = ProductRepository.get_by_id(
            db, business.id, product_id, for_update=True
        )
        if product is None:
            raise NotFoundError("Product not found in this business")

        if product.is_archived and not allow_archived_product:
            raise ValidationDomainError("Cannot record stock movements for an archived product")

        qty_before = Decimal(product.current_stock)
        qty_after = qty_before + Decimal(quantity_delta)

        if qty_after < Decimal("0") and not business.allow_negative_stock:
            raise InsufficientStockError(
                f"Insufficient stock for '{product.name}': available {qty_before}, requested change {quantity_delta}",
                details={
                    "product_id": str(product.id),
                    "available_stock": f"{qty_before:.3f}",
                    "requested_delta": f"{quantity_delta:.3f}",
                },
            )

        movement = InventoryMovement(
            business_id=business.id,
            product_id=product.id,
            movement_type=movement_type,
            quantity_delta=quantity_delta,
            quantity_before=qty_before,
            quantity_after=qty_after,
            unit_cost=unit_cost,
            reason=reason,
            notes=notes,
            reference_type=reference_type,
            reference_id=reference_id,
            idempotency_key=idempotency_key,
            performed_by_user_id=actor_user.id,
        )
        product.current_stock = qty_after

        if (
            Decimal(quantity_delta) > Decimal("0")
            and unit_cost is not None
            and movement_type in {"opening_stock", "stock_in", "purchase"}
        ):
            cost_in = Decimal(unit_cost).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
            if qty_before <= Decimal("0"):
                product.weighted_avg_cost = cost_in
            elif qty_after > Decimal("0"):
                old_wac = Decimal(product.weighted_avg_cost)
                if old_wac == Decimal("0"):
                    old_wac = Decimal(product.purchase_cost)
                total_value = (qty_before * old_wac) + (Decimal(quantity_delta) * cost_in)
                product.weighted_avg_cost = (total_value / qty_after).quantize(
                    Decimal("0.01"), rounding=ROUND_HALF_UP
                )

        InventoryRepository.add(db, movement)
        ProductRepository.save(db, product)

        if auto_commit:
            db.commit()
            db.refresh(movement)
            db.refresh(product)

        return movement

    @staticmethod
    def record_stock_in(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        product_id: uuid.UUID,
        quantity: Decimal,
        reason: str,
        movement_type: str = "stock_in",
        notes: str | None = None,
        unit_cost: Decimal | None = None,
        reference_type: str | None = None,
        reference_id: uuid.UUID | None = None,
        idempotency_key: str | None = None,
        auto_commit: bool = False,
    ) -> InventoryMovement:
        """Reusable service entry point for future purchases, returns, and stock-in."""
        if quantity <= Decimal("0"):
            raise ValidationDomainError("Incoming stock quantity must be positive")
        return InventoryService.record_movement(
            db,
            business=business,
            actor_user=actor_user,
            product_id=product_id,
            movement_type=movement_type,
            quantity_delta=quantity,
            reason=reason,
            notes=notes,
            unit_cost=unit_cost,
            reference_type=reference_type,
            reference_id=reference_id,
            idempotency_key=idempotency_key,
            auto_commit=auto_commit,
        )

    @staticmethod
    def record_stock_out(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        product_id: uuid.UUID,
        quantity: Decimal,
        reason: str,
        movement_type: str = "stock_out",
        notes: str | None = None,
        unit_cost: Decimal | None = None,
        reference_type: str | None = None,
        reference_id: uuid.UUID | None = None,
        idempotency_key: str | None = None,
        auto_commit: bool = False,
    ) -> InventoryMovement:
        """Reusable service entry point for future sales and stock-out."""
        if quantity <= Decimal("0"):
            raise ValidationDomainError("Outgoing stock quantity must be positive")
        return InventoryService.record_movement(
            db,
            business=business,
            actor_user=actor_user,
            product_id=product_id,
            movement_type=movement_type,
            quantity_delta=-quantity,
            reason=reason,
            notes=notes,
            unit_cost=unit_cost,
            reference_type=reference_type,
            reference_id=reference_id,
            idempotency_key=idempotency_key,
            auto_commit=auto_commit,
        )

    @staticmethod
    def adjust_stock(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: StockAdjustmentRequest,
    ) -> InventoryMovementResponse:
        """Record a manual stock adjustment, stock-in, or stock-out."""
        if payload.direction == "in":
            movement_type = payload.movement_type or "adjustment_in"
            signed_delta = payload.quantity
        else:
            movement_type = payload.movement_type or "adjustment_out"
            signed_delta = -payload.quantity

        movement = InventoryService.record_movement(
            db,
            business=business,
            actor_user=actor_user,
            product_id=payload.product_id,
            movement_type=movement_type,
            quantity_delta=signed_delta,
            reason=payload.reason,
            notes=payload.notes,
            unit_cost=payload.unit_cost,
            reference_type="manual_adjustment",
            idempotency_key=payload.idempotency_key,
            auto_commit=True,
        )
        _ = movement.product
        _ = movement.performed_by
        return to_movement_response(movement)

    @staticmethod
    def list_movements(
        db: Session,
        business_id: uuid.UUID,
        *,
        product_id: uuid.UUID | None = None,
        movement_type: str | None = None,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[InventoryMovementResponse], int]:
        movements, total = InventoryRepository.list_by_business(
            db,
            business_id,
            product_id=product_id,
            movement_type=movement_type,
            limit=limit,
            offset=offset,
        )
        return [to_movement_response(m) for m in movements], total

    @staticmethod
    def get_summary(db: Session, business: Business) -> InventorySummaryResponse:
        """Compute inventory overview metrics using SQL aggregates instead of loading all rows."""
        agg = db.execute(
            select(
                func.coalesce(
                    func.sum(case((Product.is_archived.is_(False), 1), else_=0)), 0
                ),
                func.coalesce(
                    func.sum(case((Product.is_archived.is_(True), 1), else_=0)), 0
                ),
                func.coalesce(
                    func.sum(
                        case(
                            (
                                (Product.is_archived.is_(False))
                                & (Product.current_stock <= 0),
                                1,
                            ),
                            else_=0,
                        )
                    ),
                    0,
                ),
                func.coalesce(
                    func.sum(
                        case(
                            (
                                (Product.is_archived.is_(False))
                                & (Product.current_stock <= Product.min_stock_threshold),
                                1,
                            ),
                            else_=0,
                        )
                    ),
                    0,
                ),
                func.coalesce(
                    func.sum(
                        case(
                            (Product.is_archived.is_(False), Product.current_stock),
                            else_=0,
                        )
                    ),
                    0,
                ),
                func.coalesce(
                    func.sum(
                        case(
                            (
                                (Product.is_archived.is_(False))
                                & (Product.current_stock > 0),
                                Product.current_stock
                                * case(
                                    (Product.weighted_avg_cost > 0, Product.weighted_avg_cost),
                                    else_=Product.purchase_cost,
                                ),
                            ),
                            else_=0,
                        )
                    ),
                    0,
                ),
            ).where(Product.business_id == business.id)
        ).one()

        total_categories = int(
            db.scalar(
                select(func.count(ProductCategory.id)).where(
                    ProductCategory.business_id == business.id,
                    ProductCategory.is_archived.is_(False),
                )
            )
            or 0
        )

        low_stock_rows = list(
            db.scalars(
                select(Product)
                .options(joinedload(Product.category))
                .where(
                    Product.business_id == business.id,
                    Product.is_archived.is_(False),
                    Product.current_stock <= Product.min_stock_threshold,
                )
                .order_by(Product.current_stock.asc(), Product.name.asc())
                .limit(10)
            )
            .unique()
            .all()
        )
        recent_rows, _ = InventoryRepository.list_by_business(db, business.id, limit=10, offset=0)

        return InventorySummaryResponse(
            business_id=business.id,
            currency=business.default_currency,
            total_products=int(agg[0] or 0),
            total_categories=total_categories,
            archived_products=int(agg[1] or 0),
            low_stock_count=int(agg[3] or 0),
            out_of_stock_count=int(agg[2] or 0),
            total_stock_quantity=Decimal(agg[4] or 0).quantize(Decimal("0.001")),
            total_inventory_cost_value=Decimal(agg[5] or 0).quantize(
                Decimal("0.01"), rounding=ROUND_HALF_UP
            ),
            low_stock_products=[to_product_response(p) for p in low_stock_rows],
            recent_movements=[to_movement_response(m) for m in recent_rows],
        )

    @staticmethod
    def calculate_stock_from_ledger(
        db: Session, business_id: uuid.UUID, product_id: uuid.UUID
    ) -> Decimal:
        """Compute exact stock balance directly from immutable inventory_movements."""
        stmt = select(func.coalesce(func.sum(InventoryMovement.quantity_delta), 0)).where(
            InventoryMovement.business_id == business_id,
            InventoryMovement.product_id == product_id,
        )
        total = Decimal(db.scalar(stmt) or 0)
        return total.quantize(Decimal("0.001"))
