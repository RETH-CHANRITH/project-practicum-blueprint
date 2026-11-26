import re
import sys
import os

# Add backend directory to path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from app.core.database import SessionLocal
from app.models.models import TelegramJob, JobListing, Source, WebJob
from app.services.scraper import (
    _extract_telegram_title_and_company,
    _parse_telegram_contacts,
    _extract_company_url,
    _select_telegram_application_url,
    _normalize_location,
    _extract_location_hint,
    _parse_salary_from_text,
    _parse_deadline_from_text,
    _parse_openings_from_text,
    _compute_telegram_parse_confidence,
    _is_non_job_telegram_post,
)
from app.services.dedup_manager import (
    compute_dedup_hash,
    find_matching_main_job,
    merge_into_main_job,
)
from app.services.company_resolver import resolve_company
from app.services.job_classifier import (
    classify_job,
    canonicalize_experience_level,
    normalize_job_type,
    normalize_work_arrangement,
)


def _resolve_channel_source_id(db, channel_handle: str, cache: dict) -> int:
    clean_ch = (channel_handle or "").lstrip("@").strip().lower()
    if clean_ch in cache:
        return cache[clean_ch]
    src = db.query(Source).filter(Source.url.ilike(f"%t.me/{clean_ch}%")).first()
    if src:
        cache[clean_ch] = src.id
        return src.id
    return None


