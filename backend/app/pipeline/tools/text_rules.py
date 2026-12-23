"""
backend/app/pipeline/tools/text_rules.py
========================================
Shared text extraction rules (location hints, 25 Cambodian provinces,
bilingual Khmer/English salary, openings, deadlines, contacts, URLs,
language detection) — strictly source-agnostic and self-contained.
"""

from __future__ import annotations

from datetime import date, datetime
import re
from typing import List, Optional, Tuple

CAMBODIA_PROVINCE_REGISTRY = {
    "Phnom Penh": [
        "phnom penh", "phnompenh", "ភ្នំពេញ", "រាជធានីភ្នំពេញ", "pp",
        "chamkarmon", "chamkar mon", "tonle bassac", "toul kork", "tuol kork",
        "sen sok", "boeng keng kang", "bkk1", "daun penh", "khan meanchey",
        "chroy changvar", "chbar ampov", "russey keo", "koh pich",
    ],
    "Siem Reap": ["siem reap", "siemreap", "សៀមរាប", "ក្រុងសៀមរាប", "sr"],
    "Preah Sihanouk": ["sihanouk", "sihanoukville", "preah sihanouk", "ព្រះសីហនុ", "កំពង់សោម", "kompong som", "sihanoukvile"],
    "Battambang": ["battambang", "បាត់ដំបង", "ក្រុងបាត់ដំបង"],
    "Kandal": ["kandal", "កណ្តាល", "កណ្ដាល", "ខេត្តកណ្តាល", "ខេត្តកណ្ដាល", "ta khmau", "តាខ្មៅ"],
    "Banteay Meanchey": ["banteay meanchey", "បន្ទាយមានជ័យ", "បន្ទាយមានជយ", "poipet", "ប៉ោយប៉ែត", "sisophon", "សិរីសោភ័ណ"],
    "Kampong Cham": ["kampong cham", "kompong cham", "កំពង់ចាម"],
    "Kampong Chhnang": ["kampong chhnang", "kompong chhnang", "កំពង់ឆ្នាំង"],
    "Kampong Speu": ["kampong speu", "kompong speu", "កំពង់ស្ពឺ"],
    "Kampong Thom": ["kampong thom", "kompong thom", "កំពង់ធំ"],
    "Kampot": ["kampot", "កំពត", "ក្រុងកំពត"],
    "Kep": ["kep", "កែប", "ខេត្តកែប"],
    "Koh Kong": ["koh kong", "កោះកុង"],
    "Kratie": ["kratie", "ក្រចេះ"],
    "Mondulkiri": ["mondulkiri", "មណ្ឌលគិរី", "មណ្ឌលគីរី", "sen monorom", "សែនមនោរម្យ"],
    "Oddar Meanchey": ["oddar meanchey", "ឧត្តរមានជ័យ", "ឧត្ដរមានជ័យ", "samraong", "សំរោង"],
    "Pailin": ["pailin", "ប៉ៃលិន"],
    "Preah Vihear": ["preah vihear", "ព្រះវិហារ"],
    "Prey Veng": ["prey veng", "ព្រៃវែង"],
    "Pursat": ["pursat", "ពោធិ៍សាត់", "ពោធិសាត់"],
    "Ratanakiri": ["ratanakiri", "រតនគិរី", "រតនគីរី", "banlung", "បានលុង"],
    "Stung Treng": ["stung treng", "ស្ទឹងត្រែង"],
    "Svay Rieng": ["svay rieng", "ស្វាយរៀង", "bavet", "បាវិត"],
    "Takeo": ["takeo", "តាកែវ", "doun keo", "ដូនកែវ"],
    "Tboung Khmum": ["tboung khmum", "ត្បូងឃ្មុំ", "suong", "សួង"],
}

_NON_COMPENSATION_LINE_RE = re.compile(
    r"\b(?:learning(?:\s+and\s+development)?\s+budget|training\s+budget|tuition|registration\s+fee|entry\s+fee|application\s+fee|prize)\b",
    re.IGNORECASE,
)

_PROMO_HANDLES = {
    "cambojobchinese", "cambojob", "cbjobopportunity", "internshipscambodia",
    "bongthomcom", "workingnajob", "joinchat", "share", "proxy",
    "job", "jobs", "cambodiajobs", "khmerjobs", "jobmatch",
}

_SALARY_LINE_RE = re.compile(
    r"(?:salary|ប្រាក់ខែ)\s*[:\-–]?\s*([^\n]{3,60})",
    re.IGNORECASE,
)
_DEADLINE_LINE_RE = re.compile(
    r"(?:deadline|closing\s*date|apply\s*before|ផុតកំណត់)\s*[:\-–]?\s*([^\n]{4,40})",
    re.IGNORECASE,
)


