"""API v1 router registry."""

from fastapi import APIRouter

from app.api.v1.routes import (
    auth,
    businesses,
    categories,
    health,
    inventory,
    invitations,
    products,
)

api_router = APIRouter()
api_router.include_router(health.router)
api_router.include_router(auth.router)
api_router.include_router(businesses.router)
api_router.include_router(invitations.router)
api_router.include_router(categories.router)
api_router.include_router(products.router)
api_router.include_router(inventory.router)
