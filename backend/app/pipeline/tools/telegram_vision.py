"""
backend/app/pipeline/tools/telegram_vision.py
=============================================
Optional Hybrid AI Vision + Bilingual (Khmer/English) extractor for Telegram
job posts with poster images.

Provider Priority (automatic smart fallback):
  1. **Qwen 3.8 27B (`qwen/qwen3.8-27b`)** native multimodal Vision via Groq /
     OpenAI-compatible endpoint when `RAG_LLM_API_KEY` (or `RAG_LLM_API_URL`) is set.
  2. **Gemini Flash Vision** backup when `GEMINI_ENABLED=True` + `GEMINI_API_KEY` is set.
  3. **Local Bilingual Rules** fallback (`None` returned cleanly on disabled/offline/error).

Modes (via `settings.TELEGRAM_AI_MODE`):
  - "rule":    Never calls external AI (100% deterministic local rules).
  - "hybrid":  Rules run first for free; Vision AI runs ONLY when a Telegram
               post has a poster `image_url` while missing a specific job title.
  - "ai_full": Calls Vision AI on every eligible Telegram post when configured.

Strict rules:
  - ZERO database access.
  - Never invents missing fields — unstated values stay `None` (NULL in DB).
"""

from __future__ import annotations

import base64
from collections import OrderedDict
import hashlib
import json
import logging
import re
import time
from typing import Any, Dict, Optional
from urllib.error import URLError
from urllib.request import Request

from app.core.config import settings
from app.pipeline.tools.url_safety import is_safe_public_url, safe_urlopen
from app.services.rag_llm_client import (
    generate_qwen_vision_json,
    is_openai_compatible_configured,
)

logger = logging.getLogger(__name__)

_MAX_IMAGE_BYTES = 4 * 1024 * 1024  # 4 MB cap
_ALLOWED_MIME = ("image/jpeg", "image/jpg", "image/png", "image/webp")
_JSON_FENCE_RE = re.compile(r"```(?:json)?\s*(\{.*?\})\s*```", re.DOTALL | re.IGNORECASE)
_GEMINI_VISION_FALLBACK_MODELS = (
    "gemini-3.5-flash-lite",
    "gemini-3.1-flash-lite-preview",
    "gemini-flash-lite-latest",
    "gemini-3-flash-preview",
    "gemini-flash-latest",
)
_GEMINI_429_COOLDOWN_SECONDS = 60.0
_GEMINI_503_COOLDOWN_SECONDS = 15.0
_POSTER_CACHE_MAX_ITEMS = 256
_gemini_model_cooldown_until: Dict[str, float] = {}
_poster_extraction_cache: "OrderedDict[str, Dict[str, Any]]" = OrderedDict()
_last_gemini_vision_call_at: float = 0.0


def reset_gemini_vision_cooldowns() -> None:
    """Clear per-model Gemini Vision cooldowns and poster cache (used by unit tests)."""
    global _last_gemini_vision_call_at
    _gemini_model_cooldown_until.clear()
    _poster_extraction_cache.clear()
    _last_gemini_vision_call_at = 0.0


def _poster_cache_key(caption: str, image_pair: Optional[tuple[str, str]]) -> str:
    h = hashlib.sha256()
    h.update((caption or "").strip()[:300].encode("utf-8", errors="ignore"))
    h.update(b"|")
    if image_pair is not None:
        h.update(image_pair[0].encode("ascii", errors="ignore"))
        h.update(b"|")
        h.update(image_pair[1].encode("ascii", errors="ignore"))
    return h.hexdigest()


def _cache_get(key: str) -> Optional[Dict[str, Any]]:
    hit = _poster_extraction_cache.get(key)
    if hit is not None:
        _poster_extraction_cache.move_to_end(key)
        return dict(hit)
    return None


def _cache_put(key: str, value: Dict[str, Any]) -> None:
    _poster_extraction_cache[key] = dict(value)
    _poster_extraction_cache.move_to_end(key)
    while len(_poster_extraction_cache) > _POSTER_CACHE_MAX_ITEMS:
        _poster_extraction_cache.popitem(last=False)


