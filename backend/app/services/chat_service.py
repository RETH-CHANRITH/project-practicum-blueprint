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


def _is_khmer(text: str) -> bool:
    return any("\u1780" <= ch <= "\u17ff" for ch in (text or ""))


def _build_offline_fallback_reply(
    candidate: Dict[str, Any],
    target_job: Optional[JobListing],
    all_matches: List[Dict[str, Any]],
    message: str = "",
) -> str:
    """Smart intent-aware offline career reply grounded on local MiniLM matches."""
    q = (message or "").lower()
    kh = _is_khmer(message)
    skills = candidate["skills"]
    skills_txt = ", ".join(skills) if skills else ("មិនទាន់មានជំនាញ" if kh else "no skills added yet")
    # Only ground on genuine skill-matched jobs when available so offline
    # replies never suggest unrelated zero-skill jobs (e.g. Lab Intern).
    skill_matched = [m for m in all_matches if (m.get("matched_skills") or [])]
    ranked = sorted(
        skill_matched if skill_matched else all_matches,
        key=lambda m: float(m.get("ranking_score") or 0.0),
        reverse=True,
    )
    top_matches = ranked[:4]

    if target_job:
        match_item = next((m for m in all_matches if m["job"].id == target_job.id), None)
        if match_item:
            pct = round(float(match_item.get("ranking_score", 0.0)) * 100)
            matched = ", ".join(match_item.get("matched_skills") or []) or "none yet"
            missing = ", ".join(match_item.get("missing_skills") or []) or "none"
            if kh:
                return (
                    f"សម្រាប់ការងារ '{target_job.title}' នៅ {target_job.company}៖ ពិន្ទុសមគ្នារបស់អ្នកគឺ {pct}% "
                    f"(ជំនាញត្រូវគ្នា៖ {matched} | ជំនាញគួររៀនបន្ថែម៖ {missing})។"
                )
            return (
                f"For '{target_job.title}' at {target_job.company}, your match score is {pct}%.\n"
                f"• Matched skills: {matched}\n"
                f"• Skills to improve: {missing}"
            )

    # Intent 1: Skills to learn / skill gaps
    if any(k in q for k in ("skill", "learn", "gap", "missing", "ជំនាញ", "រៀន")):
        missing_counts: Dict[str, int] = {}
        for m in all_matches[:15]:
            for s in m.get("missing_skills") or []:
                missing_counts[s] = missing_counts.get(s, 0) + 1
        top_missing = [
            s for s, _ in sorted(missing_counts.items(), key=lambda kv: -kv[1])[:5]
        ]
        gap_txt = ", ".join(top_missing) if top_missing else "Git, SQL, REST API, English Communication"
        if kh:
            return (
                f"ជំនាញបច្ចុប្បន្នរបស់អ្នក៖ {skills_txt}។\n\n"
                f"ផ្អែកលើការងារដែលកំពុងជ្រើសរើសនៅកម្ពុជា ជំនាញដែលអ្នកគួររៀនបន្ថែមគឺ៖ {gap_txt}។"
            )
        return (
            f"Your current skills: {skills_txt}.\n\n"
            f"Based on your top matching Cambodia vacancies, the highest-impact skills to learn next are: {gap_txt}."
        )

    # Intent 2: Internships
    if any(k in q for k in ("intern", "កម្មសិក្សា", "ហាត់ការ")):
        interns = [
            m for m in all_matches
            if "intern" in (m["job"].title or "").lower()
            or "intern" in (m["job"].experience_level or "").lower()
            or "intern" in (m["job"].job_type or "").lower()
        ][:3]
        if interns:
            lines = [
                f"{i}. {m['job'].title} at {m['job'].company} ({round(float(m['ranking_score']) * 100)}%)"
                for i, m in enumerate(interns, 1)
            ]
            if kh:
                return "ការងារកម្មសិក្សាដែលសមនឹងអ្នកបំផុត៖\n" + "\n".join(lines)
            return "Top internships matching your profile:\n" + "\n".join(lines)

    # Intent 3: CV / Interview tips
    if any(k in q for k in ("cv", "resume", "interview", "សម្ភាសន៍")):
        if kh:
            return (
                f"គន្លឹះ CV និងសម្ភាសន៍សម្រាប់ជំនាញ ({skills_txt})៖\n"
                "1. បង្ហាញគម្រោងជាក់ស្តែង + លីង GitHub នៅផ្នែកខាងលើនៃ CV។\n"
                "2. រៀបរាប់ពីបញ្ហាដែលអ្នកបានដោះស្រាយ និងបច្ចេកវិទ្យាដែលបានប្រើ។\n"
                "3. ត្រៀមឧទាហរណ៍ពីការងារជាក្រុម និងគម្រោងសំខាន់បំផុតរបស់អ្នក។"
            )
        return (
            f"Quick CV & interview tips for your profile ({skills_txt}):\n"
            "1. Put your strongest real projects + GitHub links at the top of your CV.\n"
            "2. Highlight measurable impact (features shipped, APIs built, tests written).\n"
            "3. Be ready to walk through one project end-to-end during the interview."
        )

    # Default: Best matching jobs summary (Khmer or English)
    if top_matches:
        lines = [
            f"{idx}. {m['job'].title} at {m['job'].company} ({round(float(m['ranking_score']) * 100)}%)"
            for idx, m in enumerate(top_matches, 1)
        ]
        if kh:
            return (
                f"ផ្អែកលើជំនាញរបស់អ្នក ({skills_txt}) ការងារដែលសមបំផុតឥឡូវនេះគឺ៖\n"
                + "\n".join(lines)
            )
        return (
            f"Based on your profile ({skills_txt}), your top matching jobs right now are:\n"
            + "\n".join(lines)
        )

    return (
        "សូមបន្ថែមជំនាញនៅក្នុង Profile របស់អ្នក ដើម្បីឱ្យ AI អាចណែនាំការងារបានកាន់តែច្បាស់!"
        if kh
        else "Add a few skills in your Profile so I can recommend the best matching jobs for you!"
    )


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

    # Ground Gemini strictly on genuine skill-matched jobs when available so
    # it never recommends unrelated zero-skill postings (e.g. Lab Intern).
    skill_matched = [m for m in all_matches if (m.get("matched_skills") or [])]
    ranked = sorted(
        skill_matched if skill_matched else all_matches,
        key=lambda m: float(m.get("ranking_score") or 0.0),
        reverse=True,
    )
    top_matches = ranked[:5]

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
            timeout=6.0,
        )
        if reply_text:
            return {
                "reply": reply_text,
                "model": model_name,
                "source": "gemini",
                "used_job_id": target_job.id if target_job else None,
            }

    return {
        "reply": _build_offline_fallback_reply(
            candidate, target_job, all_matches, message
        ),
        "model": "local-fallback",
        "source": "fallback",
        "used_job_id": target_job.id if target_job else None,
    }
