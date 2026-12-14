"""
backend/app/services/rag_embedder.py
====================================
Modular multilingual embedding provider for JobMatch Cambodia RAG retrieval.

Supports:
  - Hosted BGE-M3 (or any OpenAI-compatible `/embeddings` endpoint) when
    `RAG_EMBEDDING_PROVIDER="api"` and `RAG_EMBEDDING_API_URL` is configured
    (zero extra RAM on Render 2 GB CPU!).
  - Local shared MiniLM (`paraphrase-multilingual-MiniLM-L12-v2`) fallback
    when `RAG_EMBEDDING_PROVIDER="local"` or if the API is unavailable.

Never logs API keys and never crashes callers on network errors.
"""

from __future__ import annotations

import logging
import math
from typing import List, Optional, Sequence
import requests

from app.core.config import settings

logger = logging.getLogger(__name__)


def cosine_similarity(vec_a: Sequence[float], vec_b: Sequence[float]) -> float:
    """Compute safe cosine similarity between two equal-length vectors."""
    if not vec_a or not vec_b or len(vec_a) != len(vec_b):
        return 0.0
    dot = sum(a * b for a, b in zip(vec_a, vec_b))
    norm_a = math.sqrt(sum(a * a for a in vec_a))
    norm_b = math.sqrt(sum(b * b for b in vec_b))
    if norm_a <= 0.0 or norm_b <= 0.0:
        return 0.0
    return max(-1.0, min(1.0, dot / (norm_a * norm_b)))


def _embed_via_api(texts: List[str], timeout: float = 10.0) -> Optional[List[List[float]]]:
    """Call an OpenAI-compatible embeddings endpoint (e.g., hosted BGE-M3)."""
    url = (settings.RAG_EMBEDDING_API_URL or "").strip()
    if not url:
        return None

    headers = {"Content-Type": "application/json"}
    api_key = (settings.RAG_EMBEDDING_API_KEY or "").strip()
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    payload = {
        "model": (settings.RAG_EMBEDDING_MODEL or "BAAI/bge-m3").strip(),
        "input": texts,
    }
    try:
        resp = requests.post(url, json=payload, headers=headers, timeout=timeout)
        if resp.status_code != 200:
            logger.warning("RAG embedding API returned HTTP %s", resp.status_code)
            return None
        data = resp.json()
        # Support OpenAI format {"data": [{"embedding": [...]}, ...]} and raw list-of-lists
        if isinstance(data, dict) and isinstance(data.get("data"), list):
            vectors = [item.get("embedding") for item in data["data"] if isinstance(item, dict)]
            if len(vectors) == len(texts) and all(isinstance(v, list) for v in vectors):
                return [[float(x) for x in v] for v in vectors]
        elif isinstance(data, list) and len(data) == len(texts) and all(isinstance(v, list) for v in data):
            return [[float(x) for x in v] for v in data]
    except Exception as exc:
        logger.warning("RAG embedding API failed (%s); falling back to local MiniLM", type(exc).__name__)
    return None


def _embed_via_local_minilm(texts: List[str]) -> Optional[List[List[float]]]:
    """Reuse the shared local MiniLM singleton from matching_engine."""
    try:
        from app.services.matching_engine import get_minilm_model

        model = get_minilm_model()
        if model is None:
            return None
        encoded = model.encode(texts, normalize_embeddings=True)
        return [[float(x) for x in row] for row in encoded]
    except Exception as exc:
        logger.warning("Local MiniLM embed failed: %s", type(exc).__name__)
        return None


def embed_texts(texts: List[str]) -> Optional[List[List[float]]]:
    """Embed a list of Khmer/English texts using BGE-M3 API (if enabled) or local MiniLM."""
    cleaned = [(t or "").strip() for t in texts]
    if not cleaned:
        return []

    provider = (settings.RAG_EMBEDDING_PROVIDER or "local").strip().lower()
    if provider == "api" and (settings.RAG_EMBEDDING_API_URL or "").strip():
        api_vecs = _embed_via_api(cleaned)
        if api_vecs is not None:
            return api_vecs

    return _embed_via_local_minilm(cleaned)


def embed_query(text: str) -> Optional[List[float]]:
    """Embed a single user query string."""
    vecs = embed_texts([text])
    if vecs and len(vecs) == 1:
        return vecs[0]
    return None
