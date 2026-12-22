"""
Unit & pipeline integration tests for Stage 3c (`app/pipeline/validate.py`).

Verifies that ONLY complete, actionable, real jobs enter `job_listings`, while
incomplete teasers, generic CTAs, fragment titles, and posts missing descriptions,
requirements, or application channels are cleanly rejected on `raw_scraped_jobs`.
"""

from __future__ import annotations

from pathlib import Path
from unittest.mock import patch

import pytest

from app.core.config import Settings
from app.models.models import JobListing, RawScrapedJob
from app.pipeline.parsed_post import NotAJob
from app.pipeline.run import process_pending
from app.pipeline.sources import telegram
from app.pipeline.validate import validate_job_values


def _valid_frontend_values() -> dict:
    return {
        "title": "Frontend Developer (React / Flutter)",
        "company": "Phnom Penh FinTech Co., Ltd",
        "location": "Phnom Penh",
        "normalized_location": "Phnom Penh, Cambodia",
        "job_type": "full_time",
        "job_category": "Software Engineering",
        "experience_level": "mid",
        "salary_min": 800.0,
        "salary_max": 1200.0,
        "description": (
            "Responsibilities: Build responsive web and mobile UI components with React and Flutter. "
            "Requirements: 2+ years experience in TypeScript, REST APIs, and Git. "
            "Working hours: Monday to Friday, Phnom Penh."
        ),
        "application_url": "https://example.com/jobs/frontend-dev",
        "source_url": "https://example.com/jobs/frontend-dev",
        "apply_email": "hr@fintech.com.kh",
        "apply_phone": None,
        "apply_telegram": None,
        "skill_ids": [1, 2],
    }


def test_complete_frontend_developer_job_passes():
    values = _valid_frontend_values()
    assert validate_job_values(values) is values


def test_complete_khmer_job_passes():
    values = _valid_frontend_values()
    values["title"] = "អ្នកអភិវឌ្ឍន៍កម្មវិធី Frontend"
    values["description"] = (
        "ក្រុមហ៊ុនកំពុងជ្រើសរើសបុគ្គលិកផ្នែក Frontend Developer ប្រាក់ខែ $600 - $900 "
        "តម្រូវការ៖ មានបទពិសោធន៍១ឆ្នាំឡើងទៅ ទីតាំងភ្នំពេញ ម៉ោងធ្វើការ ច័ន្ទ-សុក្រ។"
    )
    values["application_url"] = None
    values["source_url"] = None
    values["apply_email"] = None
    values["apply_telegram"] = "@hr_cambodia"
    assert validate_job_values(values) is values


@pytest.mark.parametrize(
    "bad_title",
    [
        "",
        "HR",
        "Untitled Vacancy",
        "Apply Now!",
        "ចុចទីនេះ",
        "ដាក់ពាក្យឥឡូវនេះ!",
        "And Passionate",
        "And Talented Individuals",
        "Creative and Passionate Talents",
        "RS LOGISTICS CAMBODIA CO., LTD is urgently hiring",
        "Call For Proposals Project Activities Audit",
        "Svay Rieng University Career Center (SRU Career Fair)",
        "រៀបចំប្រវត្តិរូប JobNet របស់អ្នក ដើម្បីទទួលបានការងារ",
        "https://example.com/job/123",
    ],
)
def test_invalid_or_teaser_titles_are_rejected(bad_title):
    values = _valid_frontend_values()
    values["title"] = bad_title
    with pytest.raises(NotAJob) as exc_info:
        validate_job_values(values)
    assert exc_info.value.reason == "incomplete:invalid_title"


def test_short_teaser_description_is_rejected():
    values = _valid_frontend_values()
    values["description"] = "Hiring Frontend Dev now!"
    with pytest.raises(NotAJob) as exc_info:
        validate_job_values(values)
    assert exc_info.value.reason == "incomplete:description_too_short"


def test_description_without_job_substance_is_rejected():
    values = _valid_frontend_values()
    values["skill_ids"] = []
    values["description"] = (
        "Hello everyone please check our latest photo album from the weekend picnic "
        "and remember to share this post with all your friends today!"
    )
    with pytest.raises(NotAJob) as exc_info:
        validate_job_values(values)
    assert exc_info.value.reason == "incomplete:missing_job_details"


