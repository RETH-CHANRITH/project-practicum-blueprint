"""
backend/app/services/rag_llm_client.py
======================================
Provider-agnostic LLM client for JobMatch Cambodia's Bilingual RAG Chatbot.

Supports:
  - **Groq (`qwen/qwen3.8-27b`)** or any OpenAI-compatible `/chat/completions` endpoint
    (Groq, Together, Ollama, vLLM) via:
      `RAG_LLM_PROVIDER="openai_compatible"` (or `"auto"`),
      `RAG_LLM_API_URL`, `RAG_LLM_API_KEY`, `RAG_LLM_MODEL`
  - **Gemini** via existing `gemini_client.py` when `GEMINI_ENABLED=true`
  - Clean `None` return on failure so `chat_service.py` falls back safely
    to deterministic offline replies without crashing.

Never logs API keys or credentials.
"""

from __future__ import annotations

import json
import logging
import re
import time
from typing import Any, Dict, List, Optional, Tuple
import requests

from app.core.config import settings
from app.services.gemini_client import generate_text as gemini_generate_text
from app.services.gemini_client import get_gemini_config, is_gemini_configured

logger = logging.getLogger(__name__)

# Strip optional <think>...</think> reasoning tags emitted by Qwen 3 / 3.5 models
_THINK_BLOCK_RE = re.compile(r"<think>.*?</think>\s*", re.DOTALL | re.IGNORECASE)
_JSON_FENCE_RE = re.compile(r"```(?:json)?\s*(\{.*?\})\s*```", re.DOTALL | re.IGNORECASE)
_DEFAULT_GROQ_URL = "https://api.groq.com/openai/v1/chat/completions"
DEFAULT_QWEN_MODEL = "qwen/qwen3.8-27b"
_OPENAI_RATE_LIMIT_COOLDOWN_SECONDS = 60.0
_openai_cooldown_until: float = 0.0


def reset_openai_cooldown() -> None:
    """Reset the in-memory 429 cooldown (used by unit tests)."""
    global _openai_cooldown_until
    _openai_cooldown_until = 0.0


def _is_openai_in_cooldown() -> bool:
    return time.monotonic() < _openai_cooldown_until


def _trigger_openai_cooldown(caller: str) -> None:
    global _openai_cooldown_until
    _openai_cooldown_until = time.monotonic() + _OPENAI_RATE_LIMIT_COOLDOWN_SECONDS
    logger.warning(
        "%s returned HTTP 429; cooling down OpenAI-compatible provider for %.0fs",
        caller,
        _OPENAI_RATE_LIMIT_COOLDOWN_SECONDS,
    )


def _resolve_openai_compatible_url() -> str:
    url = (settings.RAG_LLM_API_URL or "").strip()
    api_key = (settings.RAG_LLM_API_KEY or "").strip()
    if url:
        # Require an API key for cloud Groq endpoints so an empty key cleanly skips to Gemini
        if "api.groq.com" in url.lower() and not api_key:
            return ""
        return url
    # Default to Groq when RAG_LLM_API_KEY is configured and RAG_LLM_API_URL is omitted
    if api_key:
        return _DEFAULT_GROQ_URL
    return ""


def is_openai_compatible_configured() -> bool:
    """Return True when an OpenAI-compatible LLM endpoint (e.g. Qwen 27B) is configured."""
    return bool(_resolve_openai_compatible_url())


def is_rag_llm_configured() -> bool:
    """Return True when any external RAG LLM (Qwen 3 / OpenAI-compatible or Gemini) is active."""
    provider = (settings.RAG_LLM_PROVIDER or "auto").strip().lower()
    if provider == "openai_compatible":
        return is_openai_compatible_configured()
    if provider == "gemini":
        return is_gemini_configured()
    # "auto": prefer OpenAI-compatible (Qwen 3) when configured, else Gemini
    return is_openai_compatible_configured() or is_gemini_configured()


def _clean_llm_output(text: str) -> str:
    cleaned = _THINK_BLOCK_RE.sub("", text or "").strip()
    return cleaned


