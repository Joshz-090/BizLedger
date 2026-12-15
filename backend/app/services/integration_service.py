"""Phase 7 Smart Integrations: Provider catalog, encrypted secret config, HMAC webhooks & CSV import/export."""

from abc import ABC, abstractmethod
import base64
import csv
from dataclasses import dataclass
import hashlib
import hmac
import io
import json
import uuid

from cryptography.fernet import Fernet
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.core.exceptions import AuthorizationError, NotFoundError, ValidationDomainError
from app.database.base import utc_now
from app.models.business import AuditLog, Business
from app.models.integrations import (
    BusinessIntegration,
    IntegrationEvent,
    IntegrationProvider,
    IntegrationSyncLog,
)
from app.models.purchases import Purchase
from app.models.sales import Sale
from app.models.user import User
from app.schemas.integrations import (
    BusinessIntegrationConfigureRequest,
    BusinessIntegrationResponse,
    IntegrationCsvImportResponse,
    IntegrationProviderResponse,
    IntegrationSyncLogResponse,
    IntegrationTestResultResponse,
    IntegrationWebhookPayload,
    SmsSubmitMessageRequest,
)
from app.services.sms_intelligence_service import SmsIntelligenceService


@dataclass(frozen=True)
class ProviderSpec:
    code: str
    name: str
    category: str
    is_sandbox_supported: bool
    is_live_supported: bool
    capabilities: tuple[str, ...]
    limitations_note: str


class IntegrationProviderAdapter(ABC):
    """Isolated interface implemented for each external bank/mobile-money/notification/file adapter."""

    spec: ProviderSpec

    @abstractmethod
    def test_connection(
        self, *, config: dict[str, str], environment: str
    ) -> tuple[bool, str]:
        """Validate configuration shape or sandbox connectivity without exposing credentials."""


class StaticAdapter(IntegrationProviderAdapter):
    def __init__(self, spec: ProviderSpec, required_keys: tuple[str, ...]) -> None:
        self.spec = spec
        self.required_keys = required_keys

    def test_connection(
        self, *, config: dict[str, str], environment: str
    ) -> tuple[bool, str]:
        missing = [k for k in self.required_keys if not (config.get(k) or "").strip()]
        if missing:
            return False, f"Missing required configuration fields: {', '.join(missing)}"
        if environment == "production" and not self.spec.is_live_supported:
            return (
                False,
                f"{self.spec.name} live production execution requires approved merchant API credentials; sandbox/webhook & CSV remain supported.",
            )
        return True, f"{self.spec.name} ({environment}) configuration verified."