def _should_prefer_gemini_over_openai() -> bool:
    """
    Smart provider routing:
      - Respect explicit `RAG_LLM_PROVIDER=gemini` (skip Groq / OpenAI-compatible).
      - In `auto` mode, prefer dedicated Groq (`qwen/qwen3.8-27b`) when configured,
        falling back to personal Gemini Flash (and skip shared `:free` pools when
        a personal Gemini key is available).
    """
    if not _is_gemini_vision_ready():
        return False
    provider = (getattr(settings, "RAG_LLM_PROVIDER", "auto") or "auto").strip().lower()
    if provider == "gemini":
        return True
    if provider == "openai_compatible":
        return False
    model = (getattr(settings, "RAG_LLM_MODEL", "") or "").strip().lower()
    if model.endswith(":free"):
        return True
    return False

_EXTRACTION_PROMPT = """You are a strict bilingual (Khmer + English) job data extractor for JobMatch Cambodia.
Read BOTH the Telegram caption and the attached job poster image (if provided).

Return ONLY a single valid JSON object with these exact keys (use null whenever a field is NOT explicitly shown — NEVER guess or invent values):
{
  "is_job": true or false,
  "rejection_reason": string or null,
  "title": string or null,
  "company": string or null,
  "location": string or null,
  "salary": string or null,
  "deadline": string or null,
  "job_type": "full_time" | "part_time" | "internship" | "contract" | "freelance" | null,
  "work_arrangement": "on-site" | "hybrid" | "remote" | null,
  "experience_level": "internship" | "entry" | "junior" | "mid" | "senior" | "lead" | "manager" | "executive" | null,
  "openings": integer or null,
  "skills": [string, ...],
  "contacts": [string, ...],
  "extra_details": string or null
}

Strict rules:
1. Set "is_job": false and "rejection_reason": "scholarship_not_a_job" for university scholarships, Master's/PhD tuition grants, study-abroad programs, fellowships, competitions, workshops, or unpaid volunteering.
2. Set "is_job": false and "rejection_reason": "non_job_announcement" for channel ads, holiday greetings, or promotions without a real job vacancy.
3. For real jobs, extract the exact job role title (in Khmer or English, e.g. "ផ្នែកលក់ប្រចាំខេត្ត (Provincial Sales)" or "Content Marketing"). Never use generic banners like "We are hiring" or "LESSO is hiring staff" as the title if the poster names the actual position. If a poster lists multiple job positions, put a clear summary role title in "title" (e.g. "Supervisor, Wholesale & 5 Other Positions") and list ALL open positions in "extra_details".
4. Put employer emails, phone numbers, or recruiter @handles in "contacts". Exclude channel promotion bots or footer handles (e.g. @FourpaidAppBot, @CamboJobchinese).
5. Put concise poster-only details (e.g. provincial openings, requirements, or benefits visible on the flyer) into "extra_details" so the job description is complete.
6. Leave any unstated field as null. Return raw JSON only (no markdown explanation)."""


def get_telegram_ai_mode() -> str:
    mode = (getattr(settings, "TELEGRAM_AI_MODE", "hybrid") or "hybrid").strip().lower()
    if mode in ("rule", "hybrid", "ai_full"):
        return mode
    return "hybrid"


def _is_gemini_vision_ready() -> bool:
    enabled = bool(getattr(settings, "GEMINI_ENABLED", False))
    api_key = (getattr(settings, "GEMINI_API_KEY", "") or "").strip()
    return enabled and bool(api_key)


def is_telegram_vision_available() -> bool:
    """Return True when Telegram AI mode is active AND Qwen 27B or Gemini is configured."""
    if get_telegram_ai_mode() == "rule":
        return False
    return is_openai_compatible_configured() or _is_gemini_vision_ready()


