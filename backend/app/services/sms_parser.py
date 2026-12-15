"""Deterministic privacy-first Ethiopian financial SMS parser & classifier (no fake guesses)."""

from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
import re

_OTP_RE = re.compile(
    r"\b(otp|one[\s\-]?time\s+password|verification\s+code|security\s+code|login\s+code|pin\s+is|do\s+not\s+share\s+(this|your)\s+code)\b",
    re.IGNORECASE,
)

_PROVIDER_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("Telebirr", re.compile(r"\b(telebirr|ethio\s*telecom)\b", re.IGNORECASE)),
    (
        "Commercial Bank of Ethiopia (CBE)",
        re.compile(r"\b(cbe\s*birr|commercial\s+bank\s+of\s+ethiopia|\bcbe\b)\b", re.IGNORECASE),
    ),
    ("Bank of Abyssinia", re.compile(r"\b(abyssinia|boa)\b", re.IGNORECASE)),
    ("Dashen Bank / Amole", re.compile(r"\b(dashen|amole)\b", re.IGNORECASE)),
    ("Awash Bank", re.compile(r"\b(awash\s*birr|awash\s+bank|\bawash\b)\b", re.IGNORECASE)),
    ("Chapa", re.compile(r"\bchapa\b", re.IGNORECASE)),
    ("M-Pesa Ethiopia", re.compile(r"\bm[\-\s]?pesa\b", re.IGNORECASE)),
    ("COOP Bank", re.compile(r"\b(coopay|cooperative\s+bank)\b", re.IGNORECASE)),
)

_FEE_LINE_RE = re.compile(
    r"(?:service\s+fee|fee|charge|commission)\s*(?:of|:|is)?\s*(?:ETB|Birr|Br|USD)?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)",
    re.IGNORECASE,
)

_AMOUNT_RE_LIST = (
    re.compile(
        r"\b(ETB|USD|EUR|Birr|Br)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)\b",
        re.IGNORECASE,
    ),
    re.compile(
        r"\b([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s*(ETB|Birr|Br|USD|EUR)\b",
        re.IGNORECASE,
    ),
)

_REF_RE = re.compile(
    r"(?:ref(?:erence)?(?:\s*no\.?|\s*id)?|tx(?:n)?\s*id|transaction\s*(?:id|no|number|ref)|receipt\s*no\.?)\s*[:#\-]?\s*([A-Z0-9]{5,40})",
    re.IGNORECASE,
)

_ACCT_RE = re.compile(r"(?:acct?|account)\s*(?:no\.?|#|:)?\s*[0-9*xX]{3,}(\d{4})\b", re.IGNORECASE)
_FROM_RE = re.compile(
    r"\bfrom\s+([A-Z][A-Za-z0-9\.\-\s]{2,45}?)(?:\s+(?:on|at|with|ref|via|to|your|balance|txn|id|\()|\.|,|$)",
    re.IGNORECASE,
)
_TO_RE = re.compile(
    r"\bto\s+([A-Z][A-Za-z0-9\.\-\s]{2,45}?)(?:\s+(?:on|at|with|ref|via|for|balance|txn|id|\()|\.|,|$)",
    re.IGNORECASE,
)


@dataclass(frozen=True)
class ParsedTransactionCandidate:
    is_otp: bool
    is_financial_transaction: bool
    transaction_category: str
    direction: str
    amount: Decimal | None
    fee_amount: Decimal | None
    currency: str | None
    counterparty_name: str | None
    account_hint: str | None
    provider_name: str | None
    transaction_reference: str | None
    description: str | None
    confidence_score: Decimal
    sanitized_preview: str


def _parse_dec(raw: str) -> Decimal | None:
    try:
        val = Decimal(raw.replace(",", ""))
        if val <= Decimal("0"):
            return None
        return val.quantize(Decimal("0.01"))
    except (InvalidOperation, ValueError):
        return None


def _normalize_currency(raw: str) -> str:
    up = raw.strip().upper()
    if up in {"BIRR", "BR", "ETB"}:
        return "ETB"
    return up[:3]


