"""Phase 6 Agentic AI Action Proposal & Controlled Execution Service."""

from decimal import Decimal, ROUND_HALF_UP
import json
from typing import Any, Literal
import uuid

from pydantic import BaseModel, Field, ValidationError
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.exceptions import (
    AppError,
    AuthorizationError,
    NotFoundError,
    ValidationDomainError,
)
from app.database.base import utc_now
from app.models.ai import AIActionProposal, AIConversation, AIExecutionHistory
from app.models.business import AuditLog
from app.models.catalog import Product
from app.models.finance import ExpenseCategory
from app.models.partners import Supplier
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.ai import (
    AIActionProposalCreateRequest,
    AIActionProposalResponse,
    AIExecutionHistoryResponse,
)
from app.schemas.finance import ExpenseCreateRequest
from app.schemas.inventory import StockAdjustmentRequest
from app.schemas.purchases import PurchaseCreateRequest, PurchaseItemInput
from app.services.accounting_service import AccountingService
from app.services.finance_service import FinanceService
from app.services.inventory_service import InventoryService
from app.services.notification_service import NotificationService
from app.services.purchase_service import PurchaseService


class StockAdjustmentProposalPayload(BaseModel):
    product_id: uuid.UUID
    direction: Literal["in", "out"] = "in"
    movement_type: Literal["adjustment_in", "adjustment_out", "stock_in", "stock_out"] | None = None
    quantity: Decimal = Field(gt=Decimal("0"))
    reason: str = Field(min_length=3, max_length=500)
    notes: str | None = Field(default=None, max_length=1000)


class ExpenseDraftProposalPayload(BaseModel):
    category_id: uuid.UUID | None = None
    category_name: str | None = Field(default=None, max_length=120)
    supplier_id: uuid.UUID | None = None
    payee_name: str | None = Field(default=None, max_length=150)
    description: str = Field(min_length=2, max_length=300)
    amount: Decimal = Field(gt=Decimal("0"))
    notes: str | None = Field(default=None, max_length=1000)


class PurchaseDraftItemPayload(BaseModel):
    product_id: uuid.UUID
    quantity: Decimal = Field(gt=Decimal("0"))
    unit_cost: Decimal | None = Field(default=None, ge=Decimal("0"))


class PurchaseDraftProposalPayload(BaseModel):
    supplier_id: uuid.UUID
    notes: str | None = Field(default=None, max_length=1000)
    items: list[PurchaseDraftItemPayload] = Field(min_length=1, max_length=50)


_REQUIRED_EXEC_PERMISSION: dict[str, str] = {
    "stock_adjustment": "inventory:adjust",
    "expense_draft": "expense:write",
    "purchase_draft": "purchase:write",
}


def _to_exec_response(row: AIExecutionHistory) -> AIExecutionHistoryResponse:
    return AIExecutionHistoryResponse(
        id=row.id,
        proposal_id=row.proposal_id,
        executed_by_user_id=row.executed_by_user_id,
        action_type=row.action_type,
        status=row.status,
        request_snapshot=json.loads(row.request_snapshot_json or "{}"),
        result_data=json.loads(row.result_json) if row.result_json else None,
        error_message=row.error_message,
        created_at=row.created_at,
    )


def to_proposal_response(row: AIActionProposal) -> AIActionProposalResponse:
    return AIActionProposalResponse(
        id=row.id,
        business_id=row.business_id,
        conversation_id=row.conversation_id,
        requested_by_user_id=row.requested_by_user_id,
        approved_by_user_id=row.approved_by_user_id,
        action_type=row.action_type,
        title=row.title,
        rationale=row.rationale,
        risk_level=row.risk_level,
        payload=json.loads(row.payload_json or "{}"),
        preview=json.loads(row.preview_json or "{}"),
        status=row.status,
        rejection_reason=row.rejection_reason,
        result_summary=row.result_summary,
        result_reference_type=row.result_reference_type,
        result_reference_id=row.result_reference_id,
        approved_at=row.approved_at,
        executed_at=row.executed_at,
        created_at=row.created_at,
        updated_at=row.updated_at,
        executions=[_to_exec_response(ex) for ex in (row.executions or [])],
    )


