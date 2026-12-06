"""
backend/tests/test_labelling_sheet.py
=====================================
Offline unit tests for the 100-row real-post accuracy labelling toolkit
(`backend/scripts/labelling_sheet.py`).
"""

from __future__ import annotations

import csv
from datetime import date

from app.models.models import JobListing, RawScrapedJob
from scripts.labelling_sheet import export_labelling_sheet, score_labelling_sheet


def test_export_and_score_labelling_sheet(test_db, tmp_path):
    job = JobListing(
        title="Junior Flutter Mobile Developer",
        company="Angkor Tech Solutions",
        location="Phnom Penh",
        experience_level="junior",
        job_type="full_time",
        work_arrangement="on-site",
        salary_min=400,
        salary_max=650,
        description="Flutter and Dart role",
        source="Telegram",
        source_url="https://t.me/internshipscambodia/48213",
        posted_at=date(2026, 11, 12),
        deadline=date(2026, 11, 30),
    )
    test_db.add(job)
    test_db.flush()

    test_db.add_all(
        [
            RawScrapedJob(
                source_platform="telegram",
                source_name="@internshipscambodia",
                external_id="48213",
                source_url="https://t.me/internshipscambodia/48213",
                raw_text="Company: Angkor Tech Solutions\nPosition: Junior Flutter Mobile Developer",
                content_hash="eval-hash-1",
                processing_status="processed",
                processed_job_id=job.id,
                match_reason="new_vacancy",
            ),
            RawScrapedJob(
                source_platform="telegram",
                source_name="@internshipscambodia",
                external_id="48214",
                source_url="https://t.me/internshipscambodia/48214",
                raw_text="[image only]",
                content_hash="eval-hash-2",
                processing_status="rejected",
                rejection_reason="image only",
            ),
        ]
    )
    test_db.commit()

    csv_file = tmp_path / "sheet.csv"
    exported = export_labelling_sheet(test_db, csv_file, limit=100)
    assert exported == 2

    # Simulate human labelling the exported CSV
    with csv_file.open("r", newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
        fieldnames = list(rows[0].keys())

    for row in rows:
        if row["predicted_status"] == "processed":
            row["gold_is_job"] = "yes"
            row["gold_is_duplicate"] = "no"
            row["gold_title"] = "Junior Flutter Mobile Developer"
            row["gold_company"] = "Angkor Tech Solutions"
            row["gold_location"] = "Phnom Penh"
            row["gold_salary_min"] = "400.0"
            row["gold_salary_max"] = "650.0"
            row["gold_deadline"] = "2026-11-30"
        else:
            row["gold_is_job"] = "no"
            row["gold_is_duplicate"] = "no"

    with csv_file.open("w", newline="", encoding="utf-8-sig") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)

    metrics = score_labelling_sheet(csv_file)
    assert metrics["total_rows"] == 2
    assert metrics["labelled_rows"] == 2
    assert metrics["job_gate"]["precision"] == 1.0
    assert metrics["job_gate"]["recall"] == 1.0
    assert metrics["job_gate"]["f1"] == 1.0
    assert metrics["duplicate_accuracy"] == 1.0
    assert metrics["field_accuracy"]["title"] == 1.0
    assert metrics["field_accuracy"]["deadline"] == 1.0
