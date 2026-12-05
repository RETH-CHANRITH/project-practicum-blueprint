"""
backend/tests/test_csv_data_driven.py
=====================================
CSV Data-Driven Synthetic Regression Suite for JobMatch Cambodia.

Loads the 100 synthetic regression cases (`dataset_type == "synthetic_regression"`)
from `backend/tests/data/jobmatch_eval_dataset.csv` and verifies schema provenance
columns (`dataset_type`, `labeled_by`, `labeled_at`).

NOTE: Adversarial stress cases (`dataset_type == "adversarial_edge_case"`) and
real human-labeled held-out data (`held_out_human_labeling_template.csv`) are
evaluated separately via `backend/scripts/run_csv_eval_report.py` so real-world
error rates are reported honestly without circularity.
"""

import csv
from pathlib import Path
from typing import Dict, List

import pytest

from app.services.job_classifier import (
    normalize_job_type,
    normalize_work_arrangement,
    rule_based_classify,
)
from app.services.job_cleaner import (
    clean_company_name,
    clean_job_title,
    is_non_job_post,
)
from app.pipeline.tools.text_rules import _normalize_location, _parse_salary_from_text

CSV_DATASET_PATH = Path(__file__).parent / "data" / "jobmatch_eval_dataset.csv"

REQUIRED_COLUMNS = [
    "case_id",
    "dataset_type",
    "language",
    "raw_title",
    "raw_company",
    "raw_location",
    "raw_salary",
    "raw_description",
    "expected_is_rejected",
    "expected_clean_title",
    "expected_clean_company",
    "expected_location",
    "expected_category",
    "expected_salary_min",
    "expected_salary_max",
    "expected_currency",
    "expected_period",
    "expected_work_arrangement",
    "expected_job_type",
    "labeled_by",
    "labeled_at",
]


def _load_all_csv_cases() -> List[Dict[str, str]]:
    with CSV_DATASET_PATH.open("r", encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


_ALL_ROWS = _load_all_csv_cases()
_REGRESSION_ROWS = [r for r in _ALL_ROWS if r.get("dataset_type") == "synthetic_regression"]


def test_csv_dataset_schema_provenance_and_balance():
    """Verify CSV dataset has required provenance columns, unique case_ids, and balanced Khmer + English rows."""
    assert CSV_DATASET_PATH.exists()
    with CSV_DATASET_PATH.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        assert reader.fieldnames == REQUIRED_COLUMNS

    assert len(_REGRESSION_ROWS) == 100
    ids = [r["case_id"] for r in _ALL_ROWS]
    assert len(ids) == len(set(ids)), "Duplicate case_id found in CSV dataset"
    assert all(r["labeled_by"].strip() != "" and r["labeled_at"].strip() != "" for r in _ALL_ROWS)

    kh_count = sum(1 for r in _REGRESSION_ROWS if r["language"] == "khmer")
    en_count = sum(1 for r in _REGRESSION_ROWS if r["language"] == "english")
    assert kh_count == 50
    assert en_count == 50


@pytest.mark.parametrize(
    "row",
    _REGRESSION_ROWS,
    ids=[f"{r['case_id']}_{r['language']}" for r in _REGRESSION_ROWS],
)
def test_csv_synthetic_regression_case(row: Dict[str, str]):
    """Run every synthetic regression CSV row through Stage 2 Quality Gate, Cleaning, Normalization & Classification."""
    raw_title = row["raw_title"]
    raw_company = row["raw_company"]
    raw_location = row["raw_location"]
    raw_salary = row["raw_salary"]
    raw_desc = row["raw_description"]

    clean_title = clean_job_title(raw_title)
    clean_co = clean_company_name(raw_company)

    expected_rejected = row["expected_is_rejected"].strip().lower() == "true"
    is_rejected, _ = is_non_job_post(clean_title, clean_co, raw_desc, raw_title=raw_title)
    assert is_rejected is expected_rejected, f"{row['case_id']}: rejection mismatch"

    if expected_rejected:
        return

    assert clean_title == row["expected_clean_title"], f"{row['case_id']}: title mismatch"
    assert clean_co == row["expected_clean_company"], f"{row['case_id']}: company mismatch"
    assert _normalize_location(raw_location) == row["expected_location"], f"{row['case_id']}: location mismatch"

    cls = rule_based_classify(title=clean_title, description=raw_desc, company=clean_co)
    assert cls["job_category"] == row["expected_category"], f"{row['case_id']}: category mismatch"

    s_min, s_max, s_curr, s_period, _ = _parse_salary_from_text(f"{raw_salary}\n{raw_desc}")
    exp_min = float(row["expected_salary_min"]) if row["expected_salary_min"].strip() else None
    exp_max = float(row["expected_salary_max"]) if row["expected_salary_max"].strip() else None
    assert s_min == exp_min, f"{row['case_id']}: salary_min mismatch"
    assert s_max == exp_max, f"{row['case_id']}: salary_max mismatch"
    assert s_curr == row["expected_currency"], f"{row['case_id']}: currency mismatch"
    assert s_period == row["expected_period"], f"{row['case_id']}: period mismatch"

    assert normalize_work_arrangement(title=clean_title, text=raw_desc) == row["expected_work_arrangement"]
    assert normalize_job_type(title=clean_title, text=raw_desc) == row["expected_job_type"]