def _call_openai_compatible(
    prompt: str,
    system_instruction: str,
    history: Optional[List[Dict[str, str]]] = None,
    temperature: float = 0.3,
) -> Optional[Tuple[str, str]]:
    """Call Groq (`qwen/qwen3.8-27b`) or any configured OpenAI-compatible `/chat/completions` API."""
    url = _resolve_openai_compatible_url()
    if not url or _is_openai_in_cooldown():
        return None

    model = (settings.RAG_LLM_MODEL or DEFAULT_QWEN_MODEL).strip()
    headers = {
        "Content-Type": "application/json",
    }
    api_key = (settings.RAG_LLM_API_KEY or "").strip()
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    messages: List[Dict[str, str]] = [{"role": "system", "content": system_instruction}]
    for turn in (history or [])[-10:]:
        role = (turn.get("role") or "user").strip().lower()
        content = (turn.get("content") or turn.get("text") or "").strip()
        if content:
            messages.append({
                "role": "assistant" if role in ("assistant", "model", "ai") else "user",
                "content": content,
            })
    messages.append({"role": "user", "content": prompt})

    payload = {
        "model": model,
        "messages": messages,
        "temperature": temperature,
        "max_tokens": 1200,
    }
    timeout = max(3, int(getattr(settings, "RAG_LLM_TIMEOUT_SECONDS", 20)))
    try:
        resp = requests.post(url, json=payload, headers=headers, timeout=timeout)
        if resp.status_code == 429:
            _trigger_openai_cooldown("RAG LLM API")
            return None
        if resp.status_code != 200:
            logger.warning("RAG LLM API returned HTTP %s", resp.status_code)
            return None
        data = resp.json()
        choices = data.get("choices") if isinstance(data, dict) else None
        if isinstance(choices, list) and choices:
            msg = choices[0].get("message") if isinstance(choices[0], dict) else None
            content = (msg or {}).get("content") if isinstance(msg, dict) else None
            cleaned = _clean_llm_output(str(content or ""))
            if cleaned:
                return cleaned, model
    except Exception as exc:
        logger.warning("RAG LLM API call failed (%s)", type(exc).__name__)
    return None


def _extract_json_dict(raw_text: str) -> Optional[Dict[str, Any]]:
    cleaned = _clean_llm_output(raw_text)
    if not cleaned:
        return None
    m = _JSON_FENCE_RE.search(cleaned)
    if m:
        cleaned = m.group(1).strip()
    else:
        start = cleaned.find("{")
        end = cleaned.rfind("}")
        if start != -1 and end > start:
            cleaned = cleaned[start : end + 1]
    try:
        parsed = json.loads(cleaned)
        return parsed if isinstance(parsed, dict) else None
    except json.JSONDecodeError:
        return None


def generate_qwen_json(
    prompt: str,
    system_instruction: str = "Return ONLY a single valid JSON object. Never include markdown or extra commentary.",
    *,
    timeout: Optional[int] = None,
    max_tokens: int = 600,
) -> Optional[Dict[str, Any]]:
    """Call Qwen 27B (or configured OpenAI-compatible endpoint) and parse a strict JSON dict."""
    url = _resolve_openai_compatible_url()
    if not url or _is_openai_in_cooldown():
        return None

    model = (settings.RAG_LLM_MODEL or DEFAULT_QWEN_MODEL).strip()
    headers = {
        "Content-Type": "application/json",
    }
    api_key = (settings.RAG_LLM_API_KEY or "").strip()
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    payload = {
        "model": model,
        "messages": [
            {"role": "system", "content": system_instruction},
            {"role": "user", "content": prompt},
        ],
        "temperature": 0.0,
        "max_tokens": max_tokens,
    }
    req_timeout = max(3, int(timeout or getattr(settings, "RAG_LLM_TIMEOUT_SECONDS", 16)))
    try:
        resp = requests.post(url, json=payload, headers=headers, timeout=req_timeout)
        if resp.status_code == 429:
            _trigger_openai_cooldown("Qwen JSON API")
            return None
        if resp.status_code != 200:
            logger.warning("Qwen JSON API returned HTTP %s", resp.status_code)
            return None
        data = resp.json()
        choices = data.get("choices") if isinstance(data, dict) else None
        if isinstance(choices, list) and choices:
            msg = choices[0].get("message") if isinstance(choices[0], dict) else None
            content = (msg or {}).get("content") if isinstance(msg, dict) else None
            return _extract_json_dict(str(content or ""))
    except Exception as exc:
        logger.warning("Qwen JSON API call failed (%s)", type(exc).__name__)
    return None