class AIProposalService:
    """Validates, stores, authorizes, and executes human-confirmed AI proposals."""

    @staticmethod
    def _validate_and_preview(
        db: Session,
        *,
        context: BusinessContext,
        action_type: str,
        raw_payload: dict[str, Any],
    ) -> tuple[str, dict[str, Any], dict[str, Any]]:
        biz = context.business
        cur = biz.default_currency

        if action_type == "stock_adjustment":
            try:
                parsed = StockAdjustmentProposalPayload.model_validate(raw_payload)
            except ValidationError as exc:
                raise ValidationDomainError(
                    "Invalid stock adjustment proposal payload",
                    details=json.loads(exc.json()),
                ) from exc
            product = db.scalar(
                select(Product).where(
                    Product.id == parsed.product_id,
                    Product.business_id == biz.id,
                )
            )
            if product is None:
                raise NotFoundError("Product not found in active business")
            qty = parsed.quantity.quantize(Decimal("0.001"), rounding=ROUND_HALF_UP)
            cur_stock = Decimal(product.current_stock)
            mtype = parsed.movement_type or (
                "adjustment_in" if parsed.direction == "in" else "adjustment_out"
            )
            direction = "in" if mtype in ("adjustment_in", "stock_in") else "out"
            projected = cur_stock + qty if direction == "in" else cur_stock - qty
            if projected < Decimal("0") and not biz.allow_negative_stock:
                raise ValidationDomainError(
                    f"Proposed stock-out ({qty} {product.unit}) exceeds available stock ({cur_stock} {product.unit})."
                )
            default_title = f"Adjust stock: {product.name} ({'+' if direction == 'in' else '-'}{qty} {product.unit})"
            normalized = {
                "product_id": str(product.id),
                "direction": direction,
                "movement_type": mtype,
                "quantity": str(qty),
                "reason": parsed.reason.strip(),
                "notes": parsed.notes.strip() if parsed.notes else None,
            }
            preview = {
                "product_name": product.name,
                "sku": product.sku,
                "unit": product.unit,
                "current_stock": str(cur_stock),
                "projected_stock": str(projected),
                "impact": f"{'+' if direction == 'in' else '-'}{qty} {product.unit}",
            }
            return default_title, normalized, preview

        if action_type == "expense_draft":
            try:
                parsed = ExpenseDraftProposalPayload.model_validate(raw_payload)
            except ValidationError as exc:
                raise ValidationDomainError(
                    "Invalid expense draft proposal payload",
                    details=json.loads(exc.json()),
                ) from exc

            AccountingService.ensure_business_defaults(db, biz)
            cat: ExpenseCategory | None = None
            if parsed.category_id is not None:
                cat = db.scalar(
                    select(ExpenseCategory).where(
                        ExpenseCategory.id == parsed.category_id,
                        ExpenseCategory.business_id == biz.id,
                    )
                )
            if cat is None and parsed.category_name:
                cat = db.scalar(
                    select(ExpenseCategory).where(
                        ExpenseCategory.business_id == biz.id,
                        ExpenseCategory.name.ilike(parsed.category_name.strip()),
                    )
                )
            if cat is None:
                cat = db.scalar(
                    select(ExpenseCategory)
                    .where(
                        ExpenseCategory.business_id == biz.id,
                        ExpenseCategory.is_active.is_(True),
                    )
                    .order_by(ExpenseCategory.name.asc())
                )
            if cat is None:
                raise NotFoundError("No active expense category found in business")

            amt = parsed.amount.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
            default_title = f"Draft Expense: {parsed.description.strip()} ({cur} {amt:.2f})"
            normalized = {
                "category_id": str(cat.id),
                "supplier_id": str(parsed.supplier_id) if parsed.supplier_id else None,
                "payee_name": parsed.payee_name.strip() if parsed.payee_name else None,
                "description": parsed.description.strip(),
                "amount": f"{amt:.2f}",
                "notes": parsed.notes.strip() if parsed.notes else None,
            }
            preview = {
                "category_name": cat.name,
                "amount": f"{amt:.2f}",
                "currency": cur,
                "status_on_execute": "draft",
                "impact": f"Creates unpaid draft expense ({cur} {amt:.2f}) in '{cat.name}'",
            }
            return default_title, normalized, preview

        if action_type == "purchase_draft":
            try:
                parsed = PurchaseDraftProposalPayload.model_validate(raw_payload)
            except ValidationError as exc:
                raise ValidationDomainError(
                    "Invalid purchase draft proposal payload",
                    details=json.loads(exc.json()),
                ) from exc

            supplier = db.scalar(
                select(Supplier).where(
                    Supplier.id == parsed.supplier_id,
                    Supplier.business_id == biz.id,
                )
            )
            if supplier is None:
                raise NotFoundError("Supplier not found in active business")

            est_total = Decimal("0.00")
            norm_items: list[dict[str, Any]] = []
            item_names: list[str] = []
            for item in parsed.items:
                product = db.scalar(
                    select(Product).where(
                        Product.id == item.product_id,
                        Product.business_id == biz.id,
                    )
                )
                if product is None:
                    raise NotFoundError(f"Product {item.product_id} not found in business")
                qty = item.quantity.quantize(Decimal("0.001"), rounding=ROUND_HALF_UP)
                unit_cost = (
                    item.unit_cost
                    if item.unit_cost is not None
                    else Decimal(product.purchase_cost)
                ).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
                est_total += (qty * unit_cost).quantize(
                    Decimal("0.01"), rounding=ROUND_HALF_UP
                )
                item_names.append(f"{product.name} ({qty} {product.unit})")
                norm_items.append(
                    {
                        "product_id": str(product.id),
                        "quantity": str(qty),
                        "unit_cost": f"{unit_cost:.2f}",
                    }
                )

            default_title = f"Draft Purchase Order: {supplier.name} ({cur} {est_total:.2f})"
            normalized = {
                "supplier_id": str(supplier.id),
                "notes": parsed.notes.strip() if parsed.notes else None,
                "items": norm_items,
            }
            preview = {
                "supplier_name": supplier.name,
                "items": item_names,
                "estimated_total": f"{est_total:.2f}",
                "currency": cur,
                "status_on_execute": "draft",
                "impact": f"Creates draft purchase order ({len(norm_items)} item(s), Est. {cur} {est_total:.2f})",
            }
            return default_title, normalized, preview

        raise ValidationDomainError(f"Unsupported AI proposal action_type: {action_type}")

    @staticmethod
    def create_proposal(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        payload: AIActionProposalCreateRequest,
    ) -> AIActionProposalResponse:
        if "ai:propose" not in context.permissions:
            raise AuthorizationError("Missing permission: ai:propose")

        if payload.idempotency_key:
            existing = db.scalar(
                select(AIActionProposal)
                .options(selectinload(AIActionProposal.executions))
                .where(
                    AIActionProposal.business_id == context.business.id,
                    AIActionProposal.idempotency_key == payload.idempotency_key,
                )
            )
            if existing is not None:
                return to_proposal_response(existing)

        if payload.conversation_id is not None:
            conv = db.scalar(
                select(AIConversation).where(
                    AIConversation.id == payload.conversation_id,
                    AIConversation.business_id == context.business.id,
                )
            )
            if conv is None:
                raise NotFoundError("Conversation not found in active business")

        default_title, normalized_payload, preview = AIProposalService._validate_and_preview(
            db,
            context=context,
            action_type=payload.action_type,
            raw_payload=payload.payload,
        )
        title = (payload.title or "").strip() or default_title

        proposal = AIActionProposal(
            business_id=context.business.id,
            conversation_id=payload.conversation_id,
            requested_by_user_id=actor.id,
            action_type=payload.action_type,
            title=title[:180],
            rationale=payload.rationale.strip(),
            risk_level=payload.risk_level,
            payload_json=json.dumps(normalized_payload),
            preview_json=json.dumps(preview),
            status="pending",
            idempotency_key=payload.idempotency_key,
        )
        db.add(proposal)
        db.flush()

        NotificationService.create_notification(
            db,
            business_id=context.business.id,
            category="approval_request",
            severity="warning" if payload.risk_level == "high" else "info",
            title=f"AI approval requested: {proposal.title[:120]}",
            message=proposal.rationale[:300],
            dedup_key=f"ai_proposal:{proposal.id}",
            target_type="ai_proposal",
            target_id=str(proposal.id),
        )
        db.add(
            AuditLog(
                business_id=context.business.id,
                actor_user_id=actor.id,
                action="ai.proposal.created",
                target_type="ai_proposal",
                target_id=proposal.id,
                details_json=json.dumps(
                    {"action_type": proposal.action_type, "risk_level": proposal.risk_level}
                ),
            )
        )
        db.commit()
        db.refresh(proposal)
        return to_proposal_response(proposal)

    @staticmethod
    def list_proposals(
        db: Session,
        *,
        business_id: uuid.UUID,
        status_filter: str | None = None,
        limit: int = 50,
    ) -> list[AIActionProposalResponse]:
        stmt = (
            select(AIActionProposal)
            .options(selectinload(AIActionProposal.executions))
            .where(AIActionProposal.business_id == business_id)
        )
        if status_filter:
            stmt = stmt.where(AIActionProposal.status == status_filter)
        rows = db.scalars(
            stmt.order_by(AIActionProposal.created_at.desc()).limit(limit)
        ).all()
        return [to_proposal_response(r) for r in rows]

    @staticmethod
    def get_proposal(
        db: Session, *, business_id: uuid.UUID, proposal_id: uuid.UUID
    ) -> AIActionProposalResponse:
        row = db.scalar(
            select(AIActionProposal)
            .options(selectinload(AIActionProposal.executions))
            .execution_options(populate_existing=True)
            .where(
                AIActionProposal.id == proposal_id,
                AIActionProposal.business_id == business_id,
            )
        )
        if row is None:
            raise NotFoundError("AI action proposal not found")
        return to_proposal_response(row)

    @staticmethod
    def approve_and_execute(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        proposal_id: uuid.UUID,
    ) -> AIActionProposalResponse:
        if "ai:approve" not in context.permissions:
            raise AuthorizationError("Missing permission: ai:approve")

        proposal = db.scalar(
            select(AIActionProposal)
            .options(selectinload(AIActionProposal.executions))
            .where(
                AIActionProposal.id == proposal_id,
                AIActionProposal.business_id == context.business.id,
            )
        )
        if proposal is None:
            raise NotFoundError("AI action proposal not found")

        if proposal.status == "executed":
            return to_proposal_response(proposal)
        if proposal.status != "pending":
            raise ValidationDomainError(
                f"Only pending proposals can be approved (current status: {proposal.status})"
            )

        required_domain_perm = _REQUIRED_EXEC_PERMISSION.get(proposal.action_type)
        if required_domain_perm and required_domain_perm not in context.permissions:
            raise AuthorizationError(
                f"Approver lacks required domain permission '{required_domain_perm}' to execute '{proposal.action_type}'"
            )

        now = utc_now()
        proposal.approved_by_user_id = actor.id
        proposal.approved_at = now
        raw_payload = json.loads(proposal.payload_json or "{}")

        try:
            ref_type, ref_id, summary, result_dict = AIProposalService._dispatch_execution(
                db,
                context=context,
                actor=actor,
                proposal=proposal,
                raw_payload=raw_payload,
            )
            proposal.status = "executed"
            proposal.executed_at = utc_now()
            proposal.result_reference_type = ref_type
            proposal.result_reference_id = ref_id
            proposal.result_summary = summary

            db.add(
                AIExecutionHistory(
                    business_id=context.business.id,
                    proposal_id=proposal.id,
                    executed_by_user_id=actor.id,
                    action_type=proposal.action_type,
                    status="succeeded",
                    request_snapshot_json=proposal.payload_json,
                    result_json=json.dumps(result_dict, default=str),
                )
            )
            NotificationService.create_notification(
                db,
                business_id=context.business.id,
                category="agent_task",
                severity="info",
                title=f"AI action executed: {proposal.title[:120]}",
                message=summary,
                dedup_key=f"ai_exec:{proposal.id}",
                target_type=ref_type,
                target_id=ref_id,
            )
            db.add(
                AuditLog(
                    business_id=context.business.id,
                    actor_user_id=actor.id,
                    action="ai.proposal.executed",
                    target_type="ai_proposal",
                    target_id=proposal.id,
                    details_json=json.dumps(
                        {"ref_type": ref_type, "ref_id": ref_id, "summary": summary}
                    ),
                )
            )
            db.commit()
        except AppError as exc:
            db.rollback()
            proposal = db.scalar(
                select(AIActionProposal).where(
                    AIActionProposal.id == proposal_id,
                    AIActionProposal.business_id == context.business.id,
                )
            )
            if proposal is None:
                raise
            proposal.approved_by_user_id = actor.id
            proposal.approved_at = now
            proposal.status = "failed"
            proposal.result_summary = exc.message[:500]
            db.add(
                AIExecutionHistory(
                    business_id=context.business.id,
                    proposal_id=proposal.id,
                    executed_by_user_id=actor.id,
                    action_type=proposal.action_type,
                    status="failed",
                    request_snapshot_json=proposal.payload_json,
                    error_message=exc.message[:500],
                )
            )
            db.add(
                AuditLog(
                    business_id=context.business.id,
                    actor_user_id=actor.id,
                    action="ai.proposal.execution_failed",
                    target_type="ai_proposal",
                    target_id=proposal.id,
                    details_json=json.dumps({"error": exc.message}),
                )
            )
            db.commit()

        return AIProposalService.get_proposal(
            db, business_id=context.business.id, proposal_id=proposal_id
        )

    @staticmethod
    def _dispatch_execution(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        proposal: AIActionProposal,
        raw_payload: dict[str, Any],
    ) -> tuple[str, str, str, dict[str, Any]]:
        biz = context.business
        idem = f"ai_prop_{proposal.id}"

        if proposal.action_type == "stock_adjustment":
            req = StockAdjustmentRequest(
                product_id=uuid.UUID(raw_payload["product_id"]),
                direction=raw_payload["direction"],
                movement_type=raw_payload.get("movement_type"),
                quantity=Decimal(str(raw_payload["quantity"])),
                reason=raw_payload["reason"],
                notes=raw_payload.get("notes"),
                idempotency_key=idem,
            )
            mov = InventoryService.adjust_stock(
                db, business=biz, actor_user=actor, payload=req
            )
            return (
                "inventory_movement",
                str(mov.id),
                f"Adjusted stock for {mov.product_name} ({mov.movement_type}): {mov.quantity_before} -> {mov.quantity_after}",
                {"movement_id": str(mov.id), "quantity_after": str(mov.quantity_after)},
            )

        if proposal.action_type == "expense_draft":
            req = ExpenseCreateRequest(
                category_id=uuid.UUID(raw_payload["category_id"]),
                supplier_id=(
                    uuid.UUID(raw_payload["supplier_id"])
                    if raw_payload.get("supplier_id")
                    else None
                ),
                payee_name=raw_payload.get("payee_name"),
                description=raw_payload["description"],
                amount=Decimal(str(raw_payload["amount"])),
                notes=raw_payload.get("notes"),
                status="draft",
                is_paid=False,
                idempotency_key=idem,
            )
            exp = FinanceService.create_expense(
                db, business=biz, actor_user=actor, payload=req
            )
            return (
                "expense",
                str(exp.id),
                f"Created draft expense {exp.reference_number} for {biz.default_currency} {exp.amount:.2f}",
                {"expense_id": str(exp.id), "reference_number": exp.reference_number},
            )

        if proposal.action_type == "purchase_draft":
            items = [
                PurchaseItemInput(
                    product_id=uuid.UUID(it["product_id"]),
                    quantity=Decimal(str(it["quantity"])),
                    unit_cost=(
                        Decimal(str(it["unit_cost"]))
                        if it.get("unit_cost") is not None
                        else None
                    ),
                )
                for it in raw_payload["items"]
            ]
            req = PurchaseCreateRequest(
                supplier_id=uuid.UUID(raw_payload["supplier_id"]),
                status="draft",
                notes=raw_payload.get("notes"),
                idempotency_key=idem,
                items=items,
            )
            pur = PurchaseService.create_purchase(
                db, business=biz, actor_user=actor, payload=req
            )
            return (
                "purchase",
                str(pur.id),
                f"Created draft purchase {pur.reference_number} totaling {biz.default_currency} {pur.grand_total:.2f}",
                {"purchase_id": str(pur.id), "reference_number": pur.reference_number},
            )

        raise ValidationDomainError(f"Unsupported action_type: {proposal.action_type}")

    @staticmethod
    def reject_proposal(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        proposal_id: uuid.UUID,
        reason: str | None = None,
    ) -> AIActionProposalResponse:
        if "ai:approve" not in context.permissions:
            raise AuthorizationError("Missing permission: ai:approve")

        proposal = db.scalar(
            select(AIActionProposal)
            .options(selectinload(AIActionProposal.executions))
            .where(
                AIActionProposal.id == proposal_id,
                AIActionProposal.business_id == context.business.id,
            )
        )
        if proposal is None:
            raise NotFoundError("AI action proposal not found")
        if proposal.status != "pending":
            raise ValidationDomainError("Only pending proposals can be rejected")

        proposal.status = "rejected"
        proposal.approved_by_user_id = actor.id
        proposal.approved_at = utc_now()
        proposal.rejection_reason = (reason or "").strip() or "Rejected by reviewer"

        db.add(
            AuditLog(
                business_id=context.business.id,
                actor_user_id=actor.id,
                action="ai.proposal.rejected",
                target_type="ai_proposal",
                target_id=proposal.id,
                details_json=json.dumps({"reason": proposal.rejection_reason}),
            )
        )
        db.commit()
        return AIProposalService.get_proposal(
            db, business_id=context.business.id, proposal_id=proposal_id
        )