def _extract_location_hint(text: str) -> str:
    """Extract explicit location/address lines from structured posts before scanning full text."""
    hint_lines: List[str] = []
    for raw_line in (text or "").splitlines():
        line = raw_line.strip()
        if not line:
            continue
        low = line.lower()
        if (
            "📍" in line
            or any(k in low for k in ("location:", "address:", "ទីតាំង", "អាសយដ្ឋាន", "province", "job opportunities in"))
        ):
            hint_lines.append(line)
    return "\n".join(hint_lines)


def _match_province_variation(clean_lower: str, canonical: str, var: str) -> bool:
    """Check one province variation with script-safe boundaries and seniority guards."""
    if any("\u1780" <= c <= "\u17ff" for c in var):
        return var in clean_lower
    if len(var) <= 3:
        if var == "sr":
            return bool(
                re.search(
                    r"\bsr\b(?!\s*\.)(?!\s+(?:software|developer|engineer|manager|accountant|officer|specialist|analyst|consultant|staff|associate|exec|executive|architect|designer))",
                    clean_lower,
                )
            )
        return bool(re.search(r"\b" + re.escape(var) + r"\b(?!\s*\.)", clean_lower))
    return var in clean_lower


def _normalize_location(text_lower: str) -> str:
    """Detect and standardize all 25 Cambodian provinces and capital from text."""
    clean_lower = (text_lower or "").lower()
    for canonical, variations in CAMBODIA_PROVINCE_REGISTRY.items():
        for var in variations:
            if any("\u1780" <= c <= "\u17ff" for c in var) or len(var) > 3:
                if _match_province_variation(clean_lower, canonical, var):
                    return f"{canonical}, Cambodia"

    for canonical, variations in CAMBODIA_PROVINCE_REGISTRY.items():
        for var in variations:
            if len(var) <= 3 and not any("\u1780" <= c <= "\u17ff" for c in var):
                if _match_province_variation(clean_lower, canonical, var):
                    return f"{canonical}, Cambodia"

    return "Phnom Penh, Cambodia"


def _detect_salary_period(snippet: str) -> str:
    low = (snippet or "").lower()
    if re.search(r"(?:/\s*(?:mo|mos?|months?|ខែ)\b|\b(?:per\s+month|monthly)\b|ក្នុង(?:មួយ|១)ខែ|/\s*ខែ)", low):
        return "monthly"
    if re.search(r"(?:/\s*(?:hrs?|hours?)\b|\b(?:per\s+hour|hourly(?:\s+rate)?)\b|ក្នុង(?:មួយ|១)ម៉ោង|/\s*ម៉ោង)", low):
        return "hourly"
    if re.search(r"(?:/\s*days?\b|\bper\s+day\b|\bdaily\s+(?:rate|wage|salary|pay|allowance)\b|ក្នុង(?:មួយ|១)ថ្ងៃ|/\s*ថ្ងៃ)", low):
        return "daily"
    if re.search(r"(?:/\s*(?:yrs?|years?)\b|\b(?:per\s+(?:annum|year)|annually|annual\s+salary)\b|ក្នុង(?:មួយ|១)ឆ្នាំ|/\s*ឆ្នាំ)", low):
        return "yearly"
    return "monthly"


def _detect_salary_currency(snippet: str, fallback_text: str = "") -> str:
    low = (snippet or "").lower()
    if any(k in low for k in ("៛", "រៀល", "khr", "riel")):
        return "KHR"
    if any(k in low for k in ("$", "usd", "ដុល្លារ")):
        return "USD"
    fb_low = (fallback_text or "").lower()
    if any(k in fb_low for k in ("៛", "រៀល", "khr", "riel")):
        return "KHR"
    return "USD"