def generate_qwen_vision_json(
    prompt: str,
    caption: str,
    image_b64: Optional[str] = None,
    mime_type: str = "image/jpeg",
    *,
    timeout: Optional[int] = None,
) -> Optional[Dict[str, Any]]:
    """Call Qwen 27B native multimodal vision endpoint with caption + optional base64 image."""
    url = _resolve_openai_compatible_url()
    if not url or _is_openai_in_cooldown():
        return None

    model = (settings.RAG_LLM_MODEL or DEFAULT_QWEN_MODEL).strip()
    headers = {
        "Content-Type": "application/json",
    }
    api_key = (settings.RAG_LLM_API_KEY or "").strip()
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    user_content: List[Dict[str, Any]] = [
        {"type": "text", "text": f"{prompt}\n\nTelegram caption:\n{(caption or '').strip() or '[no caption text]'}"},
    ]
    if image_b64:
        user_content.append(
            {
                "type": "image_url",
                "image_url": {"url": f"data:{mime_type};base64,{image_b64}"},
            }
        )

    payload = {
        "model": model,
        "messages": [{"role": "user", "content": user_content}],
        "temperature": 0.0,
        "max_tokens": 1500,
    }
    req_timeout = max(4, int(timeout or getattr(settings, "TELEGRAM_VISION_TIMEOUT_SECONDS", 14)))
    try:
        resp = requests.post(url, json=payload, headers=headers, timeout=req_timeout)
        if resp.status_code == 429:
            _trigger_openai_cooldown("Qwen Vision API")
            return None
        if resp.status_code != 200:
            logger.warning("Qwen Vision API returned HTTP %s", resp.status_code)
            return None
        data = resp.json()
        choices = data.get("choices") if isinstance(data, dict) else None
        if isinstance(choices, list) and choices:
            msg = choices[0].get("message") if isinstance(choices[0], dict) else None
            content = (msg or {}).get("content") if isinstance(msg, dict) else None
            return _extract_json_dict(str(content or ""))
    except Exception as exc:
        logger.warning("Qwen Vision API call failed (%s)", type(exc).__name__)
    return None


def generate_rag_reply(
    prompt: str,
    system_instruction: str,
    history: Optional[List[Dict[str, str]]] = None,
    temperature: float = 0.3,
) -> Optional[Tuple[str, str, str]]:
    """
    Generate a grounded RAG reply using the configured LLM provider.

    Returns `(reply_text, model_name, source_label)` or `None` if unavailable.
    """
    provider = (settings.RAG_LLM_PROVIDER or "auto").strip().lower()

    if provider in ("openai_compatible", "auto") and is_openai_compatible_configured():
        res = _call_openai_compatible(
            prompt=prompt,
            system_instruction=system_instruction,
            history=history,
            temperature=temperature,
        )
        if res is not None:
            reply_text, model_name = res
            return reply_text, model_name, "rag_llm"

    if provider in ("gemini", "auto") and is_gemini_configured():
        _, _, gemini_model = get_gemini_config()
        reply_text = gemini_generate_text(
            prompt=prompt,
            system_instruction=system_instruction,
            history=(history or [])[-10:],
            temperature=temperature,
            timeout=6.0,
        )
        if reply_text:
            return reply_text, gemini_model, "gemini"

    return None