def reprocess_all():
    db = SessionLocal()
    try:
        tg_jobs = db.query(TelegramJob).order_by(TelegramJob.id.asc()).all()
        print(f"Reprocessing {len(tg_jobs)} telegram jobs...")

        source_cache = {}
        updated_count = 0
        for tg in tg_jobs:
            raw_text = tg.raw_text or ""
            lines = [l.strip() for l in raw_text.split("\n") if l.strip()]
            new_title, raw_title, new_company = _extract_telegram_title_and_company(lines, raw_text)
            apply_tg, apply_em, apply_ph = _parse_telegram_contacts(raw_text)
            app_url = _select_telegram_application_url(raw_text, tg.source_url)
            comp_url = _extract_company_url(raw_text, tg.source_url)

            # Re-normalize location, salary, job_type, work_arrangement, openings, deadline
            loc_hint = _extract_location_hint(raw_text)
            norm_loc = _normalize_location((loc_hint or raw_text).lower())
            if loc_hint and norm_loc == "Phnom Penh, Cambodia" and "phnom penh" not in loc_hint.lower() and "ភ្នំពេញ" not in loc_hint.lower():
                norm_loc = _normalize_location(raw_text.lower())
            clean_loc = norm_loc.replace(", Cambodia", "").strip() or "Phnom Penh"

            sal_min, sal_max, sal_curr, sal_period, sal_neg = _parse_salary_from_text(raw_text)
            deadline = _parse_deadline_from_text(raw_text) or tg.deadline
            openings = _parse_openings_from_text(raw_text)
            work_arr = normalize_work_arrangement(title=new_title, text=raw_text, default="on-site")
            job_type = normalize_job_type(title=new_title, text=raw_text)

            new_hash = compute_dedup_hash(new_title, new_company, norm_loc)
            classification = classify_job(
                title=new_title,
                description=raw_text,
                company=new_company,
                existing_work_arrangement=work_arr,
            )
            final_work_arr = normalize_work_arrangement(raw_val=classification.get("work_arrangement"), default=work_arr)
            exp_level = canonicalize_experience_level(
                classification.get("job_level"),
                title=new_title,
                fallback="internship" if job_type == "internship" else "entry",
            )
            source_id = _resolve_channel_source_id(db, tg.source, source_cache)
            parse_conf = _compute_telegram_parse_confidence(
                title=new_title,
                company=new_company,
                has_contact=bool(apply_tg or apply_em or apply_ph or app_url != tg.source_url),
                description=raw_text,
            )
            non_job = _is_non_job_telegram_post(raw_text)

            tg.title = new_title
            tg.company = new_company
            tg.location = clean_loc
            tg.normalized_location = norm_loc
            tg.job_type = job_type
            tg.salary_min = sal_min
            tg.salary_max = sal_max
            tg.salary_currency = sal_curr
            tg.salary_period = sal_period
            tg.is_negotiable = sal_neg
            tg.deadline = deadline
            tg.dedup_hash = new_hash
            tg.parse_confidence = parse_conf
            tg.is_active = not non_job
            tg.apply_telegram = apply_tg
            tg.apply_email = apply_em
            tg.apply_phone = apply_ph
            tg.application_url = app_url
            tg.experience_level = exp_level
            tg.work_arrangement = final_work_arr

            # Sync matching JobListing record back to clean raw Telegram source (heals any historical merge pollution)
            jl = db.query(JobListing).filter(JobListing.source_url == tg.source_url).first()
            if jl:
                jl.is_active = not non_job
                jl.title = new_title
                jl.raw_title = raw_title
                jl.company = new_company
                jl.description = raw_text
                jl.location = clean_loc
                jl.normalized_location = norm_loc
                jl.job_type = job_type
                jl.experience_level = exp_level
                jl.salary_min = sal_min
                jl.salary_max = sal_max
                jl.salary_currency = sal_curr
                jl.salary_period = sal_period
                jl.is_negotiable = sal_neg
                jl.openings = openings
                jl.deadline = deadline
                if tg.posted_at:
                    jl.posted_at = tg.posted_at
                jl.dedup_hash = new_hash
                jl.apply_telegram = apply_tg
                jl.apply_email = apply_em
                jl.apply_phone = apply_ph
                jl.application_url = app_url
                jl.company_url = comp_url
                if source_id:
                    jl.source_id = source_id
                jl.job_category = classification.get("job_category", jl.job_category)
                jl.job_subcategory = classification.get("job_subcategory", jl.job_subcategory)
                jl.job_level = classification.get("job_level", jl.job_level)
                jl.classification_confidence = classification.get("classification_confidence")
                jl.classification_source = classification.get("classification_source", "rule")
                jl.work_arrangement = final_work_arr

                comp_entity, _ = resolve_company(db, new_company, auto_create=True)
                if comp_entity:
                    jl.company_id = comp_entity.id

                updated_count += 1

        # Also re-normalize & re-classify non-Telegram scraped jobs (e.g. LinkedIn, Web) excluding seeded samples 1..6
        other_scraped = db.query(JobListing).filter(JobListing.id > 6, JobListing.source != "Telegram").order_by(JobListing.id.asc()).all()
        for jl in other_scraped:
            desc = jl.description or ""
            loc_raw = jl.location or "Phnom Penh"
            norm_loc = _normalize_location(loc_raw.lower())
            if norm_loc == "Phnom Penh, Cambodia" and "phnom penh" not in loc_raw.lower() and desc:
                loc_hint = _extract_location_hint(desc)
                norm_loc = _normalize_location((loc_hint or desc).lower())
            sal_min, sal_max, sal_curr, sal_period, sal_neg = _parse_salary_from_text(desc)
            job_type = normalize_job_type(title=jl.title, text=desc)
            work_arr = normalize_work_arrangement(title=jl.title, text=desc, default="on-site")
            classification = classify_job(
                title=jl.title,
                description=desc,
                company=jl.company,
                existing_work_arrangement=work_arr,
            )
            final_work_arr = normalize_work_arrangement(raw_val=classification.get("work_arrangement"), default=work_arr)
            exp_level = canonicalize_experience_level(
                classification.get("job_level"),
                title=jl.title,
                fallback="internship" if job_type == "internship" else "entry",
            )
            jl.normalized_location = norm_loc
            jl.salary_min = sal_min
            jl.salary_max = sal_max
            jl.salary_currency = sal_curr
            jl.salary_period = sal_period
            jl.is_negotiable = sal_neg
            jl.job_type = job_type
            jl.work_arrangement = final_work_arr
            jl.experience_level = exp_level
            jl.job_category = classification.get("job_category", jl.job_category)
            jl.job_subcategory = classification.get("job_subcategory", jl.job_subcategory)
            jl.job_level = classification.get("job_level", jl.job_level)
            jl.classification_confidence = classification.get("classification_confidence")
            jl.classification_source = classification.get("classification_source", "rule")
            wj = db.query(WebJob).filter(WebJob.source_url == jl.source_url).first()
            if wj:
                wj.normalized_location = norm_loc
                wj.salary_min = sal_min
                wj.salary_max = sal_max
                wj.salary_currency = sal_curr
                wj.salary_period = sal_period
                wj.is_negotiable = sal_neg
                wj.job_type = job_type
                wj.work_arrangement = final_work_arr
                wj.experience_level = exp_level
                wj.dedup_hash = compute_dedup_hash(jl.title, jl.company, norm_loc)

        # Recompute canonical dedup_hash on ALL JobListing rows & temporarily toggle active state
        # so find_matching_main_job evaluates strictly chronologically with zero duplicated logic.
        all_jls = db.query(JobListing).order_by(JobListing.id.asc()).all()
        active_ids = [j.id for j in all_jls if j.is_active]
        for j in all_jls:
            j.dedup_hash = compute_dedup_hash(j.title, j.company, j.normalized_location or j.location)
            j.duplicate_of = None
            j.is_active = False
        db.commit()
        print(f"Updated {updated_count} Telegram job listings & synced {len(all_jls)} canonical hashes!")

        print("Re-evaluating duplicates using unified 3-tier pipeline...")
        dups_flagged = 0
        for j in db.query(JobListing).filter(JobListing.id.in_(active_ids)).order_by(JobListing.id.asc()).all():
            main_match = find_matching_main_job(
                db=db,
                title=j.title,
                company=j.company,
                location=j.normalized_location or j.location or "Phnom Penh",
                dedup_hash=j.dedup_hash,
                apply_email=j.apply_email,
                apply_phone=j.apply_phone,
                apply_telegram=j.apply_telegram,
                posted_at=j.posted_at,
                description=j.description,
                application_url=j.application_url,
            )
            j.is_active = True
            if main_match:
                j.duplicate_of = main_match.id
                merge_into_main_job(
                    db=db,
                    main_job=main_match,
                    incoming={
                        "salary_min": j.salary_min,
                        "salary_max": j.salary_max,
                        "salary_currency": j.salary_currency,
                        "salary_period": j.salary_period,
                        "is_negotiable": j.is_negotiable,
                        "company_logo_url": j.company_logo_url,
                        "company_url": j.company_url,
                        "work_arrangement": j.work_arrangement,
                        "openings": j.openings,
                        "deadline": j.deadline,
                        "posted_at": j.posted_at,
                        "description": j.description,
                        "job_category": j.job_category,
                        "job_subcategory": j.job_subcategory,
                        "job_level": j.job_level,
                        "classification_confidence": j.classification_confidence,
                        "classification_source": j.classification_source,
                    },
                )
                dups_flagged += 1
            db.flush()

        db.commit()
        print(f"Duplicate re-evaluation complete. Total true duplicates flagged: {dups_flagged}")

    finally:
        db.close()


if __name__ == "__main__":
    reprocess_all()
