"""Deterministic privacy-first Ethiopian financial SMS parser & classifier (no fake guesses)."""

from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
import re

_OTP_RE = re.compile(
    r"\b(otp|one[\s\-]?time\s+password|verification\s+code|security\s+code|login\s+code|pin\s+is|do\s+not\s+share\s+(this|your)\s+code)\b",
    re.IGNORECASE,
)

# Canonical provider code -> (display_name, regex)
SUPPORTED_SMS_PROVIDERS: tuple[tuple[str, str, re.Pattern[str]], ...] = (
    (
        "telebirr",
        "Telebirr",
        re.compile(r"\b(telebirr|ethio\s*telecom|127)\b", re.IGNORECASE),
    ),
    (
        "cbe",
        "Commercial Bank of Ethiopia (CBE)",
        re.compile(
            r"\b(cbe\s*birr|cbebirr|commercial\s+bank\s+of\s+ethiopia|\bcbe\b)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "abyssinia",
        "Bank of Abyssinia",
        re.compile(r"\b(abyssinia|\bboa\b)\b", re.IGNORECASE),
    ),
    (
        "dashen",
        "Dashen Bank / Amole",
        re.compile(r"\b(dashen|amole)\b", re.IGNORECASE),
    ),
    (
        "awash",
        "Awash Bank",
        re.compile(r"\b(awash\s*birr|awashbirr|awash\s+bank|\bawash\b)\b", re.IGNORECASE),
    ),
    ("chapa", "Chapa", re.compile(r"\bchapa\b", re.IGNORECASE)),
    (
        "mpesa",
        "M-Pesa Ethiopia",
        re.compile(r"\bm[\-\s]?pesa\b", re.IGNORECASE),
    ),
    (
        "coop",
        "COOP Bank",
        re.compile(r"\b(coopay|cooperative\s+bank|\bcoop\b)\b", re.IGNORECASE),
    ),
)

PROVIDER_CODE_TO_NAME: dict[str, str] = {
    code: name for code, name, _ in SUPPORTED_SMS_PROVIDERS
}

_FEE_LINE_RE = re.compile(
    r"(?:service\s+(?:fee|charge)|fee|charge|commission|vat(?:\(\d+%\))?|disaster\s+recovery(?:\(\d+%\))?)\s*(?:of|:|is)?\s*(?:ETB|Birr|Br|USD)?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)",
    re.IGNORECASE,
)

# Extracts Telebirr / CBE / Ethiopian bank remaining balance lines such as:
# "Your current balance is ETB 5.34"
# "Your current E-Money Account balance is ETB 57.00"
# "Available Balance is Birr 81,000.00"
_BALANCE_RE = re.compile(
    r"(?:your\s+)?(?:current|available|new|remaining|e[\-\s]?money(?:\s+account)?|acct\.?)?\s*"
    r"(?:balance|bal)\s*(?:is|:|=)?\s*"
    r"(?:(ETB|Birr|Br|USD|EUR)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)|"
    r"([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s*(ETB|Birr|Br|USD|EUR))",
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
    r"(?:ref(?:erence)?(?:\s*no\.?|\s*id)?|tx(?:n)?\s*(?:id|no\.?|number)|"
    r"transaction\s*(?:id|no\.?|number|ref)|receipt\s*no\.?)\s*(?:is|:|#|\-)?\s*([A-Z0-9]{5,40})",
    re.IGNORECASE,
)

_CBE_URL_REF_RE = re.compile(
    r"https?://(?:mbreciept|mbreceipt|apps)\.cbe\.com\.et/(?:[^\s?]*[?&]id=)?([A-Za-z0-9\-_]{8,64})",
    re.IGNORECASE,
)

# Ordered patterns to extract ONLY the user's OWN account (never the counterparty's account)
_OWN_TO_YOUR_ACCT_RE = re.compile(
    r"\bto\s+your\s+account\s*(?:no\.?|#|:)?\s*[0-9*xX]{1,}(\d{4})\b",
    re.IGNORECASE,
)
_OWN_YOUR_ACCT_RE = re.compile(
    r"\byour\s+account\s*(?:no\.?|#|:)?\s*[0-9*xX]{1,}(\d{4})\b",
    re.IGNORECASE,
)
_OWN_FROM_ACCT_RE = re.compile(
    r"\bfrom\s+account\s*(?:no\.?|#|:)?\s*[0-9*xX]{1,}(\d{4})\b",
    re.IGNORECASE,
)
_GENERIC_ACCT_RE = re.compile(
    r"(?<!to\s)(?:acct?|account)\s*(?:no\.?|#|:)?\s*[0-9*xX]{2,}(\d{4})\b",
    re.IGNORECASE,
)

# Counterparty extraction for real CBE ("from account 1**1007 (Dawit Kebede Gutema)")
# and real Telebirr ("from Eyasu Zerihun(2519****4460)" / "to Eyasu zerihun (2519****3268)")
_CBE_FROM_PAREN_RE = re.compile(
    r"\bfrom\s+account\s+[0-9*xX]+\d+\s*\(([^()]{2,80})\)",
    re.IGNORECASE,
)
_CBE_TO_PAREN_RE = re.compile(
    r"\bto\s+account\s+[0-9*xX]+\d+\s*\(([^()]{2,80})\)",
    re.IGNORECASE,
)
_FROM_RE = re.compile(
    r"\bfrom\s+([A-Z][A-Za-z0-9\.\-\s]{1,50}?)(?:\s*\(|\s+(?:on|at|with|ref|via|to|your|balance|txn|id)\b|\.|,|$)",
    re.IGNORECASE,
)
_TO_RE = re.compile(
    r"\bto\s+([A-Z][A-Za-z0-9\.\-\s]{1,50}?)(?:\s*\(|\s+(?:on|at|with|ref|via|for|balance|txn|id)\b|\.|,|$)",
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
    reported_balance: Decimal | None
    currency: str | None
    counterparty_name: str | None
    account_hint: str | None
    provider_code: str | None
    provider_name: str | None
    transaction_reference: str | None
    description: str | None
    confidence_score: Decimal
    sanitized_preview: str


def _parse_dec(raw: str, *, allow_zero: bool = False) -> Decimal | None:
    try:
        val = Decimal(raw.replace(",", ""))
        if allow_zero:
            if val < Decimal("0"):
                return None
        elif val <= Decimal("0"):
            return None
        return val.quantize(Decimal("0.01"))
    except (InvalidOperation, ValueError):
        return None


def _normalize_currency(raw: str) -> str:
    up = raw.strip().upper()
    if up in {"BIRR", "BR", "ETB"}:
        return "ETB"
    return up[:3]


def _extract_own_account_hint(text: str, direction: str) -> str | None:
    # 1. Explicit "to your account 1**3865" (CBE inflow) always identifies user's own account
    m = _OWN_TO_YOUR_ACCT_RE.search(text)
    if m:
        return f"****{m.group(1)}"

    # 2. Explicit "your account 1**3865 has been credited/debited"
    m = _OWN_YOUR_ACCT_RE.search(text)
    if m:
        return f"****{m.group(1)}"

    # 3. For outgoing/transfer ("from account 1**3865 to account 1**0018"), "from account" is user's own account.
    #    For incoming without "to your account", "from account" is the sender's account — DO NOT use it as our own!
    if direction in {"outflow", "transfer", "fee"}:
        m = _OWN_FROM_ACCT_RE.search(text)
        if m:
            return f"****{m.group(1)}"

    # 4. Generic account mention only when not preceded by "from account" during inflow
    if direction != "inflow":
        m = _GENERIC_ACCT_RE.search(text)
        if m:
            return f"****{m.group(1)}"

    return None


def _extract_tx_ref(text: str) -> str | None:
    ref_match = _REF_RE.search(text)
    if ref_match:
        return ref_match.group(1).upper()
    url_match = _CBE_URL_REF_RE.search(text)
    if url_match:
        return url_match.group(1).upper()[:120]
    return None


def parse_transaction_message(
    raw_text: str, *, sender_label: str | None = None, filter_otp: bool = True
) -> ParsedTransactionCandidate:
    """Deterministically parse a single SMS/notification without guessing missing fields."""
    text = " ".join((raw_text or "").strip().split())

    if filter_otp and _OTP_RE.search(text):
        return ParsedTransactionCandidate(
            is_otp=True,
            is_financial_transaction=False,
            transaction_category="unknown",
            direction="unknown",
            amount=None,
            fee_amount=None,
            reported_balance=None,
            currency=None,
            counterparty_name=None,
            account_hint=None,
            provider_code=None,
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
    provider_code: str | None = None
    provider_name: str | None = None
    for pcode, pname, pat in SUPPORTED_SMS_PROVIDERS:
        if pat.search(combined_source):
            provider_code = pcode
            provider_name = pname
            break

    # Extract remaining/current balance first and strip it before searching main tx amount
    reported_balance: Decimal | None = None
    balance_currency: str | None = None
    bal_match = _BALANCE_RE.search(text)
    if bal_match:
        if bal_match.group(1) and bal_match.group(2):
            balance_currency = _normalize_currency(bal_match.group(1))
            reported_balance = _parse_dec(bal_match.group(2), allow_zero=True)
        elif bal_match.group(3) and bal_match.group(4):
            reported_balance = _parse_dec(bal_match.group(3), allow_zero=True)
            balance_currency = _normalize_currency(bal_match.group(4))

    fee_amount: Decimal | None = None
    fee_match = _FEE_LINE_RE.search(text)
    if fee_match:
        fee_amount = _parse_dec(fee_match.group(1))

    search_text = _BALANCE_RE.sub(" ", text) if bal_match else text
    if fee_match:
        search_text = _FEE_LINE_RE.sub(" ", search_text)

    amount: Decimal | None = None
    currency: str | None = None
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

    currency = currency or balance_currency
    tx_ref = _extract_tx_ref(text)

    lower = text.lower()
    inflow_kw = any(
        k in lower
        for k in (
            "received",
            "credited",
            "deposited",
            "paid you",
            "incoming",
            "received from",
        )
    )
    outflow_kw = any(
        k in lower
        for k in (
            "debited",
            "sent",
            "transferred",
            "paid to",
            "withdrawn",
            "withdrawal",
            "deducted",
            "purchase",
            "paid etb",
            "paid birr",
        )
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
        if deposit_kw and provider_code != "telebirr":
            category = "bank_deposit"
        else:
            category = "customer_payment"
    elif outflow_kw and not inflow_kw:
        direction = "outflow"
        if withdraw_kw:
            category = "bank_withdrawal"
        elif transfer_kw:
            category = "bank_transfer"
        elif provider_code in {"telebirr", "mpesa"}:
            category = "mobile_money_transaction"
        else:
            category = "supplier_payment"
    elif transfer_kw:
        direction = "transfer"
        category = "bank_transfer"

    account_hint = _extract_own_account_hint(text, direction)

    counterparty: str | None = None
    if direction == "inflow":
        cbe_m = _CBE_FROM_PAREN_RE.search(text)
        if cbe_m:
            counterparty = cbe_m.group(1).strip()
        else:
            m_from = _FROM_RE.search(text)
            if m_from and not m_from.group(1).lower().startswith("account "):
                counterparty = m_from.group(1).strip()
    elif direction in {"outflow", "transfer"}:
        cbe_m = _CBE_TO_PAREN_RE.search(text)
        if cbe_m:
            counterparty = cbe_m.group(1).strip()
        else:
            m_to = _TO_RE.search(text)
            if m_to and not m_to.group(1).lower().startswith("account "):
                counterparty = m_to.group(1).strip()

    is_fin = (amount is not None or reported_balance is not None) and (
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
        if counterparty is not None or reported_balance is not None:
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
        reported_balance=reported_balance,
        currency=currency or ("ETB" if is_fin else None),
        counterparty_name=counterparty[:160] if counterparty else None,
        account_hint=account_hint,
        provider_code=provider_code,
        provider_name=provider_name,
        transaction_reference=tx_ref,
        description=masked_preview[:240] if is_fin else None,
        confidence_score=score.quantize(Decimal("0.01")),
        sanitized_preview=masked_preview,
    )