def parse_transaction_message(
    raw_text: str, *, sender_label: str | None = None, filter_otp: bool = True
) -> ParsedTransactionCandidate:
    """Deterministically parse a single user-supplied SMS/notification without guessing missing fields."""
    text = " ".join((raw_text or "").strip().split())

    if filter_otp and _OTP_RE.search(text):
        return ParsedTransactionCandidate(
            is_otp=True,
            is_financial_transaction=False,
            transaction_category="unknown",
            direction="unknown",
            amount=None,
            fee_amount=None,
            currency=None,
            counterparty_name=None,
            account_hint=None,
            provider_name=None,
            transaction_reference=None,
            description="Filtered OTP/verification message (not stored)",
            confidence_score=Decimal("0.00"),
            sanitized_preview="[OTP / verification message filtered for privacy]",
        )

    # Mask long numeric sequences (potential full account/PIN numbers) in stored preview
    masked_preview = re.sub(
        r"\b(\d{4})\d{4,}(\d{4})\b", r"\1****\2", text
    )[:380]

    combined_source = f"{sender_label or ''} {text}".strip()
    provider_name: str | None = None
    for pname, pat in _PROVIDER_PATTERNS:
        if pat.search(combined_source):
            provider_name = pname
            break

    fee_amount: Decimal | None = None
    fee_match = _FEE_LINE_RE.search(text)
    if fee_match:
        fee_amount = _parse_dec(fee_match.group(1))

    amount: Decimal | None = None
    currency: str | None = None
    # Search for main transaction amount outside explicit fee phrase when possible
    search_text = _FEE_LINE_RE.sub(" ", text) if fee_match else text
    for idx, pat in enumerate(_AMOUNT_RE_LIST):
        m = pat.search(search_text)
        if m:
            if idx == 0:
                currency = _normalize_currency(m.group(1))
                amount = _parse_dec(m.group(2))
            else:
                amount = _parse_dec(m.group(1))
                currency = _normalize_currency(m.group(2))
            if amount is not None:
                break

    if amount is None and fee_amount is not None:
        # Pure fee message
        amount = fee_amount
        fee_amount = None
        currency = currency or "ETB"

    ref_match = _REF_RE.search(text)
    tx_ref = ref_match.group(1).upper() if ref_match else None

    acct_match = _ACCT_RE.search(text)
    account_hint = f"****{acct_match.group(1)}" if acct_match else None

    lower = text.lower()
    inflow_kw = any(
        k in lower
        for k in ("received", "credited", "deposited", "paid you", "incoming", "received from")
    )
    outflow_kw = any(
        k in lower
        for k in ("debited", "sent", "transferred", "paid to", "withdrawn", "withdrawal", "deducted", "purchase")
    )
    deposit_kw = "deposit" in lower
    withdraw_kw = "withdraw" in lower
    transfer_kw = "transfer" in lower
    fee_only_kw = fee_match is not None and not inflow_kw and not outflow_kw

    direction = "unknown"
    category = "unknown"
    if fee_only_kw:
        direction = "fee"
        category = "transaction_fee"
    elif inflow_kw and not outflow_kw:
        direction = "inflow"
        if deposit_kw and provider_name and "Telebirr" not in provider_name:
            category = "bank_deposit"
        elif provider_name and "Telebirr" in provider_name:
            category = "customer_payment"
        else:
            category = "customer_payment"
    elif outflow_kw and not inflow_kw:
        direction = "outflow"
        if withdraw_kw:
            category = "bank_withdrawal"
        elif transfer_kw:
            category = "bank_transfer"
        elif provider_name and any(x in provider_name for x in ("Telebirr", "M-Pesa")):
            category = "mobile_money_transaction"
        else:
            category = "supplier_payment"
    elif transfer_kw:
        direction = "transfer"
        category = "bank_transfer"

    counterparty: str | None = None
    if direction == "inflow":
        m_from = _FROM_RE.search(text)
        if m_from:
            counterparty = m_from.group(1).strip()
    elif direction in {"outflow", "transfer"}:
        m_to = _TO_RE.search(text)
        if m_to:
            counterparty = m_to.group(1).strip()

    is_fin = amount is not None and (
        direction != "unknown" or provider_name is not None or tx_ref is not None
    )

    score = Decimal("0.20")
    if is_fin:
        score = Decimal("0.55")
        if amount is not None:
            score += Decimal("0.15")
        if provider_name is not None:
            score += Decimal("0.10")
        if tx_ref is not None:
            score += Decimal("0.10")
        if direction != "unknown":
            score += Decimal("0.05")
        if counterparty is not None:
            score += Decimal("0.05")
    if score > Decimal("1.00"):
        score = Decimal("1.00")

    return ParsedTransactionCandidate(
        is_otp=False,
        is_financial_transaction=is_fin,
        transaction_category=category,
        direction=direction,
        amount=amount,
        fee_amount=fee_amount,
        currency=currency or ("ETB" if is_fin else None),
        counterparty_name=counterparty[:160] if counterparty else None,
        account_hint=account_hint,
        provider_name=provider_name,
        transaction_reference=tx_ref,
        description=masked_preview[:240] if is_fin else None,
        confidence_score=score.quantize(Decimal("0.01")),
        sanitized_preview=masked_preview,
    )