_ADAPTERS: tuple[StaticAdapter, ...] = (
    StaticAdapter(
        ProviderSpec(
            code="csv_export",
            name="CSV / Statement Import & Export",
            category="files",
            is_sandbox_supported=True,
            is_live_supported=True,
            capabilities=("csv_import", "csv_export"),
            limitations_note="Fully operational locally; imports route to SMS/Transaction review queue without auto-posting.",
        ),
        required_keys=(),
    ),
    StaticAdapter(
        ProviderSpec(
            code="telebirr",
            name="Ethio Telecom Telebirr",
            category="mobile_money",
            is_sandbox_supported=True,
            is_live_supported=False,
            capabilities=("webhook_receive", "sms_match"),
            limitations_note="Requires official Ethio telecom Telebirr Merchant AppID & Fabric credentials for live API; HMAC webhooks & SMS parsing work out of the box.",
        ),
        required_keys=("merchant_app_id",),
    ),
    StaticAdapter(
        ProviderSpec(
            code="cbe",
            name="Commercial Bank of Ethiopia (CBE / CBE Birr)",
            category="bank",
            is_sandbox_supported=True,
            is_live_supported=False,
            capabilities=("statement_csv", "webhook_receive", "sms_match"),
            limitations_note="Official CBE corporate API access requires direct bank onboarding; statement CSV & SMS parsing are fully active.",
        ),
        required_keys=("account_alias",),
    ),
    StaticAdapter(
        ProviderSpec(
            code="chapa",
            name="Chapa Payment Gateway",
            category="payment_gateway",
            is_sandbox_supported=True,
            is_live_supported=False,
            capabilities=("webhook_receive", "payment_reconciliation"),
            limitations_note="Requires Chapa secret key for live verification; sandbox webhook verification is supported.",
        ),
        required_keys=("public_key",),
    ),
    StaticAdapter(
        ProviderSpec(
            code="amole",
            name="Dashen Bank Amole",
            category="mobile_money",
            is_sandbox_supported=True,
            is_live_supported=False,
            capabilities=("webhook_receive", "sms_match"),
            limitations_note="Requires Amole merchant gateway keys for live settlement checks.",
        ),
        required_keys=("merchant_id",),
    ),
    StaticAdapter(
        ProviderSpec(
            code="email_notify",
            name="Email Alerts (SMTP / Provider Hook)",
            category="notifications",
            is_sandbox_supported=True,
            is_live_supported=False,
            capabilities=("alert_dispatch",),
            limitations_note="Records in-app alerts immediately; external email delivery requires configured SMTP credentials.",
        ),
        required_keys=("recipient_email",),
    ),
    StaticAdapter(
        ProviderSpec(
            code="push_notify",
            name="Mobile Push Notifications (FCM Ready)",
            category="notifications",
            is_sandbox_supported=True,
            is_live_supported=False,
            capabilities=("alert_dispatch",),
            limitations_note="In-app notification feed is live; Firebase Cloud Messaging requires Firebase server credentials.",
        ),
        required_keys=(),
    ),
)

_ADAPTER_BY_CODE = {a.spec.code: a for a in _ADAPTERS}


def _derive_fernet(settings: Settings) -> Fernet:
    raw = (settings.integration_encryption_key or settings.app_secret_key or "bizledger-local-dev-key").encode("utf-8")
    digest = hashlib.sha256(raw).digest()
    return Fernet(base64.urlsafe_b64encode(digest))


def _mask_config(config: dict[str, str]) -> str:
    masked: dict[str, str] = {}
    for k, v in config.items():
        val = str(v)
        if any(s in k.lower() for s in ("secret", "key", "token", "password")):
            masked[k] = f"***{val[-4:]}" if len(val) >= 4 else "****"
        else:
            masked[k] = val
    return json.dumps(masked, sort_keys=True)


