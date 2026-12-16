"""Phase 7 REST API routes: SMS Transaction Intelligence and Smart Integrations."""

import uuid

from fastapi import APIRouter, Depends, Header, Query, Request, Response, status
from fastapi.responses import PlainTextResponse
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_permission
from app.core.config import Settings, get_settings
from app.core.exceptions import ValidationDomainError
from app.database.session import get_db
from app.models.user import User
from app.permissions.guard import BusinessContext
from app.schemas.common import ApiResponse
from app.schemas.integrations import (
    BusinessIntegrationConfigureRequest,
    BusinessIntegrationResponse,
    ConfirmSmsCandidateRequest,
    IntegrationCsvImportRequest,
    IntegrationCsvImportResponse,
    IntegrationProviderResponse,
    IntegrationSyncLogResponse,
    IntegrationTestResultResponse,
    IntegrationWebhookPayload,
    RejectSmsCandidateRequest,
    SmsBatchSyncRequest,
    SmsBatchSyncResponse,
    SmsProviderBalanceSummaryResponse,
    SmsPurgeResponse,
    SmsSourceConfigResponse,
    SmsSourceConfigUpdateRequest,
    SmsSubmitMessageRequest,
    TransactionCandidateResponse,
)
from app.services.integration_service import IntegrationService
from app.services.sms_intelligence_service import SmsIntelligenceService

router = APIRouter(tags=["SMS Intelligence & Smart Integrations"])


# ---------------------------------------------------------------------------
# SMS Intelligence Routes
# ---------------------------------------------------------------------------


@router.get(
    "/businesses/{business_id}/sms-intelligence/sources",
    response_model=ApiResponse[list[SmsSourceConfigResponse]],
)
def list_sms_sources(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sms:read")),
) -> ApiResponse[list[SmsSourceConfigResponse]]:
    return ApiResponse(data=SmsIntelligenceService.list_sources(db, context.business))


@router.patch(
    "/businesses/{business_id}/sms-intelligence/sources/{source_type}",
    response_model=ApiResponse[SmsSourceConfigResponse],
)
def update_sms_source(
    source_type: str,
    payload: SmsSourceConfigUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sms:process")),
) -> ApiResponse[SmsSourceConfigResponse]:
    return ApiResponse(
        data=SmsIntelligenceService.update_source(
            db,
            business=context.business,
            actor=current_user,
            source_type=source_type,
            payload=payload,
        )
    )


@router.post(
    "/businesses/{business_id}/sms-intelligence/messages",
    response_model=ApiResponse[TransactionCandidateResponse],
    status_code=status.HTTP_201_CREATED,
)
def submit_sms_message(
    payload: SmsSubmitMessageRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sms:process")),
) -> ApiResponse[TransactionCandidateResponse]:
    return ApiResponse(
        data=SmsIntelligenceService.submit_message(
            db, business=context.business, actor=current_user, payload=payload
        )
    )


@router.get(
    "/businesses/{business_id}/sms-intelligence/candidates",
    response_model=ApiResponse[list[TransactionCandidateResponse]],
)
def list_sms_candidates(
    status_filter: str | None = Query(default=None, alias="status"),
    limit: int = Query(default=50, ge=1, le=200),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sms:read")),
) -> ApiResponse[list[TransactionCandidateResponse]]:
    return ApiResponse(
        data=SmsIntelligenceService.list_candidates(
            db, context.business.id, status_filter=status_filter, limit=limit
        )
    )


@router.get(
    "/businesses/{business_id}/sms-intelligence/candidates/{candidate_id}",
    response_model=ApiResponse[TransactionCandidateResponse],
)
def get_sms_candidate(
    candidate_id: uuid.UUID,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sms:read")),
) -> ApiResponse[TransactionCandidateResponse]:
    return ApiResponse(
        data=SmsIntelligenceService.get_candidate(db, context.business.id, candidate_id)
    )


@router.post(
    "/businesses/{business_id}/sms-intelligence/candidates/{candidate_id}/confirm",
    response_model=ApiResponse[TransactionCandidateResponse],
)
def confirm_sms_candidate(
    candidate_id: uuid.UUID,
    payload: ConfirmSmsCandidateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sms:confirm")),
) -> ApiResponse[TransactionCandidateResponse]:
    return ApiResponse(
        data=SmsIntelligenceService.confirm_candidate(
            db,
            context=context,
            actor=current_user,
            candidate_id=candidate_id,
            payload=payload,
        )
    )


@router.post(
    "/businesses/{business_id}/sms-intelligence/candidates/{candidate_id}/reject",
    response_model=ApiResponse[TransactionCandidateResponse],
)
def reject_sms_candidate(
    candidate_id: uuid.UUID,
    payload: RejectSmsCandidateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sms:process")),
) -> ApiResponse[TransactionCandidateResponse]:
    return ApiResponse(
        data=SmsIntelligenceService.reject_candidate(
            db,
            business_id=context.business.id,
            actor=current_user,
            candidate_id=candidate_id,
            reason=payload.reason,
        )
    )


@router.delete(
    "/businesses/{business_id}/sms-intelligence/candidates/expired",
    response_model=ApiResponse[SmsPurgeResponse],
)
def purge_expired_sms_candidates(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sms:process")),
) -> ApiResponse[SmsPurgeResponse]:
    deleted = SmsIntelligenceService.purge_expired(db, context.business.id)
    return ApiResponse(data=SmsPurgeResponse(deleted_count=deleted))


