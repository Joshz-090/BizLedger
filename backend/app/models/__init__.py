"""Export all SQLAlchemy ORM models for metadata discovery."""

from app.models.accounting import (
    ChartOfAccount,
    FinancialPeriod,
    JournalEntry,
    JournalEntryLine,
)
from app.models.ai import (
    AIActionProposal,
    AIConversation,
    AIExecutionHistory,
    AIMessage,
    AIUsageLog,
)
from app.models.business import (
    AuditLog,
    Business,
    BusinessInvitation,
    BusinessMembership,
    Permission,
    Role,
    role_permissions,
)
from app.models.catalog import Product, ProductCategory
from app.models.finance import (
    AccountTransfer,
    CashClosing,
    ExpenseCategory,
    ExpensePayment,
    ExpenseRecord,
    FinancialAccount,
    FinancialAdjustment,
    IncomeCategory,
    IncomeRecord,
)
from app.models.inventory import InventoryMovement
from app.models.notifications import Notification, NotificationPreference
from app.models.integrations import (
    BusinessIntegration,
    IntegrationEvent,
    IntegrationProvider,
    IntegrationSyncLog,
    SmsProcessingSource,
    TransactionDetectionResult,
    TransactionMatchSuggestion,
    TransactionMessageCandidate,
)
from app.models.partners import Customer, Supplier
from app.models.purchases import Purchase, PurchaseItem, PurchasePayment
from app.models.sales import Sale, SaleItem, SalePayment
from app.models.user import User

__all__ = [
    "AIActionProposal",
    "AIConversation",
    "AIExecutionHistory",
    "AIMessage",
    "AIUsageLog",
    "AccountTransfer",
    "AuditLog",
    "Business",
    "BusinessIntegration",
    "BusinessInvitation",
    "BusinessMembership",
    "CashClosing",
    "ChartOfAccount",
    "Customer",
    "ExpenseCategory",
    "ExpensePayment",
    "ExpenseRecord",
    "FinancialAccount",
    "FinancialAdjustment",
    "FinancialPeriod",
    "IncomeCategory",
    "IncomeRecord",
    "IntegrationEvent",
    "IntegrationProvider",
    "IntegrationSyncLog",
    "InventoryMovement",
    "JournalEntry",
    "JournalEntryLine",
    "Notification",
    "NotificationPreference",
    "Permission",
    "Product",
    "ProductCategory",
    "Purchase",
    "PurchaseItem",
    "PurchasePayment",
    "Role",
    "Sale",
    "SaleItem",
    "SalePayment",
    "SmsProcessingSource",
    "Supplier",
    "TransactionDetectionResult",
    "TransactionMatchSuggestion",
    "TransactionMessageCandidate",
    "User",
    "role_permissions",
]
