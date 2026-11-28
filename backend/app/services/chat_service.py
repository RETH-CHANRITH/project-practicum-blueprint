"""
backend/app/services/chat_service.py
====================================
Bilingual (Khmer + English) AI Career Chat Assistant grounded on candidate profile,
MiniLM matching outputs, and active PostgreSQL job listings.

Uses Gemini API when online and gracefully degrades to a deterministic local fallback
based on the candidate's MiniLM matches if Gemini is offline, disabled, or unavailable.
"""

from __future__ import annotations

import logging
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session, selectinload

from app.models.models import JobListing, Profile, ProfileSkill, User
from app.services.gemini_client import generate_text, get_gemini_config, is_gemini_configured
from app.services.matching_engine import compute_ai_recommendations

logger = logging.getLogger(__name__)


def _load_candidate_context(db: Session, user: User) -> Dict[str, Any]:
    """Load candidate profile attributes and skill names."""
    profile = (
        db.query(Profile)
        .options(selectinload(Profile.skills).selectinload(ProfileSkill.skill))
        .filter(Profile.user_id == user.id)
        .first()
    )
    if not profile:
        return {
            "full_name": user.email.split("@")[0],
            "education": "Not specified",
            "experience_level": "entry",
            "preferred_role": "Not specified",
            "preferred_location": "Phnom Penh",
            "skills": [],
        }

    skills = sorted([ps.skill.name for ps in profile.skills if ps.skill and ps.skill.name])
    return {
        "full_name": profile.full_name or user.email.split("@")[0],
        "education": profile.education or "Not specified",
        "experience_level": profile.experience_level or "entry",
        "preferred_role": profile.preferred_role or "Not specified",
        "preferred_location": profile.preferred_location or "Phnom Penh",
        "skills": skills,
    }


def _format_job_context(job: Any, match_item: Optional[Dict[str, Any]] = None) -> str:
    """Format a compact job summary from either JobListing ORM or JobItemResponse."""
    raw_skills = getattr(job, "skills", None) or []
    req_skills = [
        s if isinstance(s, str) else s.skill.name
        for s in raw_skills
        if isinstance(s, str) or (getattr(s, "skill", None) and s.skill.name)
    ]
    sal_min = getattr(job, "salary_min", None)
    sal_max = getattr(job, "salary_max", None)
    sal_curr = getattr(job, "salary_currency", "USD")
    sal_per = getattr(job, "salary_period", "monthly")
    is_neg = getattr(job, "is_negotiable", False)
    sal = (
        f"{sal_min}-{sal_max or sal_min} {sal_curr}/{sal_per}"
        if sal_min is not None
        else ("Negotiable" if is_neg else "Not stated")
    )
    loc = getattr(job, "normalized_location", None) or getattr(job, "location", "Phnom Penh")
    lines = [
        f"- [Job #{job.id}] {job.title} at {job.company} ({loc})",
        f"  Category: {getattr(job, 'job_category', 'Unknown')} | Level: {getattr(job, 'job_level', 'Unknown')} | Type: {getattr(job, 'job_type', 'full_time')} | Salary: {sal}",
    ]
    if req_skills:
        lines.append(f"  Required skills: {', '.join(req_skills[:12])}")
    if match_item:
        pct = round(float(match_item.get("ranking_score", 0.0)) * 100)
        matched = ", ".join(match_item.get("matched_skills") or []) or "none"
        missing = ", ".join(match_item.get("missing_skills") or []) or "none"
        lines.append(f"  Candidate match score: {pct}% | Matched: {matched} | Missing: {missing}")
    desc = (getattr(job, "description", None) or "")[:350].replace("\n", " ")
    if desc:
        lines.append(f"  Excerpt: {desc}")
    return "\n".join(lines)


