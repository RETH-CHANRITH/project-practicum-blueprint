"""
backend/app/services/rag_vector_store.py
========================================
Hybrid RAG job retriever for JobMatch Cambodia.

Supports two storage backends without changing callers:
  1. `RAG_VECTOR_STORE="qdrant"` — queries Qdrant REST API (`QDRANT_URL`,
     optional `QDRANT_API_KEY`, `QDRANT_COLLECTION`) and hydrates verified
     active `JobListing` rows from PostgreSQL so deleted/inactive jobs are
     never returned to the user.
  2. `RAG_VECTOR_STORE="postgres"` (default) — performs live hybrid search
     directly over active `JobListing` rows in PostgreSQL (combining query
     vector similarity + bilingual keyword overlap + MiniLM profile score).

Also provides `upsert_job_to_qdrant()` for indexing jobs into Qdrant when
Qdrant is enabled.
"""

from __future__ import annotations

from collections import OrderedDict
import hashlib
import logging
import re
import threading
from typing import Any, Dict, List, Optional, Tuple
import requests
from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.models import JobListing
from app.services.rag_embedder import cosine_similarity, embed_query, embed_texts

logger = logging.getLogger(__name__)

_WORD_RE = re.compile(r"[\w\u1780-\u17ff]+", re.UNICODE)
_EMBEDDING_CACHE_MAXSIZE = 1024
_EMBEDDING_CACHE: "OrderedDict[Tuple[int, str, str], List[float]]" = OrderedDict()
_EMBEDDING_CACHE_LOCK = threading.Lock()


def clear_embedding_cache() -> None:
    """Clear the in-process job embedding cache (used in tests or model switches)."""
    with _EMBEDDING_CACHE_LOCK:
        _EMBEDDING_CACHE.clear()


def _cache_key(job_id: int, job_text: str) -> Tuple[int, str, str]:
    content_hash = hashlib.sha256((job_text or "").encode("utf-8")).hexdigest()[:16]
    provider = (settings.RAG_EMBEDDING_PROVIDER or "local").strip().lower()
    model = (settings.RAG_EMBEDDING_MODEL or "BAAI/bge-m3").strip()
    model_key = f"{provider}:{model}"
    return (int(job_id), content_hash, model_key)


def _get_cached_vector(key: Tuple[int, str, str]) -> Optional[List[float]]:
    with _EMBEDDING_CACHE_LOCK:
        vec = _EMBEDDING_CACHE.get(key)
        if vec is not None:
            _EMBEDDING_CACHE.move_to_end(key)
        return vec


def _set_cached_vector(key: Tuple[int, str, str], vec: List[float]) -> None:
    with _EMBEDDING_CACHE_LOCK:
        _EMBEDDING_CACHE[key] = vec
        _EMBEDDING_CACHE.move_to_end(key)
        while len(_EMBEDDING_CACHE) > _EMBEDDING_CACHE_MAXSIZE:
            _EMBEDDING_CACHE.popitem(last=False)


def format_job_for_embedding(job: JobListing) -> str:
    """Build a concise, bilingual text representation of a job for embedding."""
    parts = [
        job.title or "",
        f"Company: {job.company}" if job.company else "",
        f"Location: {job.location}" if job.location else "",
        f"Category: {job.job_category}" if job.job_category else "",
        f"Type: {job.job_type}" if job.job_type else "",
        f"Level: {job.experience_level}" if job.experience_level else "",
        (job.description or "")[:700],
    ]
    return "\n".join(p for p in parts if p).strip()


def _qdrant_headers() -> Dict[str, str]:
    headers = {"Content-Type": "application/json"}
    api_key = (settings.QDRANT_API_KEY or "").strip()
    if api_key:
        headers["api-key"] = api_key
    return headers


def upsert_job_to_qdrant(job: JobListing, vector: Optional[List[float]] = None, timeout: float = 8.0) -> bool:
    """Index one active `JobListing` into Qdrant via REST API (no heavy SDK required)."""
    base_url = (settings.QDRANT_URL or "").strip().rstrip("/")
    if not base_url or not job.id:
        return False

    vec = vector or embed_query(format_job_for_embedding(job))
    if not vec:
        return False

    collection = (settings.QDRANT_COLLECTION or "jobmatch_jobs").strip()
    url = f"{base_url}/collections/{collection}/points?wait=false"
    payload = {
        "points": [
            {
                "id": int(job.id),
                "vector": vec,
                "payload": {
                    "job_id": int(job.id),
                    "title": job.title or "",
                    "company": job.company or "",
                    "location": job.location or "",
                    "job_type": job.job_type or "",
                    "job_category": job.job_category or "",
                    "is_active": bool(job.is_active),
                },
            }
        ]
    }
    try:
        resp = requests.put(url, json=payload, headers=_qdrant_headers(), timeout=timeout)
        return 200 <= resp.status_code < 300
    except Exception as exc:
        logger.warning("Qdrant upsert failed (%s)", type(exc).__name__)
        return False