def _download_image_b64(image_url: str, timeout: int) -> Optional[tuple[str, str]]:
    """Fetch a public poster image safely (with SSRF guard) and return `(mime_type, base64_data)` or None."""
    url = (image_url or "").strip()
    if not url.startswith(("http://", "https://")) or not is_safe_public_url(url):
        return None
    try:
        req = Request(
            url,
            headers={
                "User-Agent": "JobMatchCambodia/1.0 (+https://jobmatchcambodia.app)",
                "Accept": "image/jpeg,image/png,image/webp,*/*;q=0.5",
            },
        )
        with safe_urlopen(req, timeout=timeout) as resp:
            ctype = (resp.headers.get("Content-Type") or "image/jpeg").split(";")[0].strip().lower()
            if ctype == "image/jpg":
                ctype = "image/jpeg"
            if ctype not in _ALLOWED_MIME:
                return None
            raw_bytes = resp.read(_MAX_IMAGE_BYTES + 1)
            if not raw_bytes or len(raw_bytes) > _MAX_IMAGE_BYTES:
                return None
            return ctype, base64.b64encode(raw_bytes).decode("ascii")
    except (URLError, TimeoutError, OSError, ValueError) as exc:
        logger.debug("Telegram poster image download skipped (%s): %s", url, exc)
        return None


def _parse_json_object(raw_text: str) -> Optional[Dict[str, Any]]:
    text = (raw_text or "").strip()
    if not text:
        return None
    m = _JSON_FENCE_RE.search(text)
    if m:
        text = m.group(1).strip()
    else:
        start = text.find("{")
        end = text.rfind("}")
        if start != -1 and end > start:
            text = text[start : end + 1]
    try:
        obj = json.loads(text)
        return obj if isinstance(obj, dict) else None
    except json.JSONDecodeError:
        return None


def _call_gemini_vision(
    caption: str,
    image_pair: Optional[tuple[str, str]],
    timeout: int,
) -> Optional[Dict[str, Any]]:
    global _last_gemini_vision_call_at
    if not _is_gemini_vision_ready():
        return None

    import requests
    from app.services.gemini_client import (
        _GEMINI_BASE_URL,
        _extract_text,
        get_gemini_config,
    )

    enabled, api_key, primary_model = get_gemini_config()
    if not enabled or not api_key:
        return None

    candidates: list[str] = [primary_model]
    for fb in _GEMINI_VISION_FALLBACK_MODELS:
        if fb not in candidates:
            candidates.append(fb)

    now = time.monotonic()
    active_candidates = [m for m in candidates if now >= _gemini_model_cooldown_until.get(m, 0.0)]
    if not active_candidates:
        return None

    parts: list[Dict[str, Any]] = [
        {"text": _EXTRACTION_PROMPT},
        {"text": f"Telegram caption:\n{(caption or '').strip() or '[no caption text]'}"},
    ]
    if image_pair is not None:
        mime_type, b64_data = image_pair
        parts.append({"inline_data": {"mime_type": mime_type, "data": b64_data}})

    payload = {
        "contents": [{"parts": parts}],
        "generationConfig": {
            "temperature": 0.0,
            "maxOutputTokens": 4096,
            "responseMimeType": "application/json",
        },
    }

    min_interval = max(0.0, float(getattr(settings, "TELEGRAM_VISION_MIN_INTERVAL_SECONDS", 4.0) or 0.0))
    if min_interval > 0.0 and _last_gemini_vision_call_at > 0.0:
        elapsed = time.monotonic() - _last_gemini_vision_call_at
        if elapsed < min_interval:
            time.sleep(min_interval - elapsed)
    _last_gemini_vision_call_at = time.monotonic()

    for model_name in active_candidates:
        url = f"{_GEMINI_BASE_URL}/{model_name}:generateContent"
        try:
            resp = requests.post(
                url,
                headers={
                    "x-goog-api-key": api_key,
                    "Content-Type": "application/json",
                },
                json=payload,
                timeout=float(timeout),
            )
            if resp.status_code == 200:
                combined = _extract_text(resp.json())
                parsed = _parse_json_object(combined or "")
                if parsed:
                    return parsed
                return None

            logger.warning(
                "Telegram Gemini Vision returned HTTP %s on model '%s'",
                resp.status_code,
                model_name,
            )
            if resp.status_code in (429, 404, 503):
                cd = _GEMINI_503_COOLDOWN_SECONDS if resp.status_code == 503 else _GEMINI_429_COOLDOWN_SECONDS
                _gemini_model_cooldown_until[model_name] = time.monotonic() + cd
                continue
            return None
        except Exception as exc:
            logger.warning("Telegram Gemini Vision failed on '%s' (%s)", model_name, type(exc).__name__)
            continue
    return None