def _build_offline_fallback_reply(
    candidate: Dict[str, Any],
    target_job: Optional[JobListing],
    top_matches: List[Dict[str, Any]],
) -> str:
    """Deterministic career response when Gemini is offline or rate-limited."""
    skills_txt = ", ".join(candidate["skills"]) if candidate["skills"] else "no skills added yet"
    parts = [
        f"Live Gemini chat is currently offline, so here is a summary from your local JobMatch engine (your skills: {skills_txt})."
    ]

    if target_job:
        match_item = next((m for m in top_matches if m["job"].id == target_job.id), None)
        if match_item:
            pct = round(float(match_item.get("ranking_score", 0.0)) * 100)
            matched = ", ".join(match_item.get("matched_skills") or []) or "none yet"
            missing = ", ".join(match_item.get("missing_skills") or []) or "none"
            parts.append(
                f"For '{target_job.title}' at {target_job.company}: your current match score is {pct}% "
                f"(matched: {matched}; missing skills to learn: {missing})."
            )
        else:
            parts.append(f"Target job: '{target_job.title}' at {target_job.company} ({target_job.job_category}).")

    if top_matches:
        top_lines = [
            f"{idx}. {m['job'].title} at {m['job'].company} ({round(float(m['ranking_score']) * 100)}%)"
            for idx, m in enumerate(top_matches[:3], 1)
        ]
        parts.append("Your top local AI job matches right now: " + "; ".join(top_lines) + ".")

    return "\n\n".join(parts)


def generate_career_chat_reply(
    db: Session,
    user: User,
    message: str,
    job_id: Optional[int] = None,
    history: Optional[List[Dict[str, str]]] = None,
) -> Dict[str, Any]:
    """
    Answer a candidate's career or job question using grounded Gemini API,
    falling back safely to deterministic MiniLM match insights when offline.
    """
    target_job: Optional[JobListing] = None
    if job_id is not None:
        target_job = (
            db.query(JobListing)
            .filter(JobListing.id == job_id, JobListing.is_active == True)
            .first()
        )
        if not target_job:
            raise LookupError(f"Job with ID {job_id} not found")

    candidate = _load_candidate_context(db, user)
    _, _, model_name = get_gemini_config()

    try:
        all_matches = compute_ai_recommendations(user_id=user.id, db=db)
    except Exception as exc:
        logger.warning("Chat grounding match lookup failed: %s", exc)
        all_matches = []

    top_matches = all_matches[:3]

    if is_gemini_configured():
        context_blocks = [
            "CANDIDATE PROFILE:",
            f"- Name: {candidate['full_name']}",
            f"- Preferred role: {candidate['preferred_role']}",
            f"- Experience level: {candidate['experience_level']}",
            f"- Education: {candidate['education']}",
            f"- Preferred location: {candidate['preferred_location']}",
            f"- Skills: {', '.join(candidate['skills']) if candidate['skills'] else 'None specified'}",
            "",
        ]
        if target_job:
            match_item = next((m for m in all_matches if m["job"].id == target_job.id), None)
            context_blocks.append("REFERENCED JOB:")
            context_blocks.append(_format_job_context(target_job, match_item))
            context_blocks.append("")

        if top_matches:
            context_blocks.append("TOP PERSONALIZED JOB MATCHES (MiniLM + Skill Coverage):")
            for m in top_matches:
                context_blocks.append(_format_job_context(m["job"], m))

        system_instruction = (
            "You are JobMatch Cambodia Career Assistant. Reply clearly, concisely, and accurately in the same "
            "language as the user's question (Khmer or English). Base job/skill advice strictly on the provided "
            "candidate profile, MiniLM match scores, and Cambodian job context. Never invent salaries, companies, "
            "or contact details not shown in the context."
        )
        grounded_prompt = "\n".join(context_blocks) + f"\n\nUSER QUESTION:\n{message.strip()}"
        trimmed_history = (history or [])[-6:]
        reply_text = generate_text(
            prompt=grounded_prompt,
            system_instruction=system_instruction,
            history=trimmed_history,
            temperature=0.3,
            timeout=15.0,
        )
        if reply_text:
            return {
                "reply": reply_text,
                "model": model_name,
                "source": "gemini",
                "used_job_id": target_job.id if target_job else None,
            }

    return {
        "reply": _build_offline_fallback_reply(candidate, target_job, top_matches),
        "model": "local-fallback",
        "source": "fallback",
        "used_job_id": target_job.id if target_job else None,
    }
