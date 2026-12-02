"""Resolves genuine company logo URLs from stored logos, company websites, and Facebook pages."""

import re
from typing import Optional
from urllib.parse import urlparse

_FB_RESERVED_SLUGS = frozenset({
    "share",
    "sharer",
    "sharer.php",
    "groups",
    "events",
    "permalink.php",
    "profile.php",
    "photo",
    "photo.php",
    "watch",
    "reel",
    "pages",
    "people",
    "story.php",
    "login",
    "help",
})

_NON_COMPANY_DOMAINS = frozenset({
    "cambojob.com",
    "www.cambojob.com",
    "jobnet.com.kh",
    "www.jobnet.com.kh",
    "bongthom.com",
    "www.bongthom.com",
    "khmer24.com",
    "www.khmer24.com",
    "workingna.com",
    "www.workingna.com",
    "asean-works.com",
    "www.asean-works.com",
    "linkedin.com",
    "www.linkedin.com",
    "t.me",
    "telegram.me",
    "telegram.org",
    "docs.google.com",
    "drive.google.com",
    "forms.gle",
    "bit.ly",
    "tinyurl.com",
    "facebook.com",
    "www.facebook.com",
    "m.facebook.com",
    "web.facebook.com",
    "fb.com",
    "instagram.com",
    "www.instagram.com",
    "youtube.com",
    "www.youtube.com",
    "tiktok.com",
    "www.tiktok.com",
    "testcorp.com",
})

_CAMBOJOB_LOGO_RE = re.compile(
    r'https?://qiniu\.cambojob\.com/[^"\'\s>]+\.(?:png|jpg|jpeg|webp)',
    re.IGNORECASE,
)


def _is_valid_http_logo(url: Optional[str]) -> bool:
    if not url:
        return False
    clean = url.strip()
    if not (clean.startswith("http://") or clean.startswith("https://")):
        return False
    return "testcorp.com" not in clean.lower()


def _logo_from_website_url(raw_url: Optional[str]) -> Optional[str]:
    if not raw_url:
        return None
    clean = raw_url.strip()
    if not clean:
        return None
    if not (clean.startswith("http://") or clean.startswith("https://")):
        clean = f"https://{clean}"

    try:
        parsed = urlparse(clean)
    except Exception:
        return None

    host = (parsed.netloc or "").lower().split(":")[0]
    if not host or "." not in host:
        return None

    # Resolve public Facebook Page profile picture via Graph API
    if host in {"facebook.com", "www.facebook.com", "m.facebook.com", "web.facebook.com", "fb.com"}:
        parts = [p for p in parsed.path.split("/") if p]
        if not parts:
            return None
        slug = parts[0].strip()
        if not slug or slug.lower() in _FB_RESERVED_SLUGS:
            return None
        return f"https://graph.facebook.com/{slug}/picture?type=large"

    if host in _NON_COMPANY_DOMAINS:
        return None

    # Strip leading www. for reliable Google favicon lookup
    domain = host[4:] if host.startswith("www.") else host
    return f"https://www.google.com/s2/favicons?domain={domain}&sz=128"


def resolve_company_logo_url(
    company_logo_url: Optional[str],
    rel_logo_url: Optional[str],
    company_url: Optional[str],
    rel_website_url: Optional[str],
) -> Optional[str]:
    """Returns a real company logo URL from stored logos or official company URLs."""
    if _is_valid_http_logo(company_logo_url):
        return company_logo_url.strip()
    if _is_valid_http_logo(rel_logo_url):
        return rel_logo_url.strip()

    for candidate_url in (company_url, rel_website_url):
        derived = _logo_from_website_url(candidate_url)
        if derived:
            return derived

    return None


def extract_cambojob_logo_from_html(html: str) -> Optional[str]:
    """Extracts the company's uploaded Qiniu logo URL from a CamboJob detail page."""
    if not html:
        return None
    match = _CAMBOJOB_LOGO_RE.search(html)
    return match.group(0) if match else None
