"""Business service for product catalog management and opening stock registration."""

from decimal import Decimal
import uuid

from sqlalchemy.orm import Session

from app.core.exceptions import ConflictError, NotFoundError, ValidationDomainError
from app.models.business import Business
from app.models.catalog import Product
from app.models.user import User
from app.repositories.category_repository import CategoryRepository
from app.repositories.product_repository import ProductRepository
from app.schemas.catalog import ProductCreateRequest, ProductResponse, ProductUpdateRequest
from app.services.inventory_service import InventoryService, to_product_response


class ProductService:
    """Application workflows for business-scoped products."""

    @staticmethod
    def _validate_category_for_business(
        db: Session, business_id: uuid.UUID, category_id: uuid.UUID | None
    ) -> None:
        if category_id is None:
            return
        category = CategoryRepository.get_by_id(db, business_id, category_id)
        if category is None:
            raise NotFoundError("Selected product category does not exist in this business")
        if category.is_archived:
            raise ValidationDomainError("Cannot assign an archived category to a product")

    @staticmethod
    def list_products(
        db: Session,
        business_id: uuid.UUID,
        *,
        search: str | None = None,
        category_id: uuid.UUID | None = None,
        low_stock_only: bool = False,
        include_archived: bool = False,
        limit: int = 50,
        offset: int = 0,
    ) -> tuple[list[ProductResponse], int]:
        products, total = ProductRepository.list_by_business(
            db,
            business_id,
            search=search,
            category_id=category_id,
            low_stock_only=low_stock_only,
            include_archived=include_archived,
            limit=limit,
            offset=offset,
        )
        return [to_product_response(p) for p in products], total

    @staticmethod
    def get_product(
        db: Session, business_id: uuid.UUID, product_id: uuid.UUID
    ) -> ProductResponse:
        product = ProductRepository.get_by_id(db, business_id, product_id)
        if product is None:
            raise NotFoundError("Product not found")
        return to_product_response(product)

    @staticmethod
    def create_product(
        db: Session,
        *,
        business: Business,
        actor_user: User,
        payload: ProductCreateRequest,
    ) -> ProductResponse:
        """Create a product and atomically record opening stock if > 0."""
        existing_sku = ProductRepository.get_by_sku(db, business.id, payload.sku)
        if existing_sku is not None:
            raise ConflictError(f"A product with SKU '{payload.sku}' already exists")

        ProductService._validate_category_for_business(
            db, business.id, payload.category_id
        )

        product = Product(
            business_id=business.id,
            category_id=payload.category_id,
            name=payload.name,
            description=payload.description,
            sku=payload.sku,
            barcode=payload.barcode,
            unit=payload.unit,
            purchase_cost=payload.purchase_cost,
            weighted_avg_cost=payload.purchase_cost,
            selling_price=payload.selling_price,
            min_stock_threshold=payload.min_stock_threshold,
            current_stock=Decimal("0.000"),
            image_url=payload.image_url,
            is_archived=False,
        )
        ProductRepository.save(db, product)

        if payload.opening_stock > Decimal("0"):
            InventoryService.record_movement(
                db,
                business=business,
                actor_user=actor_user,
                product_id=product.id,
                movement_type="opening_stock",
                quantity_delta=payload.opening_stock,
                reason=payload.opening_stock_reason or "Opening stock on product creation",
                unit_cost=payload.purchase_cost,
                reference_type="product_creation",
                reference_id=product.id,
                idempotency_key=payload.idempotency_key,
                auto_commit=False,
            )

        db.commit()
        reloaded = ProductRepository.get_by_id(db, business.id, product.id)
        assert reloaded is not None
        return to_product_response(reloaded)

    @staticmethod
    def update_product(
        db: Session,
        business_id: uuid.UUID,
        product_id: uuid.UUID,
        payload: ProductUpdateRequest,
    ) -> ProductResponse:
        product = ProductRepository.get_by_id(db, business_id, product_id)
        if product is None:
            raise NotFoundError("Product not found")

        fields = payload.model_fields_set
        if "sku" in fields and payload.sku is not None:
            existing_sku = ProductRepository.get_by_sku(db, business_id, payload.sku)
            if existing_sku is not None and existing_sku.id != product.id:
                raise ConflictError(f"A product with SKU '{payload.sku}' already exists")
            product.sku = payload.sku

        if "category_id" in fields:
            ProductService._validate_category_for_business(
                db, business_id, payload.category_id
            )
            product.category_id = payload.category_id

        if "name" in fields and payload.name is not None:
            product.name = payload.name
        if "description" in fields:
            product.description = payload.description
        if "barcode" in fields:
            product.barcode = payload.barcode
        if "unit" in fields and payload.unit is not None:
            product.unit = payload.unit
        if "purchase_cost" in fields and payload.purchase_cost is not None:
            product.purchase_cost = payload.purchase_cost
        if "selling_price" in fields and payload.selling_price is not None:
            product.selling_price = payload.selling_price
        if "min_stock_threshold" in fields and payload.min_stock_threshold is not None:
            product.min_stock_threshold = payload.min_stock_threshold
        if "image_url" in fields:
            product.image_url = payload.image_url
        if "is_archived" in fields and payload.is_archived is not None:
            product.is_archived = payload.is_archived

        ProductRepository.save(db, product)
        db.commit()
        reloaded = ProductRepository.get_by_id(db, business_id, product.id)
        assert reloaded is not None
        return to_product_response(reloaded)

    @staticmethod
    def set_archived(
        db: Session,
        business_id: uuid.UUID,
        product_id: uuid.UUID,
        *,
        archived: bool,
    ) -> ProductResponse:
        return ProductService.update_product(
            db,
            business_id,
            product_id,
            ProductUpdateRequest(is_archived=archived),
        )
