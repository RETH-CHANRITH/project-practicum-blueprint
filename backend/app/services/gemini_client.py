"""
backend/app/services/gemini_client.py
====================================
Shared lightweight REST client for Google Gemini API (Free Tier / Developer API).

Responsibilities:
- Centralizes authentication, timeouts, JSON parsing, and graceful offline/error fallback.
- Never raises on network outages, rate limits, 404/503 responses, or missing API keys:
  callers receive None and automatically keep Rules + Local MiniLM working 100% offline.
- Never logs or exposes GEMINI_API_KEY.
"""

from __future__ import annotations

import json
import logging
import os
import re
import time
from typing import Any, Dict, List, Optional

import requests

from app.core.config import settings

logger = logging.getLogger(__name__)

_GEMINI_BASE_URL = "https://generativelanguage.googleapis.com/v1beta/models"
_DEFAULT_MODEL = "gemini-3.5-flash-lite"
_FALLBACK_MODELS = (
    "gemini-3.5-flash-lite",
    "gemini-3.1-flash-lite-preview",
    "gemini-flash-lite-latest",
    "gemini-3-flash-preview",
    "gemini-flash-latest",
)
_RATE_LIMIT_COOLDOWN_SECONDS = 60.0
_cooldown_until: float = 0.0


def get_gemini_config() -> tuple[bool, str, str]:
    """Return (enabled, api_key, model_name), honoring live env overrides for tests."""
    enabled_env = os.getenv("GEMINI_ENABLED")
    if enabled_env is not None:
        enabled = enabled_env.strip().lower() in ("1", "true", "yes", "on")
    else:
        enabled = bool(settings.GEMINI_ENABLED)

    api_key = (os.getenv("GEMINI_API_KEY") or settings.GEMINI_API_KEY or "").strip()
    model = (os.getenv("GEMINI_MODEL") or settings.GEMINI_MODEL or _DEFAULT_MODEL).strip()
    if model.startswith("models/"):
        model = model[len("models/"):]
    return enabled, api_key, model


def is_gemini_configured() -> bool:
    """True when Gemini integration is enabled and a non-empty API key is configured."""
    enabled, api_key, _ = get_gemini_config()
    return bool(enabled and api_key)


def _post_generate_content(
    payload: Dict[str, Any],
    timeout: float,
    respect_cooldown: bool = True,
) -> Optional[Dict[str, Any]]:
    """Send a generateContent request with safe fallback and 429 cooldown protection."""
    global _cooldown_until
    enabled, api_key, primary_model = get_gemini_config()
    if not enabled or not api_key:
        return None
    if respect_cooldown and time.monotonic() < _cooldown_until:
        return None

    candidates = [primary_model]
    for fallback_model in _FALLBACK_MODELS:
        if fallback_model not in candidates:
            candidates.append(fallback_model)

    for idx, model_name in enumerate(candidates):
        url = f"{_GEMINI_BASE_URL}/{model_name}:generateContent"
        try:
            resp = requests.post(
                url,
                headers={
                    "x-goog-api-key": api_key,
                    "Content-Type": "application/json",
                },
                json=payload,
                timeout=timeout,
            )
            if resp.status_code == 200:
                return resp.json()

            logger.warning(
                "Gemini API returned status %s on model '%s'",
                resp.status_code,
                model_name,
            )
            if resp.status_code == 429:
                _cooldown_until = time.monotonic() + _RATE_LIMIT_COOLDOWN_SECONDS
                if respect_cooldown or idx == len(candidates) - 1:
                    return None
                continue
            # Retry once with fallback model on model deprecation (404) or high demand (503)
            if resp.status_code not in (404, 503) or idx == len(candidates) - 1:
                return None
        except Exception as exc:
            logger.warning("Gemini API call unavailable (%s); using local fallback.", type(exc).__name__)
            return None
    return None


def _extract_text(data: Optional[Dict[str, Any]]) -> Optional[str]:
    """Extract concatenated text parts from a Gemini generateContent payload."""
    if not isinstance(data, dict):
        return None
    candidates = data.get("candidates") or []
    if not candidates:
        return None
    parts = (candidates[0].get("content") or {}).get("parts") or []
    texts = [p.get("text", "") for p in parts if isinstance(p, dict) and p.get("text")]
    joined = "\n".join(texts).strip()
    return joined or None


def generate_text(
    prompt: str,
    system_instruction: Optional[str] = None,
    history: Optional[List[Dict[str, str]]] = None,
    temperature: float = 0.3,
    timeout: float = 15.0,
    respect_cooldown: bool = False,
) -> Optional[str]:
    """Generate a text reply from Gemini, or return None if offline/unavailable."""
    contents: List[Dict[str, Any]] = []
    for turn in history or []:
        role = "model" if turn.get("role") == "assistant" else "user"
        content = (turn.get("content") or "").strip()
        if content:
            contents.append({"role": role, "parts": [{"text": content}]})
    contents.append({"role": "user", "parts": [{"text": prompt}]})

    payload: Dict[str, Any] = {
        "contents": contents,
        "generationConfig": {"temperature": temperature},
    }
    if system_instruction:
        payload["systemInstruction"] = {"parts": [{"text": system_instruction}]}

    data = _post_generate_content(payload, timeout=timeout, respect_cooldown=respect_cooldown)
    return _extract_text(data)


def generate_json(
    prompt: str,
    system_instruction: Optional[str] = None,
    temperature: float = 0.1,
    timeout: float = 8.0,
    respect_cooldown: bool = True,
) -> Optional[Dict[str, Any]]:
    """Request strict JSON output from Gemini, returning a parsed dict or None."""
    payload: Dict[str, Any] = {
        "contents": [{"role": "user", "parts": [{"text": prompt}]}],
        "generationConfig": {
            "responseMimeType": "application/json",
            "temperature": temperature,
        },
    }
    if system_instruction:
        payload["systemInstruction"] = {"parts": [{"text": system_instruction}]}

    raw_text = _extract_text(_post_generate_content(payload, timeout=timeout, respect_cooldown=respect_cooldown))
    if not raw_text:
        return None

    cleaned = re.sub(r"^```(?:json)?\s*|\s*```$", "", raw_text.strip(), flags=re.IGNORECASE).strip()
    try:
        parsed = json.loads(cleaned)
        return parsed if isinstance(parsed, dict) else None
    except json.JSONDecodeError:
        logger.warning("Gemini returned non-JSON payload for structured extraction.")
        return None