def _parse_salary_from_text(text: str) -> Tuple[Optional[float], Optional[float], str, str, bool]:
    """Extract structured salary range, currency, period, and negotiability from text."""
    raw_text = text or ""
    text_no_urls = re.sub(r"https?://\S+", " ", raw_text)
    text_lower = text_no_urls.lower()
    is_negotiable = any(w in text_lower for w in ["negotiable", "competitive", "ចរចា"])

    khmer_digits = str.maketrans("០១២៣៤៥៦៧៨៩", "0123456789")
    cleaned = text_no_urls.translate(khmer_digits)
    cleaned = re.sub(r"(\d),(\d)", r"\1\2", cleaned)
    cleaned = re.sub(r"(\d),(\d)", r"\1\2", cleaned)

    currency_tok = r"(?:\$|usd|khr|៛|ដុល្លារ|រៀល)"
    num_tok = r"(\d{1,9}(?:\.\d{1,2})?)"
    range_pat = re.compile(
        rf"(?:{currency_tok}\s*)?{num_tok}\s*{currency_tok}?\s*(?:[-–—~]|to|ដល់)\s*(?:{currency_tok}\s*)?{num_tok}\s*{currency_tok}?(?:\s*(?:/|per)\s*(?:mo|month|hr|hrs|hour|hours|day|days|yr|year|ខែ|ម៉ោង|ថ្ងៃ|ឆ្នាំ)|\s+(?:រៀល\s*/\s*ក្នុងមួយខែ|ក្នុង(?:មួយ|១)(?:ខែ|ម៉ោង|ថ្ងៃ|ឆ្នាំ)))?",
        re.IGNORECASE,
    )
    single_pat = re.compile(
        rf"(?:(?:{currency_tok}\s*){num_tok}|{num_tok}\s*{currency_tok})(?:\s*(?:\+|/|per)\s*(?:mo|month|hr|hrs|hour|hours|day|days|yr|year|ខែ|ម៉ោង|ថ្ងៃ|ឆ្នាំ)|k\b|ក្នុង(?:មួយ|១)(?:ខែ|ម៉ោង|ថ្ងៃ|ឆ្នាំ))?",
        re.IGNORECASE,
    )

    lines = [ln.strip() for ln in cleaned.splitlines() if ln.strip()] or [cleaned]
    for line in lines:
        line_low = line.lower()
        if _NON_COMPENSATION_LINE_RE.search(line_low) and not any(
            k in line_low for k in ("salary", "ប្រាក់ខែ", "ប្រាក់បៀវត្ស", "ប្រាក់សរុប")
        ):
            continue

        range_match = range_pat.search(line)
        if range_match:
            full_match = range_match.group(0)
            full_low = full_match.lower()
            has_curr = any(c in full_low for c in ("$", "usd", "khr", "៛", "ដុល្លារ", "រៀល"))
            has_sal_cue = any(k in line_low for k in ("salary", "ប្រាក់ខែ", "ប្រាក់បៀវត្ស", "ប្រាក់សរុប"))
            if has_curr or has_sal_cue:
                min_val = float(range_match.group(1))
                max_val = float(range_match.group(2))
                sal_curr = _detect_salary_currency(full_match, cleaned)
                local_win = line[max(0, range_match.start() - 20):min(len(line), range_match.end() + 25)]
                sal_period = _detect_salary_period(local_win)
                if sal_period == "monthly" and local_win != line:
                    sal_period = _detect_salary_period(line)
                min_threshold = (
                    1.0 if (sal_curr == "USD" and sal_period == "hourly" and has_curr)
                    else (5.0 if (sal_curr == "USD" and sal_period == "daily") else (10.0 if sal_curr == "USD" else 1000.0))
                )
                if min_val >= min_threshold and min_val <= max_val:
                    return min_val, max_val, sal_curr, sal_period, is_negotiable

        single_match = single_pat.search(line)
        if single_match:
            val_str = single_match.group(1) or single_match.group(2)
            if val_str:
                val = float(val_str)
                sal_curr = _detect_salary_currency(single_match.group(0), line)
                local_win = line[max(0, single_match.start() - 20):min(len(line), single_match.end() + 25)]
                sal_period = _detect_salary_period(local_win)
                if sal_period == "monthly" and local_win != line:
                    sal_period = _detect_salary_period(line)
                if sal_curr == "USD":
                    threshold = 1.0 if sal_period == "hourly" else (5.0 if sal_period == "daily" else 20.0)
                else:
                    threshold = 2000.0 if sal_period == "hourly" else (10000.0 if sal_period == "daily" else 50000.0)
                if val >= threshold:
                    return val, val, sal_curr, sal_period, is_negotiable

    default_curr = _detect_salary_currency(cleaned)
    return None, None, default_curr, "monthly", is_negotiable


def _parse_openings_from_text(text: str) -> int:
    khmer_digits = str.maketrans("០១២៣៤៥៦៧៨៩", "0123456789")
    norm_text = (text or "").translate(khmer_digits)
    patterns = [
        r"(\d+)\s*(?:vacancy|vacancies|opening[s]?|position[s]?|slot[s]?|post[s]?|pax|pac)\b",
        r"(\d+)\s*នាក់",
        r"\bx\s*0?(\d+)\s*(?:pax|pac|positions?|posts?)?\b",
        r"hiring\s+(\d+)\b",
        r"\(\s*(\d+)\s*(?:vacancy|vacancies|position[s]?|pax|pac|post[s]?)\s*\)",
        r"need[s]?\s+(\d+)\b",
    ]
    for pat in patterns:
        m = re.search(pat, norm_text, re.IGNORECASE)
        if m:
            try:
                val = int(m.group(1))
                if 1 <= val <= 500:
                    return val
            except ValueError:
                pass
    return 1


