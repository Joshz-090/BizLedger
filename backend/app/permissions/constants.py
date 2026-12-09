"""Role and permission definitions for BizLedger RBAC."""

from dataclasses import dataclass


@dataclass(frozen=True)
class PermissionDef:
    code: str
    description: str


@dataclass(frozen=True)
class RoleDef:
    code: str
    name: str
    description: str
    permissions: tuple[str, ...]


PERMISSIONS: tuple[PermissionDef, ...] = (
    PermissionDef("business:read", "View business details and settings"),
    PermissionDef("business:update", "Update business details and stock policies"),
    PermissionDef("membership:read", "View business members, invitations, and audit logs"),
    PermissionDef("membership:manage", "Invite, update roles, suspend, or remove business members"),
    PermissionDef("category:read", "View product categories"),
    PermissionDef("category:write", "Create, update, and archive product categories"),
    PermissionDef("product:read", "View products and pricing"),
    PermissionDef("product:write", "Create, update, and archive products"),
    PermissionDef("inventory:read", "View stock levels and inventory movement ledger"),
    PermissionDef("inventory:adjust", "Record stock-in, stock-out, and manual adjustments"),
    PermissionDef("reports:read", "View authorized operational and financial reports (future)"),
    PermissionDef("finance:read", "View sensitive financial records and debts (future)"),
    PermissionDef("finance:manage", "Manage financial accounts, income, expenses, and debts (future)"),
)

ROLES: tuple[RoleDef, ...] = (
    RoleDef(
        code="owner",
        name="Owner",
        description="Full administrative and operational control over the business.",
        permissions=tuple(p.code for p in PERMISSIONS),
    ),
    RoleDef(
        code="manager",
        name="Manager",
        description="Operational management of catalog, inventory, and team visibility.",
        permissions=(
            "business:read",
            "membership:read",
            "category:read",
            "category:write",
            "product:read",
            "product:write",
            "inventory:read",
            "inventory:adjust",
            "reports:read",
        ),
    ),
    RoleDef(
        code="inventory_manager",
        name="Inventory Manager",
        description="Manage product catalog, categories, and stock movements.",
        permissions=(
            "business:read",
            "category:read",
            "category:write",
            "product:read",
            "product:write",
            "inventory:read",
            "inventory:adjust",
        ),
    ),
    RoleDef(
        code="cashier",
        name="Cashier",
        description="Read catalog and stock availability for point-of-sale operations.",
        permissions=(
            "business:read",
            "category:read",
            "product:read",
            "inventory:read",
        ),
    ),
)

VALID_PRODUCT_UNITS: tuple[str, ...] = (
    "piece",
    "kg",
    "g",
    "l",
    "ml",
    "box",
    "packet",
    "carton",
)

PHASE1_MOVEMENT_TYPES: tuple[str, ...] = (
    "opening_stock",
    "adjustment_in",
    "adjustment_out",
)

ALL_MOVEMENT_TYPES: tuple[str, ...] = (
    "opening_stock",
    "stock_in",
    "stock_out",
    "adjustment_in",
    "adjustment_out",
    "sale",
    "purchase",
    "sale_return",
    "purchase_return",
    "transfer_in",
    "transfer_out",
)
