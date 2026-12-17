"""
backend/app/services/admin_chat_analytics.py
============================================
Live PostgreSQL pipeline analytics & smart local answers for the Admin AI Assistant.
Gives Gemini, Qwen 3, and Local fallback exact real-time numbers (today's scraped jobs,
per-source counts, Raw Queue totals, top skills/categories, and user counts).
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List

from sqlalchemy import func
from sqlalchemy.orm import Session, selectinload

from app.models.models import JobListing, JobSkill, Profile, ProfileSkill, RawScrapedJob, Skill, User


def load_admin_pipeline_stats(db: Session) -> Dict[str, Any]:
    """Query real-time PostgreSQL pipeline stats for Admin AI grounding."""
    now_utc = datetime.now(timezone.utc)
    start_of_today = now_utc.replace(hour=0, minute=0, second=0, microsecond=0)
    start_of_yesterday = start_of_today - timedelta(days=1)
    last_24h = now_utc - timedelta(hours=24)

    active_q = db.query(JobListing).filter(JobListing.is_active == True)
    total_active_jobs = active_q.count()
    trash_jobs = db.query(JobListing).filter(JobListing.is_active == False, JobListing.status == "expired").count()
    hidden_jobs = db.query(JobListing).filter(JobListing.is_active == False, JobListing.status != "expired").count()

    seen_ts = func.coalesce(JobListing.scraped_at, JobListing.created_at)
    today_jobs = (
        active_q.filter(seen_ts >= start_of_today)
        .order_by(seen_ts.desc(), JobListing.id.desc())
        .all()
    )
    yesterday_jobs = (
        active_q.filter(seen_ts >= start_of_yesterday, seen_ts < start_of_today)
        .order_by(seen_ts.desc(), JobListing.id.desc())
        .all()
    )
    last_24h_count = active_q.filter(seen_ts >= last_24h).count()

    today_by_source: Dict[str, int] = {}
    for j in today_jobs:
        src = j.source or "Unknown"
        today_by_source[src] = today_by_source.get(src, 0) + 1

    yesterday_by_source: Dict[str, int] = {}
    for j in yesterday_jobs:
        src = j.source or "Unknown"
        yesterday_by_source[src] = yesterday_by_source.get(src, 0) + 1

    by_source_rows = (
        db.query(JobListing.source, func.count(JobListing.id))
        .filter(JobListing.is_active == True)
        .group_by(JobListing.source)
        .all()
    )
    jobs_by_source = sorted(
        [(src or "Unknown", int(cnt)) for src, cnt in by_source_rows],
        key=lambda x: x[1],
        reverse=True,
    )

    cat_rows = (
        db.query(JobListing.job_category, func.count(JobListing.id))
        .filter(JobListing.is_active == True)
        .group_by(JobListing.job_category)
        .all()
    )
    top_categories = sorted(
        [(cat or "General", int(cnt)) for cat, cnt in cat_rows],
        key=lambda x: x[1],
        reverse=True,
    )[:8]

    skill_rows = (
        db.query(Skill.name, func.count(JobSkill.job_id))
        .join(JobSkill, JobSkill.skill_id == Skill.id)
        .join(JobListing, JobListing.id == JobSkill.job_id)
        .filter(JobListing.is_active == True)
        .group_by(Skill.name)
        .all()
    )
    top_skills = sorted(
        [(name, int(cnt)) for name, cnt in skill_rows if name],
        key=lambda x: x[1],
        reverse=True,
    )[:10]

    raw_rows = (
        db.query(RawScrapedJob.processing_status, func.count(RawScrapedJob.id))
        .group_by(RawScrapedJob.processing_status)
        .all()
    )
    raw_counts = {st or "unknown": int(cnt) for st, cnt in raw_rows}
    raw_total = sum(raw_counts.values())

    candidates = db.query(User).filter(User.role == "user").count()
    admins = db.query(User).filter(User.role == "admin").count()

    total_profiles = int(db.query(func.count(Profile.id)).scalar() or 0)

    # Exact full-DB aggregates across ALL profiles (not truncated to the latest 15)
    level_rows = (
        db.query(Profile.experience_level, func.count(Profile.id))
        .group_by(Profile.experience_level)
        .all()
    )
    candidate_levels = sorted(
        [((lvl or "entry").strip() or "entry", int(cnt)) for lvl, cnt in level_rows],
        key=lambda x: x[1],
        reverse=True,
    )[:8]

    role_rows = (
        db.query(Profile.preferred_role, func.count(Profile.id))
        .group_by(Profile.preferred_role)
        .all()
    )
    candidate_roles = sorted(
        [((role or "Unspecified").strip() or "Unspecified", int(cnt)) for role, cnt in role_rows],
        key=lambda x: x[1],
        reverse=True,
    )[:8]

    profiles = (
        db.query(Profile)
        .options(selectinload(Profile.skills).selectinload(ProfileSkill.skill))
        .order_by(Profile.updated_at.desc(), Profile.id.desc())
        .limit(15)
        .all()
    )
    candidate_profiles = []
    for p in profiles:
        role_lbl = " ".join((p.preferred_role or "Unspecified").split())
        lvl_lbl = " ".join((p.experience_level or "entry").split())
        name_lbl = " ".join((p.full_name or "Unnamed").split())
        p_skills = sorted([ps.skill.name for ps in (p.skills or []) if ps.skill and ps.skill.name])
        candidate_profiles.append(
            {
                "user_id": p.user_id,
                "full_name": name_lbl,
                "role": role_lbl,
                "level": lvl_lbl,
                "location": " ".join((p.preferred_location or "Phnom Penh").split()),
                "education": " ".join((p.education or "Not specified").split()),
                "expected_salary": float(p.expected_salary) if p.expected_salary is not None else None,
                "skills": p_skills[:10],
            }
        )

    today_sample = [
        {
            "id": j.id,
            "title": j.title or "Untitled",
            "company": j.company or "Cambodia Hiring Organization",
            "source": j.source or "Unknown",
            "location": j.normalized_location or j.location or "Cambodia",
        }
        for j in today_jobs[:10]
    ]
    yesterday_sample = [
        {
            "id": j.id,
            "title": j.title or "Untitled",
            "company": j.company or "Cambodia Hiring Organization",
            "source": j.source or "Unknown",
            "location": j.normalized_location or j.location or "Cambodia",
        }
        for j in yesterday_jobs[:10]
    ]

    return {
        "today_utc": start_of_today.strftime("%Y-%m-%d"),
        "yesterday_utc": start_of_yesterday.strftime("%Y-%m-%d"),
        "total_active_jobs": total_active_jobs,
        "hidden_jobs": hidden_jobs,
        "trash_jobs": trash_jobs,
        "today_jobs_count": len(today_jobs),
        "yesterday_jobs_count": len(yesterday_jobs),
        "last_24h_count": last_24h_count,
        "today_by_source": sorted(today_by_source.items(), key=lambda x: x[1], reverse=True),
        "yesterday_by_source": sorted(yesterday_by_source.items(), key=lambda x: x[1], reverse=True),
        "today_sample": today_sample,
        "yesterday_sample": yesterday_sample,
        "jobs_by_source": jobs_by_source,
        "top_categories": top_categories,
        "top_skills": top_skills,
        "raw_counts": raw_counts,
        "raw_total": raw_total,
        "total_candidates": candidates,
        "total_admins": admins,
        "total_users": candidates + admins,
        "total_profiles": total_profiles,
        "candidate_roles": candidate_roles,
        "candidate_levels": candidate_levels,
        "candidate_profiles": candidate_profiles,
    }


def format_admin_analytics_context(stats: Dict[str, Any]) -> str:
    """Format live database statistics into a clean grounding block for LLMs."""
    src_str = ", ".join(f"{s}: {c}" for s, c in stats["jobs_by_source"][:10]) or "None"
    today_src_str = ", ".join(f"{s}: {c}" for s, c in stats["today_by_source"]) or "None yet today"
    yday_src_str = ", ".join(f"{s}: {c}" for s, c in stats.get("yesterday_by_source", [])) or "None"
    skills_str = ", ".join(f"{s} ({c})" for s, c in stats["top_skills"]) or "None"
    cats_str = ", ".join(f"{c} ({n})" for c, n in stats["top_categories"]) or "None"
    rc = stats["raw_counts"]

    lines = [
        f"LIVE JOBMATCH ADMIN DATABASE SNAPSHOT (Date UTC: {stats['today_utc']}):",
        f"- Total active job listings: {stats['total_active_jobs']} (Hidden: {stats.get('hidden_jobs', 0)}, Trash: {stats.get('trash_jobs', 0)})",
        f"- Jobs scraped TODAY ({stats['today_utc']} UTC): {stats['today_jobs_count']} (Breakdown: {today_src_str})",
        f"- Jobs scraped YESTERDAY ({stats.get('yesterday_utc', 'yesterday')} UTC): {stats.get('yesterday_jobs_count', 0)} (Breakdown: {yday_src_str})",
        f"- Jobs scraped in last 24 hours: {stats['last_24h_count']}",
        f"- All-time active jobs by source: {src_str}",
        f"- Raw Queue total: {stats['raw_total']} (processed: {rc.get('processed', 0)}, pending: {rc.get('pending', 0)}, duplicate: {rc.get('duplicate', 0)}, rejected: {rc.get('rejected', 0)}, failed: {rc.get('failed', 0)})",
        f"- Top In-Demand Skills: {skills_str}",
        f"- Top Hiring Categories: {cats_str}",
        f"- Registered accounts: {stats['total_users']} total ({stats['total_candidates']} candidates, {stats['total_admins']} admins, {stats.get('total_profiles', 0)} completed profiles)",
    ]
    if stats.get("candidate_levels"):
        lvl_str = ", ".join(f"{k} ({v})" for k, v in stats["candidate_levels"])
        lines.append(f"- Candidate experience levels: {lvl_str}")
    if stats.get("candidate_profiles"):
        lines.append("- Candidate user profiles (latest 15):")
        for cp in stats["candidate_profiles"]:
            sal_txt = f"${cp['expected_salary']:.0f}/mo" if cp["expected_salary"] is not None else "unspecified"
            sk_txt = ", ".join(cp["skills"]) if cp["skills"] else "none"
            lines.append(
                f"  * [User #{cp['user_id']}] {cp['full_name']} | Role: {cp['role']} ({cp['level']}) | "
                f"Location: {cp['location']} | Education: {cp['education']} | Expected: {sal_txt} | Skills: {sk_txt}"
            )
    if stats["today_sample"]:
        lines.append(f"- Latest jobs scraped today ({stats['today_utc']}):")
        for j in stats["today_sample"]:
            lines.append(f"  * [#{j['id']}] {j['title']} — {j['company']} ({j['location']}, {j['source']})")
    if stats.get("yesterday_sample"):
        lines.append(f"- Jobs scraped yesterday ({stats.get('yesterday_utc', 'yesterday')}):")
        for j in stats["yesterday_sample"]:
            lines.append(f"  * [#{j['id']}] {j['title']} — {j['company']} ({j['location']}, {j['source']})")
    return "\n".join(lines)


def build_admin_local_reply(stats: Dict[str, Any], message: str) -> str:
    """Answer Admin pipeline/analytics questions locally with exact real DB figures."""
    q = (message or "").lower()

    # 1. Today / yesterday / scraped count / recent jobs
    if any(k in q for k in ("today", "yesterday", "count", "how many", "scrap", "recent", "latest", "24h", "new")):
        lines = [
            f"### Live Scraping Count ({stats['today_utc']} UTC)",
            f"- **Scraped today ({stats['today_utc']}):** **{stats['today_jobs_count']}** new active jobs",
            f"- **Scraped yesterday ({stats.get('yesterday_utc', 'yesterday')}):** **{stats.get('yesterday_jobs_count', 0)}** active jobs",
            f"- **Scraped in last 24h:** **{stats['last_24h_count']}** jobs",
            f"- **Total active jobs in database:** **{stats['total_active_jobs']}** jobs",
        ]
        if "yesterday" in q and stats.get("yesterday_sample"):
            lines.append(f"- **Jobs scraped yesterday ({stats.get('yesterday_utc', 'yesterday')}):**")
            for j in stats["yesterday_sample"][:10]:
                lines.append(f"  - `[#{j['id']}]` **{j['title']}** — {j['company']} ({j['location']}, {j['source']})")
            return "\n".join(lines)
        if stats["today_by_source"]:
            lines.append("\n### Today's Breakdown by Source")
            for src, cnt in stats["today_by_source"]:
                lines.append(f"- **{src}:** {cnt} jobs")
        if stats["today_sample"]:
            lines.append("\n### Latest Listings Scraped Today")
            for j in stats["today_sample"][:5]:
                lines.append(f"- **{j['title']}** — {j['company']} (`{j['source']}`, {j['location']})")
        return "\n".join(lines)

    # 2. Top skills / demand
    if any(k in q for k in ("skill", "demand", "popular", "trend")):
        lines = [f"### Top In-Demand Skills (Across {stats['total_active_jobs']} Active Jobs)"]
        for idx, (name, cnt) in enumerate(stats["top_skills"][:8], 1):
            lines.append(f"{idx}. **{name}** — {cnt} jobs")
        if not stats["top_skills"]:
            lines.append("- No normalized skills linked yet.")
        return "\n".join(lines)

    # 3. Raw queue / pending / rejected / duplicate
    if any(k in q for k in ("raw", "queue", "pending", "reject", "duplicate", "failed")):
        rc = stats["raw_counts"]
        return "\n".join([
            "### Raw Queue Status",
            f"- **Total Staged:** {stats['raw_total']}",
            f"- **Processed:** {rc.get('processed', 0)}",
            f"- **Pending:** {rc.get('pending', 0)}",
            f"- **Duplicates:** {rc.get('duplicate', 0)}",
            f"- **Rejected / Failed:** {rc.get('rejected', 0) + rc.get('failed', 0)}",
        ])

    # 4. Sources breakdown
    if any(k in q for k in ("source", "telegram", "bongthom", "camhr", "jobnet", "jobify", "linkedin")):
        lines = [f"### Active Jobs by Source ({stats['total_active_jobs']} Total)"]
        for src, cnt in stats["jobs_by_source"][:10]:
            lines.append(f"- **{src}:** {cnt} jobs")
        return "\n".join(lines)

    # 5. Categories / sectors
    if any(k in q for k in ("categor", "sector", "industry", "tech", "finance", "banking")):
        lines = [f"### Top Hiring Categories ({stats['total_active_jobs']} Active Jobs)"]
        for idx, (cat, cnt) in enumerate(stats["top_categories"], 1):
            lines.append(f"{idx}. **{cat}** — {cnt} jobs")
        return "\n".join(lines)

    # 6. Users / accounts / profiles
    if any(k in q for k in ("user", "candidate", "profile", "account", "admin")):
        lines = [
            "### Registered Accounts & Candidate Profiles",
            f"- **Total Accounts:** {stats['total_users']} ({stats['total_candidates']} candidates, {stats['total_admins']} admins)",
            f"- **Completed Candidate Profiles:** {stats.get('total_profiles', 0)}",
        ]
        if stats.get("candidate_levels"):
            lvl_str = ", ".join(f"{k}: {v}" for k, v in stats["candidate_levels"])
            lines.append(f"- **Experience Levels:** {lvl_str}")
        if stats.get("candidate_profiles"):
            lines.append("- **Recent Candidate Profiles:**")
            for cp in stats["candidate_profiles"][:8]:
                sal_txt = f"${cp['expected_salary']:.0f}/mo" if cp["expected_salary"] is not None else "unspecified"
                sk_txt = ", ".join(cp["skills"][:5]) if cp["skills"] else "none"
                lines.append(
                    f"  - **{cp['full_name']}** — {cp['role']} ({cp['level']}, {cp['location']}, {sal_txt}) · Skills: {sk_txt}"
                )
        return "\n".join(lines)

    # Default executive summary for any general admin prompt
    rc = stats["raw_counts"]
    top_sk = ", ".join(f"{s} ({c})" for s, c in stats["top_skills"][:5]) or "None"
    top_src = ", ".join(f"{s} ({c})" for s, c in stats["jobs_by_source"][:5]) or "None"
    return "\n".join([
        f"### JobMatch Live Pipeline Summary ({stats['today_utc']} UTC)",
        f"- **Active Job Listings:** {stats['total_active_jobs']} (**{stats['today_jobs_count']}** scraped today, **{stats['last_24h_count']}** in last 24h)",
        f"- **Top Sources:** {top_src}",
        f"- **Raw Queue:** {stats['raw_total']} staged ({rc.get('pending', 0)} pending, {rc.get('processed', 0)} processed)",
        f"- **Top Skills:** {top_sk}",
        f"- **Users:** {stats['total_users']} ({stats['total_candidates']} candidates, {stats['total_admins']} admins)",
    ])
