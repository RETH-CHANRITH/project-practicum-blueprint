"""
Offline unit & pipeline tests for the Monid LinkedIn Gateway client
(`backend/app/services/monid_linkedin_client.py`) and Stage 1/2/3 integration.
"""

from __future__ import annotations

import importlib
from unittest.mock import MagicMock, patch

import pytest

from app.core.config import settings
from app.pipeline.normalize import normalize
from app.pipeline.parsed_post import NotAJob
from app.pipeline.sources import linkedin
from app.pipeline.validate import validate_job_values
from app.services.monid_linkedin_client import (
    fetch_monid_linkedin_jobs,
    is_ai_training_gig_spam,
    is_valid_cambodia_linkedin_location,
    normalize_monid_linkedin_row,
)

linkedin_fetch_mod = importlib.import_module("app.pipeline.sources.linkedin.fetch")


@pytest.mark.parametrize(
    ("loc", "expected"),
    [
        ("Phnom Penh, Phnom Penh, Cambodia", True),
        ("Siem Reap, Cambodia", True),
        ("Battambang, Battambang, Cambodia", True),
        ("Cambodia", True),
        ("Kandal, Cambodia", True),
        ("Remote", True),
        ("Ou, Kampong Speu, Cambodia", False),  # LinkedIn village mis-geocode
        ("Phum Thmei, Kandal", False),          # Village prefix
        ("Paris, Île-de-France, France", False),
        ("", False),
    ],
)
def test_cambodia_linkedin_location_filter(loc, expected):
    assert is_valid_cambodia_linkedin_location(loc) is expected


@pytest.mark.parametrize(
    ("title", "company", "expected"),
    [
        ("Python Developer", "SME Careers", True),
        ("Software Engineer", "Volga Partners", True),
        ("Khmer AI Data Training Specialist", "Some Agency", True),
        ("AI Performance Evaluator", "Global AI", True),
        ("Computer-Use Trainer", "Scale Ops", True),
        ("Senior Backend Engineer", "Prudential (Cambodia) Life Assurance", False),
        ("Intern, Product Support", "Grab", False),
        ("Flutter Mobile Developer", "ABA Bank", False),
    ],
)
def test_ai_training_gig_spam_filter(title, company, expected):
    assert is_ai_training_gig_spam(title, company) is expected


def test_monid_fetch_handles_dedup_village_filter_gig_spam_and_page2_503(monkeypatch):
    monkeypatch.setattr(settings, "MONID_ENABLED", True)
    monkeypatch.setattr(settings, "MONID_API_KEY", "monid_test_secret_12345")

    page1_payload = {
        "status": "COMPLETED",
        "cost": {"value": 0.00013, "currency": "USD"},
        "providerResponse": {"httpStatus": 200},
        "output": {
            "rows": [
                {
                    "job_id": "44001",
                    "title": "Supervisor, Data & Reporting",
                    "company": "Prudential (Cambodia) Life Assurance",
                    "location": "Phnom Penh, Phnom Penh, Cambodia",
                    "posted_on": "2026-12-19",
                    "employment_type": "Full-time",
                    "seniority": "Mid-Senior level",
                    "url": "https://kh.linkedin.com/jobs/view/44001",
                    "description": (
                        "Responsibilities: Collect, analyze, and interpret large data sets and build BI dashboards. "
                        "Requirements: 3+ years experience in SQL, Python, and data modeling. Full-time in Phnom Penh."
                    ),
                },
                # Older duplicate of same title + company -> should be deduplicated out
                {
                    "job_id": "44002",
                    "title": "Supervisor, Data & Reporting",
                    "company": "Prudential (Cambodia) Life Assurance",
                    "location": "Phnom Penh, Phnom Penh, Cambodia",
                    "posted_on": "2026-12-10",
                    "url": "https://kh.linkedin.com/jobs/view/44002",
                    "description": "Older repost of the same Prudential vacancy.",
                },
                # Mis-geocoded foreign village -> filtered
                {
                    "job_id": "44003",
                    "title": "Software Engineer",
                    "company": "Foreign Corp",
                    "location": "Ou, Kampong Speu, Cambodia",
                    "posted_on": "2026-12-19",
                    "url": "https://kh.linkedin.com/jobs/view/44003",
                    "description": "French job mis-geocoded to a village.",
                },
                # AI-training gig spam -> filtered
                {
                    "job_id": "44004",
                    "title": "Python Developer",
                    "company": "SME Careers",
                    "location": "Phnom Penh, Cambodia",
                    "posted_on": "2026-12-19",
                    "url": "https://kh.linkedin.com/jobs/view/44004",
                    "description": "Train AI models on Python tasks.",
                },
            ]
        },
    }
    page2_503_payload = {
        "status": "FAILED",
        "cost": {"value": 0.0, "currency": "USD"},
        "providerResponse": {"httpStatus": 503},
    }

    resp1 = MagicMock(status_code=200)
    resp1.json.return_value = page1_payload
    resp2 = MagicMock(status_code=200)
    resp2.json.return_value = page2_503_payload

    with patch("app.services.monid_linkedin_client.requests.post", side_effect=[resp1, resp2]) as mock_post:
        res = fetch_monid_linkedin_jobs(queries=["data"], max_pages=2, page_size=4)

    assert res.ok is True
    assert res.source_mode == "monid_crawl4ai"
    assert len(res.jobs) == 1
    assert res.jobs[0]["job_id"] == "44001"
    assert res.filtered_non_cambodia == 2
    assert mock_post.call_count == 2


