"""API v1 router registry."""

from fastapi import APIRouter

from app.api.v1.routes import (
    accounting,
    ai,
    analytics,
    auth,
    businesses,
    categories,
    customers,
    finance,
    health,
    integrations,
    inventory,
    notifications,
    invitations,
    products,
    purchases,
    sales,
    suppliers,
)

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(businesses.router)
api_router.include_router(invitations.router)
api_router.include_router(categories.router)
api_router.include_router(products.router)
api_router.include_router(inventory.router)
api_router.include_router(customers.router)
api_router.include_router(suppliers.router)
api_router.include_router(sales.router)
api_router.include_router(purchases.router)
api_router.include_router(accounting.router)
api_router.include_router(finance.router)
api_router.include_router(analytics.router)
api_router.include_router(ai.router)
api_router.include_router(integrations.router)
api_router.include_router(notifications.router)
