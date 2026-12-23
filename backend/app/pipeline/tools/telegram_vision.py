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
import json
import logging
import re
from typing import Any, Dict, Optional
from urllib.error import URLError
from urllib.request import Request, urlopen

from app.core.config import settings
from app.services.rag_llm_client import (
    generate_qwen_vision_json,
    is_openai_compatible_configured,
)

logger = logging.getLogger(__name__)

_MAX_IMAGE_BYTES = 4 * 1024 * 1024  # 4 MB cap
_ALLOWED_MIME = ("image/jpeg", "image/jpg", "image/png", "image/webp")
_JSON_FENCE_RE = re.compile(r"```(?:json)?\s*(\{.*?\})\s*```", re.DOTALL | re.IGNORECASE)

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
    """Fetch a public poster image and return `(mime_type, base64_data)` or None."""
    url = (image_url or "").strip()
    if not url.startswith(("http://", "https://")):
        return None
    try:
        req = Request(
            url,
            headers={
                "User-Agent": "JobMatchCambodia/1.0 (+https://jobmatchcambodia.app)",
                "Accept": "image/jpeg,image/png,image/webp,*/*;q=0.5",
            },
        )
        with urlopen(req, timeout=timeout) as resp:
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
    if not _is_gemini_vision_ready():
        return None

    from app.services.gemini_client import _extract_text, _post_generate_content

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
            "maxOutputTokens": 2048,
            "responseMimeType": "application/json",
        },
    }

    try:
        data = _post_generate_content(payload, timeout=float(timeout))
        combined = _extract_text(data)
        return _parse_json_object(combined or "")
    except Exception as exc:
        logger.warning("Telegram Gemini Vision fallback failed: %s", exc)
        return None


def extract_telegram_job_with_vision(
    caption: str,
    image_url: Optional[str] = None,
) -> Optional[Dict[str, Any]]:
    """
    Extract structured job fields from Telegram caption + optional poster image.
    Tries Qwen 27B native multimodal Vision first, then Gemini Flash backup.
    Returns parsed JSON dict or `None` on disabled/failure.
    """
    if not is_telegram_vision_available():
        return None

    timeout = max(4, int(getattr(settings, "TELEGRAM_VISION_TIMEOUT_SECONDS", 12)))
    image_pair = _download_image_b64(image_url, timeout=min(timeout, 8)) if image_url else None

    # 1. Primary: Qwen 3.8 27B (qwen/qwen3.8-27b) native multimodal Vision
    if is_openai_compatible_configured():
        mime_type, b64_data = image_pair if image_pair is not None else ("image/jpeg", None)
        qwen_result = generate_qwen_vision_json(
            prompt=_EXTRACTION_PROMPT,
            caption=caption,
            image_b64=b64_data,
            mime_type=mime_type,
            timeout=timeout,
        )
        if qwen_result:
            return qwen_result

    # 2. Automatic backup: Gemini Flash Vision
    return _call_gemini_vision(caption, image_pair, timeout=timeout)
