"""
backend/app/services/rag_llm_client.py
======================================
Provider-agnostic LLM client for JobMatch Cambodia's Bilingual RAG Chatbot.

Supports:
  - Qwen 3 (4B / 8B) or any OpenAI-compatible `/chat/completions` endpoint
    (OpenRouter, Groq, Together, Ollama, vLLM) via:
      `RAG_LLM_PROVIDER="openai_compatible"` (or `"auto"`),
      `RAG_LLM_API_URL`, `RAG_LLM_API_KEY`, `RAG_LLM_MODEL`
  - Gemini via existing `gemini_client.py` when `GEMINI_ENABLED=true`
  - Clean `None` return on failure so `chat_service.py` falls back safely
    to deterministic offline replies without crashing.

Never logs API keys or credentials.
"""

from __future__ import annotations

import logging
import re
from typing import Dict, List, Optional, Tuple
import requests

from app.core.config import settings
from app.services.gemini_client import generate_text as gemini_generate_text
from app.services.gemini_client import get_gemini_config, is_gemini_configured

logger = logging.getLogger(__name__)

# Strip optional <think>...</think> reasoning tags emitted by Qwen 3 models
_THINK_BLOCK_RE = re.compile(r"<think>.*?</think>\s*", re.DOTALL | re.IGNORECASE)


def is_openai_compatible_configured() -> bool:
    """Return True when an OpenAI-compatible LLM endpoint (e.g. Qwen 3 8B) is configured."""
    return bool((settings.RAG_LLM_API_URL or "").strip())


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
    """Call an OpenAI-compatible `/chat/completions` API (Qwen 3 4B/8B, etc.)."""
    url = (settings.RAG_LLM_API_URL or "").strip()
    if not url:
        return None

    model = (settings.RAG_LLM_MODEL or "qwen/qwen3-8b").strip()
    headers = {"Content-Type": "application/json"}
    api_key = (settings.RAG_LLM_API_KEY or "").strip()
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    messages: List[Dict[str, str]] = [{"role": "system", "content": system_instruction}]
    for turn in (history or [])[-6:]:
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
            history=(history or [])[-6:],
            temperature=temperature,
            timeout=6.0,
        )
        if reply_text:
            return reply_text, gemini_model, "gemini"

    return None