def extract_telegram_job_from_pdf_b64(
    caption: str,
    pdf_b64: str,
) -> Optional[Dict[str, Any]]:
    """
    Extract structured job fields from an attached/linked PDF job document
    (including scanned Khmer/English PDFs) using Gemini Flash native PDF support.
    """
    if not pdf_b64 or not is_telegram_vision_available():
        return None
    timeout = max(6, int(getattr(settings, "TELEGRAM_VISION_TIMEOUT_SECONDS", 14)))
    return _call_gemini_vision(caption, ("application/pdf", pdf_b64), timeout=timeout)


def _extract_single_poster(
    caption: str,
    image_url: Optional[str],
    timeout: int,
) -> Optional[Dict[str, Any]]:
    image_pair = _download_image_b64(image_url, timeout=min(timeout, 8)) if image_url else None
    cache_key = _poster_cache_key(caption, image_pair) if image_pair is not None else None
    if cache_key:
        cached = _cache_get(cache_key)
        if cached is not None:
            return cached

    provider_pref = (getattr(settings, "RAG_LLM_PROVIDER", "auto") or "auto").strip().lower()
    use_gemini_first = _should_prefer_gemini_over_openai()
    result: Optional[Dict[str, Any]] = None

    if use_gemini_first:
        # 1. Personal Gemini Flash multi-model pool first
        result = _call_gemini_vision(caption, image_pair, timeout=timeout)
        # 2. Backup: Groq / OpenAI-compatible (unless user explicitly locked RAG_LLM_PROVIDER=gemini)
        if not result and provider_pref != "gemini" and is_openai_compatible_configured():
            mime_type, b64_data = image_pair if image_pair is not None else ("image/jpeg", None)
            result = generate_qwen_vision_json(
                prompt=_EXTRACTION_PROMPT,
                caption=caption,
                image_b64=b64_data,
                mime_type=mime_type,
                timeout=timeout,
            )
    else:
        # 1. Primary: Groq Qwen 3.8 27B Vision (personal free quota)
        if is_openai_compatible_configured():
            mime_type, b64_data = image_pair if image_pair is not None else ("image/jpeg", None)
            result = generate_qwen_vision_json(
                prompt=_EXTRACTION_PROMPT,
                caption=caption,
                image_b64=b64_data,
                mime_type=mime_type,
                timeout=timeout,
            )
        # 2. Automatic backup: Gemini Flash multi-model Vision
        if not result:
            result = _call_gemini_vision(caption, image_pair, timeout=timeout)

    if result and cache_key:
        _cache_put(cache_key, result)
    return result


def extract_telegram_job_with_vision(
    caption: str,
    image_url: Optional[str] = None,
    image_urls: Optional[list[str]] = None,
) -> Optional[Dict[str, Any]]:
    """
    Extract structured job fields from Telegram caption + poster image(s).
    Tries Qwen 27B native multimodal Vision first, then Gemini Flash backup.
    For multi-slide poster carousels (up to 2 slides), if slide #1 is only a
    cover banner with no concrete title, automatically checks slide #2.
    """
    if not is_telegram_vision_available():
        return None

    timeout = max(6, int(getattr(settings, "TELEGRAM_VISION_TIMEOUT_SECONDS", 20)))
    candidates: list[Optional[str]] = []
    for u in (image_urls or []):
        clean = (u or "").strip()
        if clean and clean not in candidates:
            candidates.append(clean)
    if image_url and image_url.strip() and image_url.strip() not in candidates:
        candidates.insert(0, image_url.strip())
    if not candidates:
        candidates = [None]

    last_result: Optional[Dict[str, Any]] = None
    for idx, img_u in enumerate(candidates[:2]):
        res = _extract_single_poster(caption, img_u, timeout)
        if not res:
            continue
        last_result = res
        has_title = bool(str(res.get("title") or "").strip())
        if res.get("is_job") is True and has_title:
            return res
        # If slide #1 was a cover banner and another slide exists, try slide #2
        if idx == 0 and len(candidates) > 1:
            continue
        return res
    return last_result
