import re
from typing import Optional

_KHMER_DIGITS_TRANS = str.maketrans("០១២៣៤៥៦៧៨៩", "0123456789")
_E164_REGEX = re.compile(r"^\+[1-9]\d{7,14}$")


def normalize_phone_number(raw_phone: Optional[str]) -> Optional[str]:
    """Normalize local Cambodian or international phone strings into canonical E.164 format.

    Returns ``None`` when ``raw_phone`` is blank/None, or raises ``ValueError``
    if non-empty input is not a valid 8-to-15-digit phone number.
    """
    if raw_phone is None:
        return None

    cleaned = raw_phone.translate(_KHMER_DIGITS_TRANS).strip()
    if not cleaned:
        return None

    # Keep leading '+' if present, drop spaces, hyphens, parentheses, and dots.
    has_plus = cleaned.startswith("+")
    digits = re.sub(r"\D", "", cleaned)
    if not digits:
        raise ValueError("Please enter a valid phone number (e.g. 012 345 678)")

    if has_plus:
        normalized = f"+{digits}"
    elif digits.startswith("855") and len(digits) >= 11:
        normalized = f"+{digits}"
    elif digits.startswith("0") and len(digits) in (9, 10):
        # Cambodian domestic format (012 345 678 -> +85512345678)
        normalized = f"+855{digits[1:]}"
    else:
        normalized = f"+{digits}"

    # Strip accidental domestic trunk '0' after +855 (e.g. +855 012 345 678 -> +85512345678)
    if normalized.startswith("+8550") and len(normalized) in (13, 14):
        normalized = f"+855{normalized[5:]}"

    if not _E164_REGEX.match(normalized):
        raise ValueError("Please enter a valid phone number (e.g. 012 345 678)")

    return normalized
