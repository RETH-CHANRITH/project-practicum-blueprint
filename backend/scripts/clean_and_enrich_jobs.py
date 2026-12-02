"""
backend/scripts/clean_and_enrich_jobs.py
========================================
One-off / repeatable data hygiene script that applies the professional
job_cleaner pipeline to all existing active JobListing rows in PostgreSQL:

1. Cleans noisy titles (leading headcounts, hype adjectives, trailing
   "to join their team", location tails, all-lowercase typos).
2. Recovers real role titles from descriptions when title == 'General Staff'.
3. Deactivates non-job noise (scam PSAs, volunteering events, youth ambassador
   programs, unparseable image-only 'General Staff' banners) by setting
   is_active = False, status = 'closed' (non-destructive).
4. Eliminates 'Unknown' job_category, job_subcategory, and job_level.
5. Populates canonical JobSkill links via synonym-aware skill extraction.

Usage:
    cd backend && tests/venv/bin/python scripts/clean_and_enrich_jobs.py
"""

from __future__ import annotations

import os
import sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.core.database import SessionLocal
from app.models import JobListing, JobSkill, Skill
from app.services.job_cleaner import (
    GENERIC_TITLES,
    canonical_job_level,
    clean_job_title,
    extract_canonical_skill_names,
    infer_category_fallback,
    infer_job_subcategory,
    is_non_job_post,
    recover_title_from_description,
)


def main() -> None:
    db = SessionLocal()
    try:
        all_skills = db.query(Skill).all()
        skill_by_lower = {s.name.strip().lower(): s for s in all_skills if s.name}
        available_names = list(skill_by_lower.keys())

        jobs = (
            db.query(JobListing)
            .filter(JobListing.is_active == True, JobListing.duplicate_of == None)
            .order_by(JobListing.id.desc())
            .all()
        )
        before_count = len(jobs)
        before_unknown_cat = sum(1 for j in jobs if (j.job_category or "Unknown") in ("Unknown", "Other"))
        before_unknown_sub = sum(1 for j in jobs if (j.job_subcategory or "Unknown") == "Unknown")
        before_unknown_lvl = sum(1 for j in jobs if (j.job_level or "Unknown") == "Unknown")
        before_with_skills = sum(
            1 for j in jobs
            if db.query(JobSkill).filter(JobSkill.job_id == j.id).count() > 0
        )

        deactivated_reasons: Counter[str] = Counter()
        titles_cleaned = 0
        titles_recovered = 0
        cats_fixed = 0
        subs_fixed = 0
        levels_fixed = 0
        skills_added_total = 0

        for job in jobs:
            orig_title = (job.title or "").strip()
            new_title = clean_job_title(orig_title)

            if new_title.lower() in GENERIC_TITLES:
                recovered = recover_title_from_description(job.description)
                if recovered:
                    new_title = recovered
                    titles_recovered += 1

            reject, reason = is_non_job_post(
                new_title, job.company, job.description, raw_title=job.raw_title
            )
            if reject:
                job.is_active = False
                job.status = "closed"
                deactivated_reasons[reason] += 1
                continue

            if new_title and new_title != orig_title:
                job.title = new_title
                titles_cleaned += 1

            # Normalize category, subcategory, and level
            new_cat = infer_category_fallback(job.job_category, job.title, job.description)
            if new_cat != job.job_category:
                job.job_category = new_cat
                cats_fixed += 1

            new_sub = infer_job_subcategory(job.job_category, job.title, job.description, job.job_subcategory)
            if new_sub != job.job_subcategory:
                job.job_subcategory = new_sub
                subs_fixed += 1

            new_lvl = canonical_job_level(job.job_level, job.experience_level, job.title)
            if new_lvl != job.job_level:
                job.job_level = new_lvl
                levels_fixed += 1

            # Sync JobSkill links cleanly (removes false-positive links and adds accurate ones)
            matched_names = extract_canonical_skill_names(
                title=job.title,
                description=job.description,
                available_skill_names=available_names,
            )
            desired_skill_ids = {
                skill_by_lower[name.lower()].id
                for name in matched_names
                if name.lower() in skill_by_lower
            }
            existing_rows = (
                db.query(JobSkill).filter(JobSkill.job_id == job.id).all()
            )
            existing_ids = {row.skill_id for row in existing_rows}
            for row in existing_rows:
                if row.skill_id not in desired_skill_ids:
                    db.delete(row)
            for sid in desired_skill_ids:
                if sid not in existing_ids:
                    db.add(JobSkill(job_id=job.id, skill_id=sid))
                    skills_added_total += 1

        db.commit()

        # Post-run metrics
        active_after = (
            db.query(JobListing)
            .filter(JobListing.is_active == True, JobListing.duplicate_of == None)
            .order_by(JobListing.id.desc())
            .all()
        )
        after_count = len(active_after)
        after_unknown_cat = sum(1 for j in active_after if (j.job_category or "Unknown") in ("Unknown", "Other"))
        after_unknown_sub = sum(1 for j in active_after if (j.job_subcategory or "Unknown") == "Unknown")
        after_unknown_lvl = sum(1 for j in active_after if (j.job_level or "Unknown") == "Unknown")
        after_with_skills = sum(
            1 for j in active_after
            if db.query(JobSkill).filter(JobSkill.job_id == j.id).count() > 0
        )

        print("=" * 64)
        print("JOB DATA CLEANING & ENRICHMENT REPORT")
        print("=" * 64)
        print(f"Active unique jobs : {before_count} -> {after_count} (deactivated {sum(deactivated_reasons.values())} noise rows)")
        print(f"Deactivated by type: {dict(deactivated_reasons)}")
        print(f"Titles cleaned     : {titles_cleaned} (recovered from General Staff: {titles_recovered})")
        print(f"Unknown categories : {before_unknown_cat} -> {after_unknown_cat} (fixed {cats_fixed})")
        print(f"Unknown subcats    : {before_unknown_sub} -> {after_unknown_sub} (fixed {subs_fixed})")
        print(f"Unknown job_levels : {before_unknown_lvl} -> {after_unknown_lvl} (fixed {levels_fixed})")
        print(f"Jobs with skills   : {before_with_skills}/{before_count} -> {after_with_skills}/{after_count} (+{skills_added_total} skill links)")
        print("=" * 64)
        print("TOP 12 CLEANEST NEWEST ACTIVE JOBS:")
        for j in active_after[:12]:
            sk_names = [
                s.name
                for s in db.query(Skill)
                .join(JobSkill, JobSkill.skill_id == Skill.id)
                .filter(JobSkill.job_id == j.id)
                .all()
            ]
            print(
                f"  #{j.id} | {j.title} @ {j.company} | "
                f"{j.job_category} > {j.job_subcategory} | {j.job_level} | "
                f"skills={sk_names}"
            )
    finally:
        db.close()


if __name__ == "__main__":
    main()
