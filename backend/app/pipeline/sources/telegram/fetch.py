"""
backend/app/pipeline/sources/telegram/fetch.py
==============================================
Pure Stage 1 (Connect) for public Telegram channels (`https://t.me/s/<channel>`).

Strict module rules:
  - Knows ONLY Telegram URLs, selectors, and polite delay.
  - NEVER touches the database and NEVER cleans/normalizes values.
  - Yields unsaved `RawScrapedJob` rows; `run.py` handles persistence.
  - Raw payload shape:
      {"format": "text", "post": "<channel>/<id>", "posted": "<iso>", "views": "1.5K"}
  - Image-only posters are staged with `has_image: True` so `parse.py` rejects
    them with the explicit reason `"image only"`.
"""

from __future__ import annotations

from datetime import datetime
import re
from typing import Iterable, Iterator, Optional, Set

from app.core.config import settings
from app.models.models import RawScrapedJob
from app.pipeline.tools.html import parse_html
from app.pipeline.tools.http import HttpClient
from app.pipeline.tools.text_rules import detect_language
from app.pipeline.tools.raw_hash import compute_raw_content_hash

DEFAULT_CHANNELS = (
    "internshipscambodia",
    "CBjobopportunity",
    "jobifyworks",
    "JobNetCambodia",
    "opportunityforcambodia",
    "Chanelnha",
    "cmsmcareers",
    "lolccareers",
    "ababankcareer",
    "camhrjobs",
)

client = HttpClient(delay=3.0, proxy=False)


def _resolve_client(http_client: Optional[HttpClient]) -> HttpClient:
    if http_client is not None:
        return http_client
    if settings.is_proxy_enabled_for("telegram"):
        return HttpClient(delay=3.0, proxy=True)
    return client

_IMAGE_WRAP_RE = re.compile(r"tgme_widget_message_(?:photo|document|media)")
_BG_IMAGE_URL_RE = re.compile(r"background-image\s*:\s*url\(['\"]?(https?://[^'\")\s]+)['\"]?\)", re.IGNORECASE)
_DOC_LINK_RE = re.compile(
    r"https?://(?:docs\.google\.com/document/d/[A-Za-z0-9_-]+[^\s<>'\"()]*|"
    r"drive\.google\.com/(?:file/d/|open\?id=|uc\?[^\s<>'\"()]*id=)[A-Za-z0-9_-]+[^\s<>'\"()]*|"
    r"[^\s<>'\"()]+?\.(?:pdf|docx)(?:\?[^\s<>'\"()]*)?)",
    re.IGNORECASE,
)


_AVATAR_OR_NON_POSTER_CLASS_RE = re.compile(
    r"tgme_widget_message_(?:user_photo|author|forwarded_from|link_preview|service)|\bemoji\b",
    re.IGNORECASE,
)


def _is_inside_non_poster_container(el, stop_at=None) -> bool:
    cur = el
    while cur is not None and cur is not stop_at:
        classes = cur.get("class") if hasattr(cur, "get") else None
        if classes:
            joined = " ".join(classes) if isinstance(classes, (list, tuple)) else str(classes)
            if _AVATAR_OR_NON_POSTER_CLASS_RE.search(joined):
                return True
        cur = getattr(cur, "parent", None)
    return False


def _extract_poster_image_urls(wrap) -> list[str]:
    """Extract all unique public Telegram poster image URLs from a message wrap (max 3).
    Strictly ignores channel profile avatars, emojis, and link-preview thumbnails."""
    urls: list[str] = []

    def _push(u: str) -> None:
        clean = (u or "").strip()
        if clean.startswith(("http://", "https://")) and clean not in urls:
            urls.append(clean)

    for photo_wrap in wrap.find_all(class_=re.compile(r"tgme_widget_message_photo_wrap")):
        if _is_inside_non_poster_container(photo_wrap, stop_at=wrap):
            continue
        style = photo_wrap.get("style") or ""
        m = _BG_IMAGE_URL_RE.search(style)
        if m:
            _push(m.group(1))
    if not urls:
        for el in wrap.find_all(class_=_IMAGE_WRAP_RE):
            if _is_inside_non_poster_container(el, stop_at=wrap):
                continue
            style = el.get("style") or ""
            m = _BG_IMAGE_URL_RE.search(style)
            if m:
                _push(m.group(1))
    if not urls:
        for img in wrap.find_all("img"):
            if _is_inside_non_poster_container(img, stop_at=wrap):
                continue
            src = (img.get("src") or "").strip()
            if "emoji" in src.lower():
                continue
            _push(src)
    return urls[:3]


def _extract_poster_image_url(wrap) -> Optional[str]:
    """Backward-compatible helper returning the primary poster image URL if present."""
    urls = _extract_poster_image_urls(wrap)
    return urls[0] if urls else None


def _extract_document_metadata(wrap, raw_text: str) -> tuple[list[dict], list[str]]:
    """Capture Telegram native document widgets AND public JD links (.pdf/.docx/Google Docs/Drive)."""
    docs: list[dict] = []
    doc_urls: list[str] = []

    def _push_url(u: str) -> None:
        clean = (u or "").strip().rstrip(".,;)>]")
        if clean.startswith(("http://", "https://")) and clean not in doc_urls:
            doc_urls.append(clean)

    for doc_el in wrap.find_all(class_="tgme_widget_message_document"):
        title_el = doc_el.find(class_="tgme_widget_message_document_title")
        extra_el = doc_el.find(class_="tgme_widget_message_document_extra")
        href = doc_el.get("href") if doc_el.name == "a" else None
        if not href:
            a_tag = doc_el.find("a", href=True)
            href = a_tag.get("href") if a_tag else None
        doc_title = title_el.get_text(strip=True) if title_el else None
        doc_extra = extra_el.get_text(strip=True) if extra_el else None
        if doc_title or href:
            docs.append({"title": doc_title, "extra": doc_extra, "url": href})
            if href and _DOC_LINK_RE.search(href):
                _push_url(href)

    for a_tag in wrap.find_all("a", href=True):
        href = (a_tag.get("href") or "").strip()
        if _DOC_LINK_RE.search(href):
            _push_url(href)

    for m in _DOC_LINK_RE.finditer(raw_text or ""):
        _push_url(m.group(0))

    return docs[:4], doc_urls[:4]