@pytest.mark.parametrize(
    ("title", "description"),
    [
        (
            "Frontend Developer",
            "We are hiring a Frontend Developer in Phnom Penh. Apply now via Telegram, "
            "contact us today for more information about this great opportunity.",
        ),
        (
            "Business Development Manager",
            "Company: ABC Co. Location: Phnom Penh, Cambodia. Position: Business Development Manager. "
            "Please send CV to apply for this position now.",
        ),
        (
            "ជ្រើសរើសបុគ្គលិក",
            "ក្រុមហ៊ុនយើងខ្ញុំកំពុងជ្រើសរើសបុគ្គលិកថ្មីជាច្រើននាក់ "
            "សូមទំនាក់ទំនងមកកាន់លេខទូរស័ព្ទដើម្បីដាក់ពាក្យ ឥឡូវនេះ",
        ),
    ],
)
def test_weak_teaser_posts_without_real_substance_are_rejected(title, description):
    values = _valid_frontend_values()
    values["title"] = title
    values["description"] = description
    values["skill_ids"] = []
    with pytest.raises(NotAJob) as exc_info:
        validate_job_values(values)
    assert exc_info.value.reason == "incomplete:missing_job_details"


def test_default_metadata_only_is_rejected():
    values = _valid_frontend_values()
    values["skill_ids"] = []
    values["location"] = ""
    values["normalized_location"] = ""
    values["company"] = "Cambodia Hiring Organization"
    values["salary_min"] = None
    values["salary_max"] = None
    values["job_category"] = ""
    values["job_type"] = "full_time"
    values["experience_level"] = "entry"
    with pytest.raises(NotAJob) as exc_info:
        validate_job_values(values)
    assert exc_info.value.reason == "incomplete:insufficient_metadata"


def test_job_without_any_apply_channel_is_rejected():
    values = _valid_frontend_values()
    values["application_url"] = None
    values["source_url"] = None
    values["apply_email"] = None
    values["apply_phone"] = None
    values["apply_telegram"] = None
    with pytest.raises(NotAJob) as exc_info:
        validate_job_values(values)
    assert exc_info.value.reason == "incomplete:no_apply_channel"


def test_dynamic_config_can_tune_or_disable_quality_gate():
    values = _valid_frontend_values()
    values["description"] = "Hiring Frontend Developer in Phnom Penh. Requirements: React and CSS."

    # Tighter dynamic threshold rejects a 69-char description
    strict_cfg = Settings(_env_file=None, JOB_QUALITY_GATE_ENABLED=True, JOB_MIN_DESCRIPTION_CHARS=120)
    with patch("app.pipeline.validate.settings", strict_cfg):
        with pytest.raises(NotAJob) as exc_info:
            validate_job_values(values)
        assert exc_info.value.reason == "incomplete:description_too_short"

    # Disabling via env bypasses the gate cleanly
    off_cfg = Settings(_env_file=None, JOB_QUALITY_GATE_ENABLED=False)
    with patch("app.pipeline.validate.settings", off_cfg):
        assert validate_job_values(values) is values


def test_process_pending_rejects_incomplete_job_without_inserting(test_db):
    raw = RawScrapedJob(
        source_platform="telegram",
        source_name="@cmsmcareers",
        external_id="999001",
        source_url="https://t.me/cmsmcareers/999001",
        raw_text="And Passionate\nWe are hiring! Click link to apply.",
        raw_payload={"format": "text", "channel": "@cmsmcareers"},
        content_hash="hash-incomplete-999001",
        processing_status="pending",
    )
    test_db.add(raw)
    test_db.commit()

    summary = process_pending(test_db, [telegram], limit=10)
    assert summary["processed"] == 0
    assert summary["rejected"] == 1
    assert test_db.query(JobListing).count() == 0

    test_db.refresh(raw)
    assert raw.processing_status == "rejected"
    assert raw.rejection_reason is not None


def test_validate_module_remains_source_agnostic():
    src = (Path(__file__).resolve().parents[1] / "app" / "pipeline" / "validate.py").read_text(encoding="utf-8").lower()
    src_no_contact_col = src.replace("apply_telegram", "")
    for forbidden in ("telegram", "bongthom", "jobnet", "khmer24", "linkedin", "cambojob", "camhr", "jobify", "reliefweb"):
        assert forbidden not in src_no_contact_col