def test_monid_linkedin_end_to_end_pipeline_parse_normalize_validate(monkeypatch):
    monkeypatch.setattr(settings, "MONID_ENABLED", True)
    monkeypatch.setattr(settings, "MONID_API_KEY", "monid_test_secret_12345")

    sample_row = {
        "job_id": "4475773018",
        "title": "Senior Software Engineer (Flutter & Python)",
        "company": "KB PRASAC Bank",
        "location": "Phnom Penh, Phnom Penh, Cambodia",
        "posted_on": "2026-12-19",
        "employment_type": "Full-time",
        "seniority": "Mid-Senior level",
        "url": "https://kh.linkedin.com/jobs/view/4475773018",
        "description": (
            "Responsibilities: Build and maintain mobile banking APIs and Flutter screens. "
            "Requirements: Bachelor's degree in Computer Science, 3+ years experience with Python, Flutter, SQL, and Git. "
            "Full-time on-site role in Phnom Penh."
        ),
    }
    norm_rec = normalize_monid_linkedin_row(sample_row)
    assert norm_rec is not None

    fake_res = MagicMock(ok=True, jobs=[norm_rec], status="success", error=None)
    with patch.object(linkedin_fetch_mod, "fetch_monid_linkedin_jobs", return_value=fake_res):
        raw_rows = list(linkedin.fetch(keywords="software engineer"))

    assert len(raw_rows) == 1
    parsed = linkedin.parse(raw_rows[0])
    values = normalize(parsed, raw_rows[0])
    assert validate_job_values(values) is values
    assert values["company"] == "KB PRASAC Bank"
    assert values["salary_min"] is None
    assert "Phnom Penh" in values["location"]


def test_linkedin_parse_rejects_gig_spam_even_on_rerun():
    from app.models.models import RawScrapedJob

    raw = RawScrapedJob(
        source_platform="linkedin",
        source_name="LinkedIn",
        external_id="spam1",
        source_url="https://kh.linkedin.com/jobs/view/spam1",
        raw_text="Join our freelance AI data training annotator pool for Khmer and Python tasks.",
        raw_payload={
            "format": "json",
            "record": {
                "title": "AI Data Training Annotator",
                "company": "Innodata India Private Limited",
                "location": "Phnom Penh, Cambodia",
                "source_provider": "monid_crawl4ai",
            },
        },
        content_hash="hash_spam1",
    )
    with pytest.raises(NotAJob) as exc:
        linkedin.parse(raw)
    assert exc.value.reason == "ai_training_gig_spam"


@pytest.mark.parametrize(
    "job_id,title,company,location",
    [
        ("4479001068", "Inspector Team Leader (Phnom Penh, Cambodia)", "QIMA", "Phnom Penh, Phnom Penh, Cambodia"),
        ("4479001065", "QA Intern", "The HEINEKEN Company", "Phnom Penh, Phnom Penh, Cambodia"),
        ("4479001072", "Channel Activation Executive", "Zuellig Pharma", "Cambodia"),
    ],
)
def test_monid_linkedin_summary_card_without_full_description_passes_quality_gate(
    job_id, title, company, location
):
    """Verified LinkedIn cards returning only title/company/location/url pass Stage 3c with honest NULLs."""
    linkedin_fetch_mod = importlib.import_module("app.pipeline.sources.linkedin.fetch")
    row = {
        "job_id": job_id,
        "title": title,
        "company": company,
        "location": location,
        "url": f"https://kh.linkedin.com/jobs/view/{job_id}",
        "description": "",
    }
    norm_rec = normalize_monid_linkedin_row(row)
    assert norm_rec is not None

    fake_res = MagicMock(ok=True, jobs=[norm_rec], status="success", error=None)
    with (
        patch.object(linkedin_fetch_mod, "is_monid_linkedin_configured", return_value=True),
        patch.object(linkedin_fetch_mod, "fetch_monid_linkedin_jobs", return_value=fake_res),
    ):
        raw_rows = list(linkedin.fetch(keywords="QA"))

    assert len(raw_rows) == 1
    parsed = linkedin.parse(raw_rows[0])
    values = normalize(parsed, raw_rows[0])
    assert validate_job_values(values) is values
    assert values["company"] == company
    assert values["salary_min"] is None