def _parse_deadline_from_text(text: str) -> Optional[date]:
    deadline_markers = [
        r"(?:deadline|closing|apply by|due by|close[sd]? on|expires?)[:\s]+([A-Za-z0-9 ,\-/]+)",
    ]
    date_formats = [
        "%d-%b-%Y", "%d %b %Y", "%d-%B-%Y", "%d %B %Y",
        "%B %d, %Y", "%b %d, %Y", "%Y-%m-%d", "%d/%m/%Y", "%d-%m-%Y",
    ]
    for pat in deadline_markers:
        m = re.search(pat, text or "", re.IGNORECASE)
        if m:
            raw = m.group(1).strip()[:30]
            for fmt in date_formats:
                try:
                    return datetime.strptime(raw, fmt).date()
                except ValueError:
                    pass
    return None


def _extract_company_url(text: str, post_url: str) -> Optional[str]:
    skip_markers = (
        "t.me", "internship-hub-cambodia", "maps.app.goo.gl", "goo.gl/maps",
        "maps.google.com", "forms.gle", "docs.google.com/forms",
    )
    urls = re.findall(r'https?://[^\s<>"]+', text or "")
    for url in urls:
        u_low = url.lower().rstrip("/")
        if url == post_url or any(m in u_low for m in skip_markers):
            continue
        if u_low in {"https://www.cambojob.com", "http://www.cambojob.com", "https://cambojob.com"}:
            continue
        if "cambojob.com/jobs/" in u_low:
            continue
        return url
    return None


def _select_application_url(text: str, post_url: str) -> str:
    skip_markers = (
        "internship-hub-cambodia", "maps.app.goo.gl", "goo.gl/maps",
        "maps.google.com",
    )
    urls_in_text = re.findall(r'https?://[^\s<>"]+', text or "")
    fallback_short = None
    for u in urls_in_text:
        u_low = u.lower().rstrip("/")
        if any(m in u_low for m in skip_markers):
            continue
        if u_low in {"https://www.cambojob.com", "http://www.cambojob.com", "https://cambojob.com"}:
            continue
        if "t.me/" in u_low:
            if not any(p in u_low for p in _PROMO_HANDLES) and not fallback_short:
                fallback_short = u
            continue
        return u
    return fallback_short or post_url


def _parse_contacts_tuple(text: str) -> Tuple[Optional[str], Optional[str], Optional[str]]:
    """Extract `(handle, email, phone)` from raw post text."""
    body = text or ""
    email_match = re.search(r"[\w\.-]+@[\w\.-]+\.\w+", body)
    apply_email = email_match.group(0) if email_match else None

    phone_match = re.search(r"(?:\+?855|0)\s*[1-9]\d{1,2}[-\s]?\d{3}[-\s]?\d{3,4}", body)
    apply_phone = phone_match.group(0).strip() if phone_match else None

    text_without_emails = re.sub(r"[\w\.-]+@[\w\.-]+\.\w+", " ", body)
    direct_handles = re.findall(r"(?:^|[\s(:>])(@[A-Za-z0-9_]{4,})", text_without_emails)
    tme_links = [
        f"@{m}"
        for m in re.findall(r"https?://t\.me/(?:s/)?([A-Za-z0-9_]{4,})", text_without_emails)
    ]
    email_domains = {"@gmail", "@yahoo", "@hotmail", "@outlook", "@icloud", "@proton", "@protonmail"}
    apply_handle = None
    for handle in direct_handles + tme_links:
        h_low = handle.lower()
        h_clean = h_low.lstrip("@")
        if h_low in email_domains or h_clean in _PROMO_HANDLES:
            continue
        if "channel" in h_clean or "internship" in h_clean or h_clean.startswith("addstickers"):
            continue
        apply_handle = handle
        break

    return apply_handle, apply_email, apply_phone


def detect_language(text: str) -> str:
    return "km" if any("\u1780" <= ch <= "\u17ff" for ch in (text or "")) else "en"


def extract_contacts_list(text: str) -> List[str]:
    """Return a clean list of contact strings (email, phone, @handle) found in text."""
    handle, email, phone = _parse_contacts_tuple(text or "")
    contacts: List[str] = []
    for item in (email, phone, handle):
        if item and item.strip():
            contacts.append(item.strip())
    return contacts


