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
    PermissionDef("reports:read", "View authorized operational and financial reports"),
    PermissionDef("finance:read", "View financial accounts, balances, and statements"),
    PermissionDef("finance:manage", "Manage financial accounts, transfers, and debt adjustments"),
    PermissionDef("accounting:read", "View chart of accounts, journal entries, and financial periods"),
    PermissionDef("accounting:manage", "Manage accounts, post/reverse journal entries, and close periods"),
    PermissionDef("income:read", "View non-sale income categories and records"),
    PermissionDef("income:write", "Create, edit, and cancel non-sale income records"),
    PermissionDef("expense:read", "View expense categories and expense records"),
    PermissionDef("expense:write", "Create, edit, pay, and cancel operating expenses"),
    PermissionDef("analytics:read", "View sales, purchase, P&L, cash flow, and KPI analytics"),
    PermissionDef("customer:read", "View business customers, balances, and transaction history"),
    PermissionDef("customer:write", "Create and update business customers"),
    PermissionDef("supplier:read", "View business suppliers, balances, and purchase history"),
    PermissionDef("supplier:write", "Create and update business suppliers"),
    PermissionDef("sale:read", "View sales invoices and payment history"),
    PermissionDef("sale:write", "Create, edit, and complete sales"),
    PermissionDef("sale:cancel", "Cancel sales and reverse sale inventory/payments"),
    PermissionDef("sale:payment", "Record payments against sales invoices"),
    PermissionDef("purchase:read", "View purchase records and payment history"),
    PermissionDef("purchase:write", "Create, edit, order, and receive purchases"),
    PermissionDef("purchase:cancel", "Cancel purchases and reverse purchase inventory/payments"),
    PermissionDef("purchase:payment", "Record payments against purchases"),
    PermissionDef("ai:read", "Access AI Business Assistant, conversation history, usage, and suggestions"),
    PermissionDef("ai:use", "Send questions and generate AI analysis for authorized business scopes"),
    PermissionDef("ai:propose", "Create AI action proposals awaiting human confirmation (no automatic execution)"),
    PermissionDef("ai:approve", "Approve, reject, and execute AI-proposed business actions"),
    PermissionDef("sms:read", "View SMS transaction intelligence settings, candidates, and history"),
    PermissionDef("sms:process", "Submit transaction messages or CSV imports for candidate extraction and reject candidates"),
    PermissionDef("sms:confirm", "Confirm SMS transaction candidates into posted financial records"),
    PermissionDef("integrations:read", "View smart integration providers, configured links, and sync logs"),
    PermissionDef("integrations:manage", "Configure integrations, manage credentials, and import/export transaction files"),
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
        description="Operational management of catalog, inventory, sales, purchases, expenses, and analytics.",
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
            "finance:read",
            "finance:manage",
            "accounting:read",
            "income:read",
            "income:write",
            "expense:read",
            "expense:write",
            "analytics:read",
            "customer:read",
            "customer:write",
            "supplier:read",
            "supplier:write",
            "sale:read",
            "sale:write",
            "sale:cancel",
            "sale:payment",
            "purchase:read",
            "purchase:write",
            "purchase:cancel",
            "purchase:payment",
            "ai:read",
            "ai:use",
            "ai:propose",
            "ai:approve",
            "sms:read",
            "sms:process",
            "sms:confirm",
            "integrations:read",
            "integrations:manage",
        ),
    ),
    RoleDef(
        code="accountant",
        name="Accountant",
        description="Financial management, double-entry accounting, period closing, and business analytics.",
        permissions=(
            "business:read",
            "product:read",
            "inventory:read",
            "customer:read",
            "supplier:read",
            "sale:read",
            "purchase:read",
            "reports:read",
            "finance:read",
            "finance:manage",
            "accounting:read",
            "accounting:manage",
            "income:read",
            "income:write",
            "expense:read",
            "expense:write",
            "analytics:read",
            "ai:read",
            "ai:use",
            "ai:propose",
            "sms:read",
            "sms:process",
            "sms:confirm",
            "integrations:read",
        ),
    ),
    RoleDef(
        code="inventory_manager",
        name="Inventory Manager",
        description="Manage product catalog, categories, stock movements, and receiving purchases.",
        permissions=(
            "business:read",
            "category:read",
            "category:write",
            "product:read",
            "product:write",
            "inventory:read",
            "inventory:adjust",
            "supplier:read",
            "purchase:read",
            "purchase:write",
            "ai:read",
            "ai:use",
            "ai:propose",
        ),
    ),
    RoleDef(
        code="cashier",
        name="Cashier",
        description="Read catalog/stock and execute point-of-sale billing, customer lookup, and payments.",
        permissions=(
            "business:read",
            "category:read",
            "product:read",
            "inventory:read",
            "customer:read",
            "customer:write",
            "sale:read",
            "sale:write",
            "sale:payment",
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
    "number",
    "unitless",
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

VALID_CUSTOMER_TYPES: tuple[str, ...] = (
    "individual",
    "organization",
)

VALID_SALE_STATUSES: tuple[str, ...] = (
    "draft",
    "completed",
    "cancelled",
)

VALID_PURCHASE_STATUSES: tuple[str, ...] = (
    "draft",
    "ordered",
    "received",
    "cancelled",
)

VALID_PAYMENT_STATUSES: tuple[str, ...] = (
    "unpaid",
    "partial",
    "paid",
    "void",
)

VALID_PAYMENT_METHODS: tuple[str, ...] = (
    "cash",
    "bank_transfer",
    "mobile_money",
    "other",
)

VALID_PAYMENT_RECORD_STATUSES: tuple[str, ...] = (
    "posted",
    "reversed",
)

VALID_COA_ACCOUNT_TYPES: tuple[str, ...] = (
    "asset",
    "liability",
    "equity",
    "revenue",
    "cogs",
    "expense",
)

VALID_FIN_ACCOUNT_TYPES: tuple[str, ...] = (
    "cash",
    "bank",
    "mobile_money",
    "other",
)

VALID_JOURNAL_STATUSES: tuple[str, ...] = (
    "draft",
    "posted",
    "reversed",
)

VALID_PERIOD_STATUSES: tuple[str, ...] = (
    "open",
    "closed",
    "locked",
)