def _search_qdrant_job_ids(query_vec: List[float], top_k: int, timeout: float = 6.0) -> Optional[List[int]]:
    """Query Qdrant REST API for top-K active job IDs."""
    base_url = (settings.QDRANT_URL or "").strip().rstrip("/")
    if not base_url or not query_vec:
        return None

    collection = (settings.QDRANT_COLLECTION or "jobmatch_jobs").strip()
    url = f"{base_url}/collections/{collection}/points/search"
    body = {
        "vector": query_vec,
        "limit": max(1, int(top_k)),
        "filter": {
            "must": [{"key": "is_active", "match": {"value": True}}],
        },
        "with_payload": True,
    }
    try:
        resp = requests.post(url, json=body, headers=_qdrant_headers(), timeout=timeout)
        if resp.status_code != 200:
            logger.warning("Qdrant search returned HTTP %s", resp.status_code)
            return None
        data = resp.json()
        hits = data.get("result") if isinstance(data, dict) else None
        if not isinstance(hits, list):
            return None
        ids: List[int] = []
        for hit in hits:
            if isinstance(hit, dict):
                jid = (hit.get("payload") or {}).get("job_id") or hit.get("id")
                if jid is not None:
                    ids.append(int(jid))
        return ids
    except Exception as exc:
        logger.warning("Qdrant search failed (%s); falling back to Postgres hybrid retrieval", type(exc).__name__)
        return None


def _keyword_overlap_score(query: str, text: str) -> float:
    q_tokens = {t.lower() for t in _WORD_RE.findall(query or "") if len(t) >= 2}
    if not q_tokens:
        return 0.0
    t_low = (text or "").lower()
    hits = sum(1 for tok in q_tokens if tok in t_low)
    return hits / len(q_tokens)


def retrieve_relevant_jobs(
    db: Session,
    query: str,
    candidate_skills: Optional[List[str]] = None,
    top_k: int = 5,
    max_candidates: int = 80,
) -> List[JobListing]:
    """
    Retrieve the top-K most relevant active `JobListing` rows for a user's RAG query.

    1. If `RAG_VECTOR_STORE="qdrant"` and `QDRANT_URL` is configured, searches Qdrant
       and hydrates verified active rows from PostgreSQL.
    2. Otherwise (or on Qdrant fallback), runs hybrid retrieval over recent active
       PostgreSQL jobs combining vector cosine similarity (BGE-M3 API or local MiniLM)
       with bilingual keyword overlap.
    """
    clean_query = (query or "").strip()
    if not clean_query:
        return []

    k = max(1, int(top_k or settings.RAG_TOP_K or 5))
    enriched_query = clean_query
    if candidate_skills:
        enriched_query = f"{clean_query}\nSkills: {', '.join(candidate_skills[:12])}"

    # 1. Optional Qdrant vector search path
    if (settings.RAG_VECTOR_STORE or "postgres").strip().lower() == "qdrant" and (settings.QDRANT_URL or "").strip():
        q_vec = embed_query(enriched_query)
        if q_vec:
            hit_ids = _search_qdrant_job_ids(q_vec, top_k=k)
            if hit_ids:
                rows = (
                    db.query(JobListing)
                    .filter(JobListing.id.in_(hit_ids), JobListing.is_active == True)
                    .all()
                )
                by_id = {j.id: j for j in rows}
                ordered = [by_id[jid] for jid in hit_ids if jid in by_id]
                if ordered:
                    return ordered[:k]

    # 2. PostgreSQL hybrid retrieval (keyword pre-filter + cached vector similarity)
    active_jobs = (
        db.query(JobListing)
        .filter(JobListing.is_active == True)
        .order_by(JobListing.id.desc())
        .limit(max(10, int(max_candidates)))
        .all()
    )
    if not active_jobs:
        return []

    # Pre-filter candidates via keyword overlap + recency fill before embedding
    prefilter_limit = max(k * 4, 24)
    all_pairs = [(job, format_job_for_embedding(job)) for job in active_jobs]
    kw_hits: List[Tuple[float, JobListing, str]] = []
    kw_misses: List[Tuple[float, JobListing, str]] = []
    for job, j_text in all_pairs:
        kw = _keyword_overlap_score(enriched_query, j_text)
        if kw > 0.0:
            kw_hits.append((kw, job, j_text))
        else:
            kw_misses.append((0.0, job, j_text))
    kw_hits.sort(key=lambda item: item[0], reverse=True)
    candidates = (kw_hits + kw_misses)[:prefilter_limit]

    # Look up cached job vectors and embed only [enriched_query] + cache misses
    cached_vecs: Dict[int, List[float]] = {}
    miss_indices: List[int] = []
    miss_texts: List[str] = []
    keys_by_idx: List[Tuple[int, str, str]] = []

    for idx, (_, job, j_text) in enumerate(candidates):
        key = _cache_key(job.id or 0, j_text)
        keys_by_idx.append(key)
        vec = _get_cached_vector(key)
        if vec is not None:
            cached_vecs[idx] = vec
        else:
            miss_indices.append(idx)
            miss_texts.append(j_text)

    vectors = embed_texts([enriched_query] + miss_texts)

    scored: List[Tuple[float, JobListing]] = []
    if vectors and len(vectors) == len(miss_texts) + 1:
        q_vec = vectors[0]
        for miss_pos, idx in enumerate(miss_indices):
            j_vec = vectors[miss_pos + 1]
            cached_vecs[idx] = j_vec
            _set_cached_vector(keys_by_idx[idx], j_vec)

        for idx, (_, job, j_text) in enumerate(candidates):
            sem = max(0.0, cosine_similarity(q_vec, cached_vecs[idx]))
            kw = _keyword_overlap_score(clean_query, j_text)
            score = 0.65 * sem + 0.35 * kw
            scored.append((score, job))
    else:
        # Pure keyword fallback if embeddings are unavailable
        for job, j_text in all_pairs:
            kw = _keyword_overlap_score(clean_query, j_text)
            scored.append((kw, job))

    scored.sort(key=lambda pair: pair[0], reverse=True)
    return [job for _, job in scored[:k]]