def split_contacts(contacts: List[str]) -> Tuple[Optional[str], Optional[str], Optional[str]]:
    """Split a `ParsedPost.contacts` list into `(apply_email, apply_phone, apply_telegram)`."""
    email = None
    phone = None
    handle = None
    for item in contacts or []:
        val = (item or "").strip()
        if not val:
            continue
        if "@" in val and not val.startswith("@"):
            email = email or val
        elif val.startswith("@"):
            handle = handle or val
        else:
            phone = phone or val
    return email, phone, handle


def extract_raw_salary_hint(text: str) -> Optional[str]:
    m = _SALARY_LINE_RE.search(text or "")
    return m.group(1).strip() if m else None


def extract_raw_deadline_hint(text: str) -> Optional[str]:
    m = _DEADLINE_LINE_RE.search(text or "")
    return m.group(1).strip() if m else None


_LOC_LABEL_PREFIX_RE = re.compile(
    r"^(?:📍|\s|location|work\s*location|office|address|place|province|ទីតាំង|អាសយដ្ឋាន)+[:៖\-–]?\s*",
    re.IGNORECASE,
)


def extract_location_hint(text: str) -> Optional[str]:
    """
    Extract a clean location string from explicit location/address lines.
    Handles multi-line emoji headers like:
        📍
        Office:
        #Morgan
        Tower No.388, Sangkat Tonle Bassac, Khan Chamkarmon
    Returns `None` if only bare labels/emojis exist (unknown stays empty).
    """
    lines = [ln.strip() for ln in (text or "").splitlines() if ln.strip()]
    for idx, line in enumerate(lines):
        low = line.lower()
        is_loc_marker = (
            "📍" in line
            or any(k in low for k in ("location:", "work location:", "address:", "office:", "ទីតាំង", "អាសយដ្ឋាន"))
        )
        if not is_loc_marker:
            continue
        cleaned = _LOC_LABEL_PREFIX_RE.sub("", line).strip(" :-–•\t")
        if cleaned and re.search(r"[A-Za-z\u1780-\u17ff]", cleaned):
            return cleaned
        # Label-only line (e.g. "📍" or "Office:"): gather up to 2 address lines right below
        addr_parts: List[str] = []
        for lookahead in lines[idx + 1 : idx + 5]:
            la_cleaned = _LOC_LABEL_PREFIX_RE.sub("", lookahead).strip(" :-–•\t")
            if not la_cleaned:
                continue
            if re.match(r"^(?:salary|deadline|requirements?|apply|company|position|tel|phone|email|telegram|more\s+detail|ប្រាក់ខែ|ផុតកំណត់)\s*[:៖\-–]?", la_cleaned, re.IGNORECASE):
                break
            if re.search(r"[A-Za-z\u1780-\u17ff]", la_cleaned):
                addr_parts.append(la_cleaned)
                if len(" ".join(addr_parts)) >= 25 or len(addr_parts) >= 2:
                    break
        if addr_parts:
            return " ".join(addr_parts)
    return None


def extract_urls(text: str, fallback_url: Optional[str]) -> Tuple[Optional[str], Optional[str]]:
    base = fallback_url or ""
    app_url = _select_application_url(text or "", base) if text else fallback_url
    comp_url = _extract_company_url(text or "", base) if text else None
    return (app_url or fallback_url), comp_url


def parse_salary_values(text: str):
    return _parse_salary_from_text(text or "")


def parse_deadline_date(text: Optional[str]) -> Optional[date]:
    if not text:
        return None
    iso = parse_date_or_none(text)
    return iso or _parse_deadline_from_text(text)


def parse_openings(text: str) -> Optional[int]:
    return _parse_openings_from_text(text or "")


def parse_date_or_none(value: Optional[str]) -> Optional[date]:
    if not value or not str(value).strip():
        return None
    text = str(value).strip()
    try:
        return datetime.fromisoformat(text.replace("Z", "+00:00")).date()
    except ValueError:
        pass
    try:
        return date.fromisoformat(text[:10])
    except ValueError:
        pass
    for fmt in ("%Y/%m/%d", "%d-%b-%Y", "%d %b %Y", "%d-%B-%Y", "%d %B %Y", "%d/%m/%Y", "%b %d, %Y", "%B %d, %Y"):
        try:
            return datetime.strptime(text, fmt).date()
        except ValueError:
            continue
    try:
        from email.utils import parsedate_to_datetime

        return parsedate_to_datetime(text).date()
    except (TypeError, ValueError):
        pass
    return None
