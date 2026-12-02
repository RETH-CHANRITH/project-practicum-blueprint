"""One-off backfill script to populate genuine company logo URLs on active job listings."""

import os
import sys
import requests

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.core.database import SessionLocal
from app.models.models import JobListing
from app.services.logo_resolver import (
    extract_cambojob_logo_from_html,
    resolve_company_logo_url,
)


def main() -> None:
    db = SessionLocal()
    updated_jobs = 0
    updated_companies = 0
    session = requests.Session()
    session.headers.update({"User-Agent": "JobMatchCambodia/1.0"})

    try:
        jobs = (
            db.query(JobListing)
            .filter(
                JobListing.is_active == True,
                JobListing.duplicate_of.is_(None),
                JobListing.company_logo_url.is_(None),
            )
            .order_by(JobListing.created_at.desc())
            .all()
        )

        for job in jobs:
            logo_url = None

            # 1. Check CamboJob detail page for uploaded employer logo if applicable
            for candidate_link in (job.application_url, job.source_url):
                if candidate_link and "cambojob.com/jobs/jobs-show-" in candidate_link:
                    try:
                        resp = session.get(candidate_link, timeout=5)
                        if resp.status_code == 200:
                            logo_url = extract_cambojob_logo_from_html(resp.text)
                    except Exception:
                        pass
                    if logo_url:
                        break

            # 2. Fall back to company website / Facebook page favicon resolution
            if not logo_url:
                rel_logo = job.company_rel.logo_url if job.company_rel else None
                rel_web = job.company_rel.website_url if job.company_rel else None
                logo_url = resolve_company_logo_url(
                    job.company_logo_url,
                    rel_logo,
                    job.company_url,
                    rel_web,
                )

            if logo_url:
                job.company_logo_url = logo_url
                updated_jobs += 1
                if job.company_rel and not job.company_rel.logo_url:
                    job.company_rel.logo_url = logo_url
                    updated_companies += 1

        db.commit()
        print(
            f"Backfill complete: updated {updated_jobs} jobs and "
            f"{updated_companies} companies out of {len(jobs)} scanned."
        )
    finally:
        session.close()
        db.close()


if __name__ == "__main__":
    main()
