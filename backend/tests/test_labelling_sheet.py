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

    long_raw = (
        "Company: Angkor Tech Solutions\nPosition: Junior Flutter Mobile Developer\n"
        + ("Requirements: Flutter, Dart, Git.\n" * 20)
        + "Salary: $400 - $650 / month\nDeadline: 30-Nov-2026"
    )
    test_db.add_all(
        [
            RawScrapedJob(
                source_platform="telegram",
                source_name="@internshipscambodia",
                external_id="48213",
                source_url="https://t.me/internshipscambodia/48213",
                raw_text=long_raw,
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

    # Simulate human labelling the exported CSV (including Excel-style salary & date formats)
    with csv_file.open("r", newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
        fieldnames = list(rows[0].keys())

    for row in rows:
        if row["predicted_status"] == "processed":
            # Verify clean integer salary export & single-line >400-char preview preserves bottom fields
            assert row["predicted_salary_min"] == "400"
            assert row["predicted_salary_max"] == "650"
            assert "\n" not in row["raw_text_preview"]
            assert "Deadline: 30-Nov-2026" in row["raw_text_preview"]

            row["gold_is_job"] = "yes"
            row["gold_is_duplicate"] = "no"
            row["gold_title"] = "Junior Flutter Mobile Developer"
            row["gold_company"] = "Angkor Tech Solutions"
            row["gold_location"] = "Phnom Penh"
            row["gold_salary_min"] = "$400"       # Excel / human format without .0
            row["gold_salary_max"] = "650.0 USD"  # Float + currency suffix
            row["gold_deadline"] = "30/11/2026"   # Excel DD/MM/YYYY format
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
    assert metrics["field_accuracy"]["salary_min"] == 1.0
    assert metrics["field_accuracy"]["salary_max"] == 1.0
    assert metrics["field_accuracy"]["deadline"] == 1.0
    assert "telegram" in metrics["by_source"]
    assert metrics["by_source"]["telegram"]["labelled_rows"] == 2


def test_strict_none_sentinel_penalizes_hallucinations_and_stratified_sampling(test_db, tmp_path):
    """Verify stratified sampling balances sources/statuses and `none` catches hallucinations."""
    job_real = JobListing(
        title="Backend Python Developer",
        company="Khmer Cloud Co",
        location="Phnom Penh",
        experience_level="mid",
        job_type="full_time",
        work_arrangement="hybrid",
        salary_min=900,  # Hallucinated salary for testing `gold_salary_min = none`
        salary_max=None,
        description="FastAPI & PostgreSQL",
        source="BongThom",
        source_url="https://bongthom.com/job/101",
    )
    test_db.add(job_real)
    test_db.flush()

    raw_rows = []
    # Insert 2 bongthom rows + 1 jobnet duplicate row first (older IDs)
    raw_rows.append(
        RawScrapedJob(
            source_platform="bongthom",
            source_name="BongThom",
            external_id="bt-1",
            raw_text="Backend Python Developer at Khmer Cloud Co (Salary Negotiable)",
            content_hash="strat-bt-1",
            processing_status="processed",
            processed_job_id=job_real.id,
            match_reason="new_vacancy",
        )
    )
    raw_rows.append(
        RawScrapedJob(
            source_platform="jobnet",
            source_name="JobNet",
            external_id="jn-1",
            raw_text="Backend Python Developer at Khmer Cloud Co",
            content_hash="strat-jn-1",
            processing_status="duplicate",
            processed_job_id=job_real.id,
            match_reason="same company and title",
        )
    )
    # Insert 10 newer telegram rows that would drown out bongthom/jobnet without stratification
    for i in range(10):
        raw_rows.append(
            RawScrapedJob(
                source_platform="telegram",
                source_name="@techjobs_kh",
                external_id=f"tg-{i}",
                raw_text=f"Telegram post #{i}",
                content_hash=f"strat-tg-{i}",
                processing_status="rejected" if i % 2 == 0 else "processed",
                processed_job_id=None if i % 2 == 0 else job_real.id,
                rejection_reason="not a job post" if i % 2 == 0 else None,
            )
        )
    test_db.add_all(raw_rows)
    test_db.commit()

    # Export only 4 rows with stratified=True -> MUST include all 3 sources!
    csv_file = tmp_path / "stratified.csv"
    exported = export_labelling_sheet(test_db, csv_file, limit=4, stratified=True)
    assert exported == 4

    with csv_file.open("r", newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
        fieldnames = list(rows[0].keys())

    sources_seen = {r["source_platform"] for r in rows}
    assert sources_seen == {"bongthom", "jobnet", "telegram"}

    # Annotate: mark `gold_salary_min = none` (hallucinated 900 -> WRONG)
    # and `gold_salary_max = none` (truly blank -> CORRECT), plus duplicate TP!
    for r in rows:
        if r["source_platform"] == "bongthom":
            r["gold_is_job"] = "yes"
            r["gold_is_duplicate"] = "no"
            r["gold_salary_min"] = "none"   # predicted 900 != empty -> 0/1
            r["gold_salary_max"] = "none"   # predicted "" == empty -> 1/1
        elif r["source_platform"] == "jobnet":
            r["gold_is_job"] = "yes"
            r["gold_is_duplicate"] = "yes"  # predicted yes -> TP=1
        else:
            r["gold_is_job"] = r["predicted_is_job"]
            r["gold_is_duplicate"] = "no"

    with csv_file.open("w", newline="", encoding="utf-8-sig") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)

    metrics = score_labelling_sheet(csv_file)
    assert metrics["labelled_rows"] == 4
    assert metrics["field_accuracy"]["salary_min"] == 0.0  # hallucination strictly caught!
    assert metrics["field_accuracy"]["salary_max"] == 1.0  # true empty strictly rewarded!
    assert metrics["duplicate_gate"]["tp"] == 1
    assert metrics["duplicate_gate"]["precision"] == 1.0
    assert metrics["duplicate_gate"]["recall"] == 1.0
    assert metrics["duplicate_gate"]["f1"] == 1.0
    assert set(metrics["by_source"].keys()) == {"bongthom", "jobnet", "telegram"}