def _clean_handle(channel: str) -> str:
    clean = (channel or "").strip().rstrip("/")
    if "t.me/" in clean:
        clean = clean.split("t.me/")[-1]
    if clean.startswith("s/"):
        clean = clean[2:]
    return clean.lstrip("@").split("/")[0].strip()


def _configured_channels() -> list[str]:
    env_raw = (getattr(settings, "TELEGRAM_CHANNELS", "") or "").strip()
    if env_raw:
        parsed = [c.strip() for c in env_raw.split(",") if c.strip()]
        if parsed:
            return parsed
    return list(DEFAULT_CHANNELS)


def fetch(
    since: Optional[datetime] = None,
    *,
    channels: Optional[Iterable[str]] = None,
    known_external_ids: Optional[Set[str]] = None,
    known_ids: Optional[Set[str]] = None,
    http_client: Optional[HttpClient] = None,
    max_posts_per_channel: int = 30,
) -> Iterator[RawScrapedJob]:
    """Yield one new, unsaved `RawScrapedJob` per Telegram post."""
    active_client = _resolve_client(http_client)
    seen_ids = set(known_external_ids or ()) | set(known_ids or ())
    target_channels = list(channels) if channels is not None else _configured_channels()

    for raw_channel in target_channels:
        handle = _clean_handle(raw_channel)
        if not handle:
            continue
        url = f"https://t.me/s/{handle}"
        resp = active_client.get(url)
        if not resp.ok or not resp.text:
            if resp.stopped_by_rate_limit:
                return
            continue

        soup = parse_html(resp.text)
        wraps = soup.find_all("div", class_="tgme_widget_message_wrap")
        if not wraps:
            # Support single-message HTML fragments (`<div class="tgme_widget_message">`)
            wraps = soup.find_all("div", class_="tgme_widget_message")

        for wrap in reversed(wraps[-max_posts_per_channel:]):
            msg_div = (
                wrap
                if "tgme_widget_message" in (wrap.get("class") or [])
                and "tgme_widget_message_wrap" not in (wrap.get("class") or [])
                else wrap.find("div", class_="tgme_widget_message")
            )
            data_post = msg_div.get("data-post", "") if msg_div else ""
            post_id = data_post.split("/")[-1].strip() if "/" in data_post else data_post.strip()

            text_el = wrap.find("div", class_="tgme_widget_message_text")
            raw_text = text_el.get_text(separator="\n", strip=True) if text_el else ""
            poster_image_urls = _extract_poster_image_urls(wrap)
            poster_image_url = poster_image_urls[0] if poster_image_urls else None
            has_image = bool(poster_image_url or wrap.find(class_=_IMAGE_WRAP_RE))
            documents_meta, document_urls = _extract_document_metadata(wrap, raw_text)

            if not raw_text or len(raw_text.strip()) < 15:
                if has_image or documents_meta or document_urls:
                    # Keep image/document-only posts so Stage 2 Vision / Document Extractor can rescue or reject explicitly
                    raw_text = raw_text.strip() or ("[document only]" if (documents_meta or document_urls) and not has_image else "[image only]")
                else:
                    continue

            time_el = wrap.find("time")
            raw_posted_at = time_el.get("datetime") if time_el and time_el.get("datetime") else None

            views_el = wrap.find("span", class_="tgme_widget_message_views")
            views_text = views_el.get_text(strip=True) if views_el else None

            if since is not None and raw_posted_at:
                try:
                    post_dt = datetime.fromisoformat(raw_posted_at.replace("Z", "+00:00"))
                    if post_dt.tzinfo is not None and since.tzinfo is None:
                        post_dt = post_dt.replace(tzinfo=None)
                    if post_dt < since:
                        break
                except ValueError:
                    pass

            post_url = f"https://t.me/{handle}/{post_id}" if post_id else url
            ext_id = post_id or post_url
            content_hash = compute_raw_content_hash("telegram", ext_id, post_url, raw_text)
            if ext_id in seen_ids and content_hash in seen_ids:
                break  # "Ask less": stop at first unchanged already-known post

            payload = {
                "format": "text",
                "post": data_post or f"{handle}/{post_id}",
                "posted": raw_posted_at,
                "views": views_text,
                "channel": f"@{handle}",
                "post_id": post_id or None,
                "post_url": post_url,
            }
            if has_image:
                payload["has_image"] = True
            if poster_image_url:
                payload["image_url"] = poster_image_url
            if len(poster_image_urls) > 1:
                payload["image_urls"] = poster_image_urls
            if documents_meta:
                payload["documents"] = documents_meta
            if document_urls:
                payload["document_urls"] = document_urls

            yield RawScrapedJob(
                source_platform="telegram",
                source_name=f"@{handle}",
                external_id=ext_id,
                source_url=post_url,
                raw_text=raw_text,
                raw_posted_at=raw_posted_at,
                raw_language=detect_language(raw_text),
                raw_payload=payload,
                content_hash=content_hash,
                processing_status="pending",
            )