@router.get(
    "/businesses/{business_id}/sms-intelligence/balances",
    response_model=ApiResponse[SmsProviderBalanceSummaryResponse],
)
def get_sms_provider_balances(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("sms:read")),
) -> ApiResponse[SmsProviderBalanceSummaryResponse]:
    return ApiResponse(
        data=SmsIntelligenceService.get_balance_summary(db, context.business)
    )


@router.post(
    "/businesses/{business_id}/sms-intelligence/sync-batch",
    response_model=ApiResponse[SmsBatchSyncResponse],
)
def sync_sms_batch(
    payload: SmsBatchSyncRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("sms:process")),
) -> ApiResponse[SmsBatchSyncResponse]:
    return ApiResponse(
        data=SmsIntelligenceService.sync_batch(
            db, business=context.business, actor=current_user, payload=payload
        )
    )


# ---------------------------------------------------------------------------
# Smart Integrations Routes
# ---------------------------------------------------------------------------


@router.get(
    "/integrations/providers",
    response_model=ApiResponse[list[IntegrationProviderResponse]],
)
def list_integration_providers(
    db: Session = Depends(get_db),
    _current_user: User = Depends(get_current_user),
) -> ApiResponse[list[IntegrationProviderResponse]]:
    return ApiResponse(data=IntegrationService.list_providers(db))


@router.get(
    "/businesses/{business_id}/integrations",
    response_model=ApiResponse[list[BusinessIntegrationResponse]],
)
def list_business_integrations(
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("integrations:read")),
) -> ApiResponse[list[BusinessIntegrationResponse]]:
    return ApiResponse(
        data=IntegrationService.list_business_integrations(db, context.business.id)
    )


@router.put(
    "/businesses/{business_id}/integrations/{provider_code}",
    response_model=ApiResponse[BusinessIntegrationResponse],
)
def configure_business_integration(
    provider_code: str,
    payload: BusinessIntegrationConfigureRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("integrations:manage")),
    settings: Settings = Depends(get_settings),
) -> ApiResponse[BusinessIntegrationResponse]:
    return ApiResponse(
        data=IntegrationService.configure_integration(
            db,
            business=context.business,
            actor=current_user,
            provider_code=provider_code,
            payload=payload,
            settings=settings,
        )
    )


@router.post(
    "/businesses/{business_id}/integrations/{provider_code}/test",
    response_model=ApiResponse[IntegrationTestResultResponse],
)
def test_business_integration(
    provider_code: str,
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("integrations:read")),
    settings: Settings = Depends(get_settings),
) -> ApiResponse[IntegrationTestResultResponse]:
    return ApiResponse(
        data=IntegrationService.test_integration(
            db,
            business_id=context.business.id,
            provider_code=provider_code,
            settings=settings,
        )
    )


@router.post(
    "/businesses/{business_id}/integrations/{provider_code}/webhook",
    response_model=ApiResponse[dict[str, str]],
)
async def receive_integration_webhook(
    provider_code: str,
    request: Request,
    x_bizledger_signature: str | None = Header(default=None, alias="X-BizLedger-Signature"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("integrations:manage")),
    settings: Settings = Depends(get_settings),
) -> ApiResponse[dict[str, str]]:
    raw_body = await request.body()
    if len(raw_body) > settings.max_upload_bytes:
        raise ValidationDomainError("Webhook payload exceeds maximum allowed size")
    try:
        payload = IntegrationWebhookPayload.model_validate_json(raw_body)
    except Exception as exc:
        raise ValidationDomainError("Invalid webhook JSON payload") from exc
    return ApiResponse(
        data=IntegrationService.ingest_webhook(
            db,
            business=context.business,
            actor=current_user,
            provider_code=provider_code,
            raw_body=raw_body,
            signature_header=x_bizledger_signature,
            payload=payload,
        )
    )


@router.post(
    "/businesses/{business_id}/integrations/csv/import",
    response_model=ApiResponse[IntegrationCsvImportResponse],
)
def import_csv_transactions(
    payload: IntegrationCsvImportRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("integrations:manage")),
) -> ApiResponse[IntegrationCsvImportResponse]:
    return ApiResponse(
        data=IntegrationService.import_csv_statement(
            db,
            business=context.business,
            actor=current_user,
            csv_content=payload.csv_content,
            provider_hint=payload.provider_hint,
        )
    )


@router.get("/businesses/{business_id}/integrations/csv/export")
def export_csv_transactions(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
    context: BusinessContext = Depends(require_permission("integrations:read")),
) -> Response:
    csv_text = IntegrationService.export_ledger_csv(
        db, business=context.business, actor=current_user
    )
    return PlainTextResponse(
        content=csv_text,
        media_type="text/csv",
        headers={"Content-Disposition": 'attachment; filename="bizledger-transactions.csv"'},
    )


@router.get(
    "/businesses/{business_id}/integrations/logs",
    response_model=ApiResponse[list[IntegrationSyncLogResponse]],
)
def list_integration_sync_logs(
    limit: int = Query(default=40, ge=1, le=200),
    db: Session = Depends(get_db),
    context: BusinessContext = Depends(require_permission("integrations:read")),
) -> ApiResponse[list[IntegrationSyncLogResponse]]:
    return ApiResponse(
        data=IntegrationService.list_sync_logs(db, context.business.id, limit=limit)
    )
