"""Phase 7 Privacy-First SMS Transaction Intelligence service."""

from datetime import timedelta
from decimal import Decimal
import hashlib
import json
import uuid

from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session, joinedload

from app.core.exceptions import (
    AuthorizationError,
    ConflictError,
    NotFoundError,
    ValidationDomainError,
)
from app.database.base import utc_now
from app.models.business import AuditLog, Business
from app.models.finance import (
    AccountTransfer,
    ExpenseCategory,
    ExpenseRecord,
    FinancialAccount,
    IncomeRecord,
)
from app.models.integrations import (
    SmsProcessingSource,
    TransactionDetectionResult,
    TransactionMatchSuggestion,
    TransactionMessageCandidate,
)
from app.models.partners import Customer, Supplier
from app.models.purchases import Purchase, PurchasePayment
from app.models.sales import Sale, SalePayment
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.finance import (
    AccountTransferCreateRequest,
    ExpenseCreateRequest,
    IncomeCreateRequest,
)
from app.schemas.integrations import (
    ConfirmSmsCandidateRequest,
    SmsAccountBalanceResponse,
    SmsBatchSyncRequest,
    SmsBatchSyncResponse,
    SmsProviderBalanceSummaryResponse,
    SmsSourceConfigResponse,
    SmsSourceConfigUpdateRequest,
    SmsSubmitMessageRequest,
    TransactionCandidateResponse,
)
from app.schemas.purchases import PurchasePaymentCreateRequest
from app.schemas.sales import SalePaymentCreateRequest
from app.services.finance_service import FinanceService
from app.services.purchase_service import PurchaseService
from app.services.sale_service import SaleService
from app.services.sms_parser import (
    PROVIDER_CODE_TO_NAME,
    parse_transaction_message,
)

_PROVIDER_NAME_TO_CODE: dict[str, str] = {
    v.lower(): k for k, v in PROVIDER_CODE_TO_NAME.items()
}

DEFAULT_SMS_SOURCES: tuple[str, ...] = (
    "manual_paste",
    "share_sheet",
    "csv_import",
    "provider_webhook",
    "android_sms_limited",
)