class IntegrationService:
    """Manages provider metadata, encrypted integration config, verified webhooks & CSV I/O."""

    @staticmethod
    def ensure_providers_seeded(db: Session) -> None:
        existing = {
            p.code: p
            for p in db.scalars(select(IntegrationProvider)).all()
        }
        changed = False
        for adapter in _ADAPTERS:
            sp = adapter.spec
            if sp.code not in existing:
                db.add(
                    IntegrationProvider(
                        code=sp.code,
                        name=sp.name,
                        category=sp.category,
                        is_sandbox_supported=sp.is_sandbox_supported,
                        is_live_supported=sp.is_live_supported,
                        capabilities_json=json.dumps(list(sp.capabilities)),
                        limitations_note=sp.limitations_note,
                    )
                )
                changed = True
        if changed:
            db.flush()

    @staticmethod
    def list_providers(db: Session) -> list[IntegrationProviderResponse]:
        IntegrationService.ensure_providers_seeded(db)
        db.commit()
        rows = list(
            db.scalars(
                select(IntegrationProvider).order_by(IntegrationProvider.name.asc())
            ).all()
        )
        return [
            IntegrationProviderResponse(
                code=r.code,
                name=r.name,
                category=r.category,
                is_sandbox_supported=r.is_sandbox_supported,
                is_live_supported=r.is_live_supported,
                capabilities=json.loads(r.capabilities_json or "[]"),
                limitations_note=r.limitations_note,
            )
            for r in rows
        ]

    @staticmethod
    def list_business_integrations(
        db: Session, business_id: uuid.UUID
    ) -> list[BusinessIntegrationResponse]:
        rows = list(
            db.scalars(
                select(BusinessIntegration)
                .where(BusinessIntegration.business_id == business_id)
                .order_by(BusinessIntegration.provider_code.asc())
            ).all()
        )
        return [
            BusinessIntegrationResponse(
                id=r.id,
                business_id=r.business_id,
                provider_code=r.provider_code,
                display_name=r.display_name,
                environment=r.environment,
                status=r.status,
                masked_config_summary=r.masked_config_summary,
                has_webhook_secret=bool(r.webhook_secret_hash),
                last_synced_at=r.last_synced_at,
                created_at=r.created_at,
                updated_at=r.updated_at,
            )
            for r in rows
        ]

    @staticmethod
    def configure_integration(
        db: Session,
        *,
        business: Business,
        actor: User,
        provider_code: str,
        payload: BusinessIntegrationConfigureRequest,
        settings: Settings,
    ) -> BusinessIntegrationResponse:
        IntegrationService.ensure_providers_seeded(db)
        adapter = _ADAPTER_BY_CODE.get(provider_code)
        if adapter is None:
            raise NotFoundError(f"Unknown integration provider: {provider_code}")

        fernet = _derive_fernet(settings)
        encrypted_cfg = fernet.encrypt(
            json.dumps(payload.config, sort_keys=True).encode("utf-8")
        ).decode("utf-8")
        masked = _mask_config(payload.config)

        rec = db.scalar(
            select(BusinessIntegration).where(
                BusinessIntegration.business_id == business.id,
                BusinessIntegration.provider_code == provider_code,
            )
        )
        if rec is None:
            rec = BusinessIntegration(
                business_id=business.id,
                provider_code=provider_code,
                display_name=payload.display_name or adapter.spec.name,
                environment=payload.environment,
                status=payload.status,
                encrypted_config_json=encrypted_cfg,
                masked_config_summary=masked,
                webhook_secret_hash=(
                    hashlib.sha256(payload.webhook_secret.encode("utf-8")).hexdigest()
                    if payload.webhook_secret
                    else None
                ),
                created_by_user_id=actor.id,
            )
            db.add(rec)
        else:
            rec.display_name = payload.display_name or rec.display_name
            rec.environment = payload.environment
            rec.status = payload.status
            if payload.config:
                rec.encrypted_config_json = encrypted_cfg
                rec.masked_config_summary = masked
            if payload.webhook_secret is not None:
                rec.webhook_secret_hash = (
                    hashlib.sha256(payload.webhook_secret.encode("utf-8")).hexdigest()
                    if payload.webhook_secret
                    else None
                )

        db.flush()
        db.add(
            AuditLog(
                business_id=business.id,
                actor_user_id=actor.id,
                action="integration.configured",
                target_type="business_integration",
                target_id=rec.id,
                details_json=f'{{"provider_code":"{provider_code}","environment":"{rec.environment}","status":"{rec.status}"}}',
            )
        )
        db.commit()
        db.refresh(rec)
        return BusinessIntegrationResponse(
            id=rec.id,
            business_id=rec.business_id,
            provider_code=rec.provider_code,
            display_name=rec.display_name,
            environment=rec.environment,
            status=rec.status,
            masked_config_summary=rec.masked_config_summary,
            has_webhook_secret=bool(rec.webhook_secret_hash),
            last_synced_at=rec.last_synced_at,
            created_at=rec.created_at,
            updated_at=rec.updated_at,
        )

    @staticmethod
    def test_integration(
        db: Session,
        *,
        business_id: uuid.UUID,
        provider_code: str,
        settings: Settings,
    ) -> IntegrationTestResultResponse:
        adapter = _ADAPTER_BY_CODE.get(provider_code)
        if adapter is None:
            raise NotFoundError(f"Unknown integration provider: {provider_code}")

        rec = db.scalar(
            select(BusinessIntegration).where(
                BusinessIntegration.business_id == business_id,
                BusinessIntegration.provider_code == provider_code,
            )
        )
        cfg: dict[str, str] = {}
        env = "sandbox"
        if rec is not None:
            env = rec.environment
            if rec.encrypted_config_json:
                fernet = _derive_fernet(settings)
                try:
                    raw = fernet.decrypt(rec.encrypted_config_json.encode("utf-8"))
                    cfg = json.loads(raw.decode("utf-8"))
                except Exception:
                    return IntegrationTestResultResponse(
                        provider_code=provider_code,
                        ok=False,
                        environment=env,
                        message="Failed to decrypt stored integration configuration",
                        capabilities=list(adapter.spec.capabilities),
                    )
        ok, msg = adapter.test_connection(config=cfg, environment=env)
        return IntegrationTestResultResponse(
            provider_code=provider_code,
            ok=ok,
            environment=env,
            message=msg,
            capabilities=list(adapter.spec.capabilities),
        )

    @staticmethod
    def ingest_webhook(
        db: Session,
        *,
        business: Business,
        actor: User,
        provider_code: str,
        raw_body: bytes,
        signature_header: str | None,
        payload: IntegrationWebhookPayload,
    ) -> dict[str, str]:
        rec = db.scalar(
            select(BusinessIntegration).where(
                BusinessIntegration.business_id == business.id,
                BusinessIntegration.provider_code == provider_code,
                BusinessIntegration.status == "active",
            )
        )
        if rec is None:
            raise NotFoundError(f"Active integration '{provider_code}' not configured")

        if rec.webhook_secret_hash:
            if not signature_header:
                raise AuthorizationError("Missing webhook HMAC signature")
            expected = hmac.new(
                rec.webhook_secret_hash.encode("utf-8"),
                raw_body,
                hashlib.sha256,
            ).hexdigest()
            if not hmac.compare_digest(expected, signature_header.strip().lower()):
                raise AuthorizationError("Invalid webhook HMAC signature")

        existing = db.scalar(
            select(IntegrationEvent).where(
                IntegrationEvent.business_id == business.id,
                IntegrationEvent.provider_code == provider_code,
                IntegrationEvent.external_event_id == payload.event_id,
            )
        )
        if existing is not None:
            return {"status": "duplicate", "event_id": str(existing.id)}

        ev = IntegrationEvent(
            business_id=business.id,
            integration_id=rec.id,
            provider_code=provider_code,
            external_event_id=payload.event_id,
            event_type=payload.event_type,
            signature_verified=bool(rec.webhook_secret_hash),
            payload_json=raw_body.decode("utf-8", errors="replace")[:4000],
            status="processed",
            processed_at=utc_now(),
        )
        db.add(ev)

        # Route payment notifications into SMS/Transaction Review queue (never auto-posted)
        if payload.amount is not None and payload.amount > 0:
            msg = (
                f"{provider_code.upper()} {payload.event_type} received {payload.currency or 'ETB'} "
                f"{payload.amount} Ref:{payload.reference or payload.event_id}"
                f"{' from ' + payload.counterparty if payload.counterparty else ''}"
            )
            SmsIntelligenceService.submit_message(
                db,
                business=business,
                actor=actor,
                payload=SmsSubmitMessageRequest(
                    message_text=msg,
                    input_method="provider_webhook",
                    sender_label=provider_code,
                ),
                bypass_consent_for_webhook=True,
            )

        rec.last_synced_at = utc_now()
        db.add(
            IntegrationSyncLog(
                business_id=business.id,
                integration_id=rec.id,
                direction="webhook",
                status="success",
                records_processed=1,
                records_failed=0,
                message=f"Processed {provider_code} event {payload.event_id}",
                created_by_user_id=actor.id,
            )
        )
        db.commit()
        return {"status": "processed", "event_id": str(ev.id)}

    @staticmethod
    def import_csv_statement(
        db: Session,
        *,
        business: Business,
        actor: User,
        csv_content: str,
        provider_hint: str | None,
    ) -> IntegrationCsvImportResponse:
        SmsIntelligenceService.ensure_default_sources(db, business.id)
        reader = csv.DictReader(io.StringIO(csv_content.strip()))
        if not reader.fieldnames:
            raise ValidationDomainError("CSV file must include a header row")

        imported_ids: list[uuid.UUID] = []
        skipped = 0
        for row in reader:
            if len(imported_ids) + skipped >= 200:
                break
            norm = {str(k).strip().lower(): (str(v).strip() if v else "") for k, v in row.items()}
            desc = norm.get("description") or norm.get("narration") or norm.get("message") or ""
            amount = norm.get("amount") or norm.get("credit") or norm.get("debit") or ""
            ref = norm.get("reference") or norm.get("ref") or norm.get("tx_id") or ""
            direction_hint = "received" if norm.get("credit") or norm.get("type", "").lower() == "credit" else "transferred"
            if not amount and not desc:
                skipped += 1
                continue
            synthesized = (
                f"{provider_hint or 'Bank'} {direction_hint} ETB {amount} {desc}"
                f"{' Ref:' + ref if ref else ''}"
            ).strip()
            try:
                cand = SmsIntelligenceService.submit_message(
                    db,
                    business=business,
                    actor=actor,
                    payload=SmsSubmitMessageRequest(
                        message_text=synthesized,
                        input_method="csv_import",
                        sender_label=provider_hint,
                    ),
                )
                imported_ids.append(cand.id)
            except Exception:
                skipped += 1

        db.add(
            IntegrationSyncLog(
                business_id=business.id,
                direction="import",
                status="success" if skipped == 0 else "partial",
                records_processed=len(imported_ids),
                records_failed=skipped,
                message=f"CSV statement import queued {len(imported_ids)} candidate(s) for user review",
                created_by_user_id=actor.id,
            )
        )
        db.commit()
        return IntegrationCsvImportResponse(
            rows_imported=len(imported_ids),
            rows_skipped=skipped,
            candidates_created=imported_ids,
        )

    @staticmethod
    def export_ledger_csv(db: Session, *, business: Business, actor: User) -> str:
        buf = io.StringIO()
        writer = csv.writer(buf)
        writer.writerow(["type", "reference", "date", "currency", "total", "paid", "outstanding", "status"])
        sales = list(
            db.scalars(
                select(Sale)
                .where(Sale.business_id == business.id)
                .order_by(Sale.sale_date.desc())
                .limit(500)
            ).all()
        )
        for s in sales:
            writer.writerow(
                [
                    "sale",
                    s.invoice_number,
                    s.sale_date.isoformat(),
                    business.default_currency,
                    str(s.grand_total),
                    str(s.amount_paid),
                    str(s.outstanding_amount),
                    s.status,
                ]
            )
        purchases = list(
            db.scalars(
                select(Purchase)
                .where(Purchase.business_id == business.id)
                .order_by(Purchase.purchase_date.desc())
                .limit(500)
            ).all()
        )
        for p in purchases:
            writer.writerow(
                [
                    "purchase",
                    p.reference_number,
                    p.purchase_date.isoformat(),
                    business.default_currency,
                    str(p.grand_total),
                    str(p.amount_paid),
                    str(p.outstanding_amount),
                    p.status,
                ]
            )
        db.add(
            IntegrationSyncLog(
                business_id=business.id,
                direction="export",
                status="success",
                records_processed=len(sales) + len(purchases),
                records_failed=0,
                message="Exported sales and purchase summary CSV",
                created_by_user_id=actor.id,
            )
        )
        db.commit()
        return buf.getvalue()

    @staticmethod
    def list_sync_logs(
        db: Session, business_id: uuid.UUID, *, limit: int = 40
    ) -> list[IntegrationSyncLogResponse]:
        rows = list(
            db.scalars(
                select(IntegrationSyncLog)
                .where(IntegrationSyncLog.business_id == business_id)
                .order_by(IntegrationSyncLog.created_at.desc())
                .limit(limit)
            ).all()
        )
        return [IntegrationSyncLogResponse.model_validate(r) for r in rows]