class SmsIntelligenceService:
    """Privacy-first SMS message ingestion, duplicate detection, matching, and confirmation posting."""

    @staticmethod
    def ensure_default_sources(db: Session, business_id: uuid.UUID) -> None:
        existing = {
            s.source_type: s
            for s in db.scalars(
                select(SmsProcessingSource).where(
                    SmsProcessingSource.business_id == business_id
                )
            ).all()
        }
        created = False
        for src in DEFAULT_SMS_SOURCES:
            if src not in existing:
                db.add(
                    SmsProcessingSource(
                        business_id=business_id,
                        source_type=src,
                        is_enabled=src != "android_sms_limited",
                        consent_granted=False,
                        retention_days=90,
                        filter_otp=True,
                        auto_detect_duplicates=True,
                    )
                )
                created = True
        if created:
            db.flush()

    @staticmethod
    def list_sources(
        db: Session, business: Business
    ) -> list[SmsSourceConfigResponse]:
        SmsIntelligenceService.ensure_default_sources(db, business.id)
        db.commit()
        rows = list(
            db.scalars(
                select(SmsProcessingSource)
                .where(SmsProcessingSource.business_id == business.id)
                .order_by(SmsProcessingSource.source_type.asc())
            ).all()
        )
        return [SmsSourceConfigResponse.model_validate(r) for r in rows]

    @staticmethod
    def update_source(
        db: Session,
        *,
        business: Business,
        actor: User,
        source_type: str,
        payload: SmsSourceConfigUpdateRequest,
    ) -> SmsSourceConfigResponse:
        SmsIntelligenceService.ensure_default_sources(db, business.id)
        src = db.scalar(
            select(SmsProcessingSource).where(
                SmsProcessingSource.business_id == business.id,
                SmsProcessingSource.source_type == source_type,
            )
        )
        if src is None:
            raise NotFoundError(f"Unsupported SMS source type: {source_type}")

        if payload.is_enabled is not None:
            src.is_enabled = payload.is_enabled
        if payload.consent_granted is not None:
            src.consent_granted = payload.consent_granted
            src.consent_granted_at = utc_now() if payload.consent_granted else None
            src.consent_by_user_id = actor.id if payload.consent_granted else None
        if payload.retention_days is not None:
            src.retention_days = payload.retention_days
        if payload.filter_otp is not None:
            src.filter_otp = payload.filter_otp
        if payload.auto_detect_duplicates is not None:
            src.auto_detect_duplicates = payload.auto_detect_duplicates
        if payload.selected_providers is not None:
            invalid = [
                p for p in payload.selected_providers if p not in PROVIDER_CODE_TO_NAME
            ]
            if invalid:
                raise ValidationDomainError(
                    f"Unsupported SMS provider code(s): {', '.join(invalid)}"
                )
            src.selected_providers_json = json.dumps(payload.selected_providers)

        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor.id,
                action="sms_source.updated",
                target_type="sms_processing_source",
                target_id=src.id,
                details_json=(
                    f'{{"source_type":"{src.source_type}","consent_granted":{str(src.consent_granted).lower()}}}'
                ),
            )
        )
        db.commit()
        db.refresh(src)
        return SmsSourceConfigResponse.model_validate(src)

    @staticmethod
    def _detect_duplicates(
        db: Session,
        *,
        business_id: uuid.UUID,
        message_hash: str,
        tx_ref: str | None,
        amount: Decimal | None,
        direction: str,
        received_at,
    ) -> tuple[str | None, uuid.UUID | None, str | None, uuid.UUID | None]:
        # 1. Exact message hash match
        dup_cand = db.scalar(
            select(TransactionMessageCandidate)
            .where(
                TransactionMessageCandidate.business_id == business_id,
                TransactionMessageCandidate.message_hash == message_hash,
                TransactionMessageCandidate.status.in_(("pending", "confirmed")),
            )
            .order_by(TransactionMessageCandidate.created_at.desc())
        )
        if dup_cand is not None:
            return (
                "Exact duplicate message was already submitted.",
                dup_cand.id,
                "candidate",
                dup_cand.id,
            )

        # 2. Exact provider transaction reference match
        if tx_ref:
            ref_upper = tx_ref.strip().upper()
            det_match = db.scalar(
                select(TransactionDetectionResult).where(
                    TransactionDetectionResult.business_id == business_id,
                    func.upper(TransactionDetectionResult.transaction_reference) == ref_upper,
                )
            )
            if det_match is not None:
                return (
                    f"Transaction reference {ref_upper} already exists in SMS candidates.",
                    det_match.candidate_id,
                    "candidate",
                    det_match.candidate_id,
                )

            sp_ref = db.scalar(
                select(SalePayment).where(
                    SalePayment.business_id == business_id,
                    func.upper(SalePayment.reference_number) == ref_upper,
                    SalePayment.status == "posted",
                )
            )
            if sp_ref is not None:
                return (
                    f"Reference {ref_upper} already recorded on a posted sale payment.",
                    None,
                    "sale_payment",
                    sp_ref.id,
                )

            pp_ref = db.scalar(
                select(PurchasePayment).where(
                    PurchasePayment.business_id == business_id,
                    func.upper(PurchasePayment.reference_number) == ref_upper,
                    PurchasePayment.status == "posted",
                )
            )
            if pp_ref is not None:
                return (
                    f"Reference {ref_upper} already recorded on a posted purchase payment.",
                    None,
                    "purchase_payment",
                    pp_ref.id,
                )

            trf_ref = db.scalar(
                select(AccountTransfer).where(
                    AccountTransfer.business_id == business_id,
                    func.upper(AccountTransfer.reference_number) == ref_upper,
                    AccountTransfer.status == "posted",
                )
            )
            if trf_ref is not None:
                return (
                    f"Reference {ref_upper} already recorded on an internal transfer.",
                    None,
                    "account_transfer",
                    trf_ref.id,
                )

            inc_ref = db.scalar(
                select(IncomeRecord).where(
                    IncomeRecord.business_id == business_id,
                    func.upper(IncomeRecord.external_reference) == ref_upper,
                    IncomeRecord.status == "posted",
                )
            )
            if inc_ref is not None:
                return (
                    f"Reference {ref_upper} already recorded on an income entry.",
                    None,
                    "income_record",
                    inc_ref.id,
                )

            exp_ref = db.scalar(
                select(ExpenseRecord).where(
                    ExpenseRecord.business_id == business_id,
                    func.upper(ExpenseRecord.external_reference) == ref_upper,
                    ExpenseRecord.status == "posted",
                )
            )
            if exp_ref is not None:
                return (
                    f"Reference {ref_upper} already recorded on an expense record.",
                    None,
                    "expense_record",
                    exp_ref.id,
                )

        # 3. Near-duplicate warning (same amount + direction within +-48 hours; warning only, never silent drop)
        if amount is not None and direction in {"inflow", "outflow"}:
            win_start = received_at - timedelta(hours=48)
            win_end = received_at + timedelta(hours=48)
            if direction == "inflow":
                near_sp = db.scalar(
                    select(SalePayment).where(
                        SalePayment.business_id == business_id,
                        SalePayment.amount == amount,
                        SalePayment.status == "posted",
                        SalePayment.payment_date >= win_start,
                        SalePayment.payment_date <= win_end,
                    )
                )
                if near_sp is not None:
                    return (
                        f"Possible duplicate: an inflow payment of {amount} was already recorded within 48 hours.",
                        None,
                        "sale_payment",
                        near_sp.id,
                    )
            else:
                near_pp = db.scalar(
                    select(PurchasePayment).where(
                        PurchasePayment.business_id == business_id,
                        PurchasePayment.amount == amount,
                        PurchasePayment.status == "posted",
                        PurchasePayment.payment_date >= win_start,
                        PurchasePayment.payment_date <= win_end,
                    )
                )
                if near_pp is not None:
                    return (
                        f"Possible duplicate: a supplier payment of {amount} was already recorded within 48 hours.",
                        None,
                        "purchase_payment",
                        near_pp.id,
                    )

        return None, None, None, None

    @staticmethod
    def _build_match_suggestions(
        db: Session,
        *,
        business: Business,
        candidate_id: uuid.UUID,
        direction: str,
        amount: Decimal | None,
        counterparty: str | None,
        provider_name: str | None,
    ) -> list[TransactionMatchSuggestion]:
        suggestions: list[TransactionMatchSuggestion] = []
        cur = business.default_currency

        if direction == "inflow":
            open_sales = list(
                db.scalars(
                    select(Sale)
                    .options(joinedload(Sale.customer))
                    .where(
                        Sale.business_id == business.id,
                        Sale.status == "completed",
                        Sale.outstanding_amount > Decimal("0"),
                    )
                    .order_by(Sale.sale_date.desc())
                    .limit(15)
                ).all()
            )
            for s in open_sales:
                score = Decimal("0.45")
                reasons: list[str] = ["Open customer balance"]
                if amount is not None and s.outstanding_amount == amount:
                    score += Decimal("0.40")
                    reasons.append(f"Exact match {cur} {amount}")
                elif amount is not None and s.outstanding_amount >= amount:
                    score += Decimal("0.20")
                    reasons.append("Partial settlement candidate")
                if counterparty and s.customer and counterparty.lower() in s.customer.name.lower():
                    score += Decimal("0.15")
                    reasons.append(f"Customer matches {s.customer.name}")
                cust_label = s.customer.name if s.customer else "Walk-in"
                suggestions.append(
                    TransactionMatchSuggestion(
                        business_id=business.id,
                        candidate_id=candidate_id,
                        match_type="sale_payment",
                        target_id=s.id,
                        target_label=f"{s.invoice_number} ({cust_label})",
                        outstanding_amount=s.outstanding_amount,
                        confidence_score=min(score, Decimal("1.00")),
                        reason="; ".join(reasons),
                    )
                )
        elif direction == "outflow":
            open_purchases = list(
                db.scalars(
                    select(Purchase)
                    .options(joinedload(Purchase.supplier))
                    .where(
                        Purchase.business_id == business.id,
                        Purchase.status == "received",
                        Purchase.outstanding_amount > Decimal("0"),
                    )
                    .order_by(Purchase.purchase_date.desc())
                    .limit(15)
                ).all()
            )
            for p in open_purchases:
                score = Decimal("0.45")
                reasons = ["Unpaid supplier order"]
                if amount is not None and p.outstanding_amount == amount:
                    score += Decimal("0.40")
                    reasons.append(f"Exact match {cur} {amount}")
                if counterparty and p.supplier and counterparty.lower() in p.supplier.name.lower():
                    score += Decimal("0.15")
                    reasons.append(f"Supplier matches {p.supplier.name}")
                sup_label = p.supplier.name if p.supplier else "Supplier"
                suggestions.append(
                    TransactionMatchSuggestion(
                        business_id=business.id,
                        candidate_id=candidate_id,
                        match_type="purchase_payment",
                        target_id=p.id,
                        target_label=f"{p.reference_number} ({sup_label})",
                        outstanding_amount=p.outstanding_amount,
                        confidence_score=min(score, Decimal("1.00")),
                        reason="; ".join(reasons),
                    )
                )

        # Account suggestions matching provider hint
        accounts = list(
            db.scalars(
                select(FinancialAccount).where(
                    FinancialAccount.business_id == business.id,
                    FinancialAccount.is_active.is_(True),
                )
            ).all()
        )
        for acc in accounts:
            acc_score = Decimal("0.40")
            acc_reason = f"{acc.account_type.upper()} account"
            if provider_name and any(
                k in provider_name.lower() for k in ("telebirr", "m-pesa")
            ) and acc.account_type == "mobile_money":
                acc_score = Decimal("0.85")
                acc_reason = f"Matches mobile money provider ({provider_name})"
            elif provider_name and acc.account_type == "bank":
                acc_score = Decimal("0.75")
                acc_reason = f"Bank account match ({provider_name})"
            suggestions.append(
                TransactionMatchSuggestion(
                    business_id=business.id,
                    candidate_id=candidate_id,
                    match_type="financial_account",
                    target_id=acc.id,
                    target_label=acc.name,
                    outstanding_amount=acc.current_balance,
                    confidence_score=acc_score,
                    reason=acc_reason,
                )
            )

        return suggestions[:8]

    @staticmethod
    def submit_message(
        db: Session,
        *,
        business: Business,
        actor: User,
        payload: SmsSubmitMessageRequest,
        bypass_consent_for_webhook: bool = False,
    ) -> TransactionCandidateResponse:
        SmsIntelligenceService.ensure_default_sources(db, business.id)
        src = db.scalar(
            select(SmsProcessingSource).where(
                SmsProcessingSource.business_id == business.id,
                SmsProcessingSource.source_type == payload.input_method,
            )
        )
        if src is None or not src.is_enabled:
            raise ValidationDomainError(
                f"Input channel '{payload.input_method}' is disabled for this business"
            )
        if not bypass_consent_for_webhook and not src.consent_granted:
            raise ValidationDomainError(
                f"Explicit user consent is required for '{payload.input_method}' before processing messages."
            )

        parsed = parse_transaction_message(
            payload.message_text,
            sender_label=payload.sender_label,
            filter_otp=src.filter_otp,
        )
        msg_hash = hashlib.sha256(
            " ".join(payload.message_text.strip().split()).encode("utf-8")
        ).hexdigest()
        rec_at = payload.received_at or utc_now()
        exp_at = rec_at + timedelta(days=src.retention_days)

        if parsed.is_otp:
            cand = TransactionMessageCandidate(
                business_id=business.id,
                source_id=src.id,
                submitted_by_user_id=actor.id,
                input_method=payload.input_method,
                message_hash=hashlib.sha256(f"otp:{uuid.uuid4()}".encode()).hexdigest(),
                sanitized_preview=parsed.sanitized_preview,
                sender_label=payload.sender_label,
                status="ignored_otp",
                is_otp_filtered=True,
                received_at=rec_at,
                expires_at=exp_at,
            )
            db.add(cand)
            db.flush()
            det = TransactionDetectionResult(
                business_id=business.id,
                candidate_id=cand.id,
                is_financial_transaction=False,
                transaction_category="unknown",
                direction="unknown",
                description=parsed.description,
                confidence_score=Decimal("0.00"),
                parser_method="deterministic",
            )
            db.add(det)
            db.commit()
            return SmsIntelligenceService.get_candidate(db, business.id, cand.id)

        dup_warning, dup_cand_id, dup_rec_type, dup_rec_id = (
            (None, None, None, None)
            if not src.auto_detect_duplicates
            else SmsIntelligenceService._detect_duplicates(
                db,
                business_id=business.id,
                message_hash=msg_hash,
                tx_ref=parsed.transaction_reference,
                amount=parsed.amount,
                direction=parsed.direction,
                received_at=rec_at,
            )
        )

        initial_status = (
            "duplicate"
            if dup_rec_type in {"sale_payment", "purchase_payment", "account_transfer", "income_record", "expense_record"}
            and parsed.transaction_reference
            else "pending"
        )

        cand = TransactionMessageCandidate(
            business_id=business.id,
            source_id=src.id,
            submitted_by_user_id=actor.id,
            input_method=payload.input_method,
            message_hash=msg_hash,
            sanitized_preview=parsed.sanitized_preview,
            sender_label=payload.sender_label,
            status=initial_status,
            is_otp_filtered=False,
            received_at=rec_at,
            expires_at=exp_at,
        )
        db.add(cand)
        db.flush()

        det = TransactionDetectionResult(
            business_id=business.id,
            candidate_id=cand.id,
            is_financial_transaction=parsed.is_financial_transaction,
            transaction_category=parsed.transaction_category,
            direction=parsed.direction,
            amount=parsed.amount,
            fee_amount=parsed.fee_amount,
            reported_balance=parsed.reported_balance,
            currency=parsed.currency,
            counterparty_name=parsed.counterparty_name,
            account_hint=parsed.account_hint,
            provider_name=parsed.provider_name,
            transaction_reference=parsed.transaction_reference,
            transaction_date=rec_at,
            description=parsed.description,
            confidence_score=parsed.confidence_score,
            parser_method="deterministic",
            duplicate_warning=dup_warning,
            duplicate_of_candidate_id=dup_cand_id,
            duplicate_of_record_type=dup_rec_type,
            duplicate_of_record_id=dup_rec_id,
        )
        db.add(det)

        for sug in SmsIntelligenceService._build_match_suggestions(
            db,
            business=business,
            candidate_id=cand.id,
            direction=parsed.direction,
            amount=parsed.amount,
            counterparty=parsed.counterparty_name,
            provider_name=parsed.provider_name,
        ):
            db.add(sug)

        db.commit()
        return SmsIntelligenceService.get_candidate(db, business.id, cand.id)

    @staticmethod
    def list_candidates(
        db: Session,
        business_id: uuid.UUID,
        *,
        status_filter: str | None = None,
        limit: int = 50,
    ) -> list[TransactionCandidateResponse]:
        stmt = (
            select(TransactionMessageCandidate)
            .options(
                joinedload(TransactionMessageCandidate.detection),
                joinedload(TransactionMessageCandidate.suggestions),
            )
            .where(TransactionMessageCandidate.business_id == business_id)
        )
        if status_filter:
            stmt = stmt.where(TransactionMessageCandidate.status == status_filter)
        rows = list(
            db.scalars(
                stmt.order_by(TransactionMessageCandidate.created_at.desc()).limit(limit)
            )
            .unique()
            .all()
        )
        return [TransactionCandidateResponse.model_validate(r) for r in rows]

    @staticmethod
    def get_candidate(
        db: Session, business_id: uuid.UUID, candidate_id: uuid.UUID
    ) -> TransactionCandidateResponse:
        row = db.scalar(
            select(TransactionMessageCandidate)
            .options(
                joinedload(TransactionMessageCandidate.detection),
                joinedload(TransactionMessageCandidate.suggestions),
            )
            .where(
                TransactionMessageCandidate.id == candidate_id,
                TransactionMessageCandidate.business_id == business_id,
            )
        )
        if row is None:
            raise NotFoundError("Transaction message candidate not found")
        return TransactionCandidateResponse.model_validate(row)

    @staticmethod
    def confirm_candidate(
        db: Session,
        *,
        context: BusinessContext,
        actor: User,
        candidate_id: uuid.UUID,
        payload: ConfirmSmsCandidateRequest,
    ) -> TransactionCandidateResponse:
        cand = db.scalar(
            select(TransactionMessageCandidate)
            .options(joinedload(TransactionMessageCandidate.detection))
            .where(
                TransactionMessageCandidate.id == candidate_id,
                TransactionMessageCandidate.business_id == context.business.id,
            )
            .with_for_update(of=TransactionMessageCandidate)
        )
        if cand is None or cand.detection is None:
            raise NotFoundError("Transaction candidate not found")
        if cand.status == "confirmed":
            raise ConflictError("This SMS candidate has already been confirmed and posted")
        if cand.status == "ignored_otp":
            raise ValidationDomainError("OTP messages cannot be posted as transactions")
        if cand.status == "rejected":
            raise ConflictError("Rejected candidates cannot be confirmed")

        det = cand.detection
        effective_amount = payload.amount or det.amount
        if effective_amount is None or effective_amount <= Decimal("0"):
            raise ValidationDomainError(
                "A positive transaction amount is required to confirm this entry"
            )

        required_perm = {
            "sale_payment": "sale:payment",
            "purchase_payment": "purchase:payment",
            "bank_transfer": "finance:manage",
            "expense": "expense:write",
            "income": "income:write",
        }[payload.action_type]
        if required_perm not in context.permissions:
            raise AuthorizationError(
                f"Insufficient permissions to post {payload.action_type} ({required_perm})"
            )

        idemp = f"sms:{cand.id}"
        ref = payload.reference_number or det.transaction_reference
        created_id: uuid.UUID

        if payload.action_type == "sale_payment":
            if payload.sale_id is None:
                raise ValidationDomainError("sale_id is required for sale_payment confirmation")
            res = SaleService.record_payment(
                db,
                business=context.business,
                actor_user=actor,
                sale_id=payload.sale_id,
                payload=SalePaymentCreateRequest(
                    amount=effective_amount,
                    payment_method=payload.payment_method,
                    financial_account_id=payload.financial_account_id,
                    reference_number=ref,
                    notes=payload.notes or f"Confirmed from SMS ({det.provider_name or cand.input_method})",
                    idempotency_key=idemp,
                ),
            )
            created_id = res.id
        elif payload.action_type == "purchase_payment":
            if payload.purchase_id is None:
                raise ValidationDomainError(
                    "purchase_id is required for purchase_payment confirmation"
                )
            res = PurchaseService.record_payment(
                db,
                business=context.business,
                actor_user=actor,
                purchase_id=payload.purchase_id,
                payload=PurchasePaymentCreateRequest(
                    amount=effective_amount,
                    payment_method=payload.payment_method,
                    financial_account_id=payload.financial_account_id,
                    reference_number=ref,
                    notes=payload.notes or f"Confirmed from SMS ({det.provider_name or cand.input_method})",
                    idempotency_key=idemp,
                ),
            )
            created_id = res.id
        elif payload.action_type == "bank_transfer":
            if payload.from_account_id is None or payload.to_account_id is None:
                raise ValidationDomainError(
                    "from_account_id and to_account_id are required for bank_transfer"
                )
            res = FinanceService.transfer_funds(
                db,
                business=context.business,
                actor_user=actor,
                payload=AccountTransferCreateRequest(
                    from_account_id=payload.from_account_id,
                    to_account_id=payload.to_account_id,
                    amount=effective_amount,
                    reference_number=ref,
                    notes=payload.notes or "Confirmed from SMS transfer",
                    idempotency_key=idemp,
                ),
            )
            created_id = res.id
        elif payload.action_type == "expense":
            if payload.category_id is None:
                raise ValidationDomainError("category_id is required for expense confirmation")
            res = FinanceService.create_expense(
                db,
                business=context.business,
                actor_user=actor,
                payload=ExpenseCreateRequest(
                    category_id=payload.category_id,
                    financial_account_id=payload.financial_account_id,
                    payee_name=det.counterparty_name,
                    description=payload.description or det.description or "SMS Confirmed Expense",
                    amount=effective_amount,
                    payment_method=payload.payment_method,
                    is_paid=True,
                    external_reference=ref,
                    notes=payload.notes,
                    status="posted",
                    idempotency_key=idemp,
                ),
            )
            created_id = res.id
        else:
            if payload.category_id is None:
                raise ValidationDomainError("category_id is required for income confirmation")
            res = FinanceService.create_income_record(
                db,
                business=context.business,
                actor_user=actor,
                payload=IncomeCreateRequest(
                    category_id=payload.category_id,
                    financial_account_id=payload.financial_account_id,
                    description=payload.description or det.description or "SMS Confirmed Income",
                    amount=effective_amount,
                    payment_method=payload.payment_method,
                    external_reference=ref,
                    notes=payload.notes,
                    status="posted",
                    idempotency_key=idemp,
                ),
            )
            created_id = res.id

        # Optional separate fee posting when user requests fee tracking
        if payload.record_fee_separately and det.fee_amount and det.fee_amount > Decimal("0"):
            if "expense:write" not in context.permissions:
                raise AuthorizationError("expense:write permission required to record fee separately")
            fee_cat_id = payload.fee_category_id
            if fee_cat_id is None:
                fee_cat = db.scalar(
                    select(ExpenseCategory).where(
                        ExpenseCategory.business_id == context.business.id,
                        ExpenseCategory.is_active.is_(True),
                    )
                )
                if fee_cat is None:
                    raise ValidationDomainError("No active expense category found for fee")
                fee_cat_id = fee_cat.id
            FinanceService.create_expense(
                db,
                business=context.business,
                actor_user=actor,
                payload=ExpenseCreateRequest(
                    category_id=fee_cat_id,
                    financial_account_id=payload.financial_account_id,
                    description=f"Transaction fee ({det.provider_name or 'SMS'})",
                    amount=det.fee_amount,
                    payment_method=payload.payment_method,
                    is_paid=True,
                    external_reference=f"{ref}-FEE" if ref else None,
                    status="posted",
                    idempotency_key=f"sms-fee:{cand.id}",
                ),
            )

        # Reload candidate after underlying service commit and update confirmation metadata
        cand_refreshed = db.scalar(
            select(TransactionMessageCandidate)
            .options(joinedload(TransactionMessageCandidate.detection))
            .where(TransactionMessageCandidate.id == cand.id)
        )
        assert cand_refreshed is not None and cand_refreshed.detection is not None
        cand_refreshed.status = "confirmed"
        cand_refreshed.detection.confirmed_action_type = payload.action_type
        cand_refreshed.detection.confirmed_record_id = created_id
        cand_refreshed.detection.confirmed_by_user_id = actor.id
        cand_refreshed.detection.confirmed_at = utc_now()
        db.add(
            AuditLog(
                business_id=context.business.id,
                actor_user_id=actor.id,
                action="sms_candidate.confirmed",
                target_type=payload.action_type,
                target_id=created_id,
                details_json=f'{{"candidate_id":"{cand.id}","amount":"{effective_amount}"}}',
            )
        )
        db.commit()
        return SmsIntelligenceService.get_candidate(db, context.business.id, cand.id)

    @staticmethod
    def reject_candidate(
        db: Session,
        *,
        business_id: uuid.UUID,
        actor: User,
        candidate_id: uuid.UUID,
        reason: str,
    ) -> TransactionCandidateResponse:
        cand = db.scalar(
            select(TransactionMessageCandidate)
            .options(joinedload(TransactionMessageCandidate.detection))
            .where(
                TransactionMessageCandidate.id == candidate_id,
                TransactionMessageCandidate.business_id == business_id,
            )
        )
        if cand is None or cand.detection is None:
            raise NotFoundError("Transaction candidate not found")
        if cand.status == "confirmed":
            raise ConflictError("Confirmed candidates cannot be rejected")
        cand.status = "rejected"
        cand.detection.rejection_reason = reason
        db.add(
            AuditLog(
                business_id=business_id,
                actor_user_id=actor.id,
                action="sms_candidate.rejected",
                target_type="transaction_message_candidate",
                target_id=cand.id,
                details_json=f'{{"reason":"{reason[:120]}"}}',
            )
        )
        db.commit()
        return SmsIntelligenceService.get_candidate(db, business_id, cand.id)

    @staticmethod
    def purge_expired(db: Session, business_id: uuid.UUID) -> int:
        now = utc_now()
        result = db.execute(
            delete(TransactionMessageCandidate).where(
                TransactionMessageCandidate.business_id == business_id,
                TransactionMessageCandidate.expires_at.is_not(None),
                TransactionMessageCandidate.expires_at <= now,
                TransactionMessageCandidate.status != "confirmed",
            )
        )
        db.commit()
        return int(result.rowcount or 0)

    @staticmethod
    def _resolve_provider_code(provider_name: str | None) -> str | None:
        if not provider_name:
            return None
        code = _PROVIDER_NAME_TO_CODE.get(provider_name.strip().lower())
        if code:
            return code
        low = provider_name.lower()
        for k, name in PROVIDER_CODE_TO_NAME.items():
            if k in low or name.lower() in low:
                return k
        return None

    @staticmethod
    def get_balance_summary(
        db: Session, business: Business
    ) -> SmsProviderBalanceSummaryResponse:
        src = db.scalar(
            select(SmsProcessingSource).where(
                SmsProcessingSource.business_id == business.id,
                SmsProcessingSource.source_type == "android_sms_limited",
            )
        )
        selected_providers = (
            src.selected_providers if src is not None else ["telebirr", "cbe"]
        )
        selected_set = set(selected_providers)

        rows = db.execute(
            select(TransactionDetectionResult, TransactionMessageCandidate)
            .join(
                TransactionMessageCandidate,
                TransactionDetectionResult.candidate_id == TransactionMessageCandidate.id,
            )
            .where(
                TransactionDetectionResult.business_id == business.id,
                TransactionMessageCandidate.status.notin_(("ignored_otp", "rejected")),
            )
            .order_by(
                TransactionMessageCandidate.received_at.desc(),
                TransactionDetectionResult.created_at.desc(),
            )
            .limit(300)
        ).all()

        latest_by_key: dict[tuple[str, str], SmsAccountBalanceResponse] = {}
        providers_with_specific_acct: set[str] = set()
        inflow_total = Decimal("0.00")
        outflow_total = Decimal("0.00")

        for det, cand in rows:
            pcode = SmsIntelligenceService._resolve_provider_code(det.provider_name)
            if pcode is None:
                continue
            if selected_set and pcode not in selected_set:
                continue
            if det.amount is not None:
                if det.direction == "inflow":
                    inflow_total += det.amount
                elif det.direction in {"outflow", "fee"}:
                    outflow_total += det.amount

            if det.reported_balance is None:
                continue
            if det.account_hint:
                providers_with_specific_acct.add(pcode)
            acct_key = det.account_hint or "default"
            key = (pcode, acct_key)
            if key in latest_by_key:
                continue
            latest_by_key[key] = SmsAccountBalanceResponse(
                provider_code=pcode,
                provider_name=det.provider_name or PROVIDER_CODE_TO_NAME.get(pcode, pcode),
                account_hint=det.account_hint,
                balance=det.reported_balance,
                currency=det.currency or business.default_currency,
                last_message_at=cand.received_at,
                last_transaction_reference=det.transaction_reference,
                last_direction=det.direction,
                last_amount=det.amount,
            )

        accounts = [
            acc
            for (pcode, acct_key), acc in latest_by_key.items()
            if not (acct_key == "default" and pcode in providers_with_specific_acct)
        ]
        total_bal = sum((a.balance for a in accounts), Decimal("0.00")).quantize(
            Decimal("0.01")
        )
        return SmsProviderBalanceSummaryResponse(
            currency=business.default_currency,
            total_balance=total_bal,
            recent_inflow_total=inflow_total.quantize(Decimal("0.01")),
            recent_outflow_total=outflow_total.quantize(Decimal("0.01")),
            selected_providers=selected_providers,
            accounts=accounts,
        )

    @staticmethod
    def sync_batch(
        db: Session,
        *,
        business: Business,
        actor: User,
        payload: SmsBatchSyncRequest,
    ) -> SmsBatchSyncResponse:
        SmsIntelligenceService.ensure_default_sources(db, business.id)
        src = db.scalar(
            select(SmsProcessingSource).where(
                SmsProcessingSource.business_id == business.id,
                SmsProcessingSource.source_type == payload.input_method,
            )
        )
        if src is None or not src.is_enabled:
            raise ValidationDomainError(
                f"Input channel '{payload.input_method}' is disabled for this business"
            )
        if not src.consent_granted:
            raise ValidationDomainError(
                f"Explicit user consent is required for '{payload.input_method}' before syncing messages."
            )

        selected_set = set(src.selected_providers)
        ordered = sorted(
            payload.messages,
            key=lambda m: m.received_at or utc_now(),
        )

        created_ids: list[uuid.UUID] = []
        skipped_duplicates = 0
        otp_filtered_count = 0
        ignored_unselected = 0

        for item in ordered:
            parsed = parse_transaction_message(
                item.message_text,
                sender_label=item.sender_label,
                filter_otp=src.filter_otp,
            )
            if parsed.is_otp:
                otp_filtered_count += 1
                continue
            if selected_set and parsed.provider_code not in selected_set:
                ignored_unselected += 1
                continue
            if not parsed.is_financial_transaction:
                continue

            norm_text = " ".join(item.message_text.strip().split())
            msg_hash = hashlib.sha256(norm_text.encode("utf-8")).hexdigest()

            existing_hash = db.scalar(
                select(TransactionMessageCandidate.id).where(
                    TransactionMessageCandidate.business_id == business.id,
                    TransactionMessageCandidate.message_hash == msg_hash,
                )
            )
            if existing_hash is not None:
                skipped_duplicates += 1
                continue

            if parsed.transaction_reference:
                existing_ref = db.scalar(
                    select(TransactionDetectionResult.id).where(
                        TransactionDetectionResult.business_id == business.id,
                        func.upper(TransactionDetectionResult.transaction_reference)
                        == parsed.transaction_reference.upper(),
                        TransactionDetectionResult.direction == parsed.direction,
                    )
                )
                if existing_ref is not None:
                    skipped_duplicates += 1
                    continue

            rec_at = item.received_at or utc_now()
            exp_at = rec_at + timedelta(days=src.retention_days)

            dup_warning, dup_cand_id, dup_rec_type, dup_rec_id = (
                (None, None, None, None)
                if not src.auto_detect_duplicates
                else SmsIntelligenceService._detect_duplicates(
                    db,
                    business_id=business.id,
                    message_hash=msg_hash,
                    tx_ref=parsed.transaction_reference,
                    amount=parsed.amount,
                    direction=parsed.direction,
                    received_at=rec_at,
                )
            )
            initial_status = (
                "duplicate"
                if dup_rec_type
                in {
                    "sale_payment",
                    "purchase_payment",
                    "account_transfer",
                    "income_record",
                    "expense_record",
                }
                and parsed.transaction_reference
                else "pending"
            )

            cand = TransactionMessageCandidate(
                business_id=business.id,
                source_id=src.id,
                submitted_by_user_id=actor.id,
                input_method=payload.input_method,
                message_hash=msg_hash,
                sanitized_preview=parsed.sanitized_preview,
                sender_label=item.sender_label,
                status=initial_status,
                is_otp_filtered=False,
                received_at=rec_at,
                expires_at=exp_at,
            )
            db.add(cand)
            db.flush()

            det = TransactionDetectionResult(
                business_id=business.id,
                candidate_id=cand.id,
                is_financial_transaction=parsed.is_financial_transaction,
                transaction_category=parsed.transaction_category,
                direction=parsed.direction,
                amount=parsed.amount,
                fee_amount=parsed.fee_amount,
                reported_balance=parsed.reported_balance,
                currency=parsed.currency,
                counterparty_name=parsed.counterparty_name,
                account_hint=parsed.account_hint,
                provider_name=parsed.provider_name,
                transaction_reference=parsed.transaction_reference,
                transaction_date=rec_at,
                description=parsed.description,
                confidence_score=parsed.confidence_score,
                parser_method="deterministic",
                duplicate_warning=dup_warning,
                duplicate_of_candidate_id=dup_cand_id,
                duplicate_of_record_type=dup_rec_type,
                duplicate_of_record_id=dup_rec_id,
            )
            db.add(det)

            for sug in SmsIntelligenceService._build_match_suggestions(
                db,
                business=business,
                candidate_id=cand.id,
                direction=parsed.direction,
                amount=parsed.amount,
                counterparty=parsed.counterparty_name,
                provider_name=parsed.provider_name,
            ):
                db.add(sug)

            db.flush()
            created_ids.append(cand.id)

        if created_ids:
            db.add(
                AuditLog(
                    business_id=business.id,
                    actor_user_id=actor.id,
                    action="sms_batch.synced",
                    target_type="sms_processing_source",
                    target_id=src.id,
                    details_json=f'{{"ingested":{len(created_ids)},"skipped_duplicates":{skipped_duplicates}}}',
                )
            )
        db.commit()

        candidates = [
            SmsIntelligenceService.get_candidate(db, business.id, cid)
            for cid in created_ids
        ]
        balance_summary = SmsIntelligenceService.get_balance_summary(db, business)
        return SmsBatchSyncResponse(
            ingested_count=len(candidates),
            skipped_duplicates=skipped_duplicates,
            otp_filtered_count=otp_filtered_count,
            ignored_unselected_provider_count=ignored_unselected,
            candidates=candidates,
            balance_summary=balance_summary,
        )
