"""
backend/scripts/run_csv_eval_report.py
======================================
Runs a CSV evaluation dataset through the JobMatch Cambodia hybrid Stage 2
pipeline (Quality Gate -> Cleaner -> Normalizer -> Hybrid Classifier Rules+MiniLM)
and exports an Excel-friendly report with:
  - Run metadata (UTC timestamp, git SHA, Python version, platform, dataset path)
  - Separate scores for `synthetic_regression` vs `adversarial_edge_case` (or held-out human data)
  - Per-field accuracy (rejection, title, company, location, category, salary, work_mode, job_type)
  - Category confusion pairs & exact error analysis for every failing row

Usage:
    cd backend && tests/venv/bin/python scripts/run_csv_eval_report.py
    cd backend && tests/venv/bin/python scripts/run_csv_eval_report.py tests/data/held_out_human_labeling_template.csv
"""

import csv
import platform
import subprocess
import sys
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from app.services.job_classifier import (  # noqa: E402
    classify_job,
    normalize_job_type,
    normalize_work_arrangement,
)
from app.services.job_cleaner import (  # noqa: E402
    clean_company_name,
    clean_job_title,
    is_non_job_post,
)
from app.pipeline.tools.text_rules import _normalize_location, _parse_salary_from_text  # noqa: E402

DEFAULT_INPUT = ROOT / "tests" / "data" / "jobmatch_eval_dataset.csv"
DEFAULT_OUTPUT = ROOT / "tests" / "data" / "jobmatch_eval_results.csv"


def _git_sha() -> str:
    try:
        return subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], cwd=str(ROOT), text=True).strip()
    except Exception:
        return "unknown"


def main() -> int:
    input_csv = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_INPUT
    output_csv = DEFAULT_OUTPUT

    executed_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    git_sha = _git_sha()
    py_ver = platform.python_version()

    with input_csv.open("r", encoding="utf-8-sig", newline="") as f:
        rows = list(csv.DictReader(f))

    # Skip unlabeled rows (e.g. partially labeled held-out template)
    labeled_rows = [r for r in rows if (r.get("expected_is_rejected") or "").strip() != ""]
    if not labeled_rows:
        print(f"No labeled rows found in {input_csv}. Fill expected_* columns first.")
        return 1

    results = []
    split_stats = defaultdict(lambda: [0, 0])
    field_stats = defaultdict(lambda: [0, 0])
    confusion = Counter()
    errors = []

    for row in labeled_rows:
        case_id = row.get("case_id") or f"RAW-{row.get('raw_job_id', '?')}"
        dataset_type = row.get("dataset_type") or "held_out_human"
        raw_desc = row.get("raw_description") or row.get("raw_text_snippet") or ""

        clean_title = clean_job_title(row["raw_title"])
        clean_co = clean_company_name(row["raw_company"])
        pred_rej, rej_reason = is_non_job_post(
            clean_title, clean_co, raw_desc, raw_title=row["raw_title"]
        )
        exp_rej = row["expected_is_rejected"].strip().lower() == "true"

        pred_loc = _normalize_location(row["raw_location"])
        cls = classify_job(title=clean_title, description=raw_desc, company=clean_co)
        pred_cat = cls["job_category"]
        cls_src = cls.get("classification_source", "rule")
        s_min, s_max, s_curr, s_period, _ = _parse_salary_from_text(f"{row['raw_salary']}\n{raw_desc}")
        pred_mode = normalize_work_arrangement(title=clean_title, text=raw_desc)
        pred_type = normalize_job_type(title=clean_title, text=raw_desc)

        field_stats["rejection"][1] += 1
        rej_ok = pred_rej is exp_rej
        if rej_ok:
            field_stats["rejection"][0] += 1

        mismatches = []
        if not rej_ok:
            mismatches.append(f"rejected({pred_rej}!=exp:{exp_rej})")

        if not exp_rej:
            exp_min = float(row["expected_salary_min"]) if row["expected_salary_min"].strip() else None
            exp_max = float(row["expected_salary_max"]) if row["expected_salary_max"].strip() else None

            checks = {
                "clean_title": (clean_title == row["expected_clean_title"], f"title({clean_title!r}!={row['expected_clean_title']!r})"),
                "clean_company": (clean_co == row["expected_clean_company"], f"company({clean_co!r}!={row['expected_clean_company']!r})"),
                "location": (pred_loc == row["expected_location"], f"loc({pred_loc!r}!={row['expected_location']!r})"),
                "category": (pred_cat == row["expected_category"], f"cat({pred_cat!r}!={row['expected_category']!r})"),
                "salary": (
                    s_min == exp_min and s_max == exp_max and s_curr == row["expected_currency"] and s_period == row["expected_period"],
                    f"sal({s_min}-{s_max} {s_curr}/{s_period}!={exp_min}-{exp_max} {row['expected_currency']}/{row['expected_period']})",
                ),
                "work_arrangement": (pred_mode == row["expected_work_arrangement"], f"mode({pred_mode}!={row['expected_work_arrangement']})"),
                "job_type": (pred_type == row["expected_job_type"], f"type({pred_type}!={row['expected_job_type']})"),
            }
            for fname, (ok, msg) in checks.items():
                field_stats[fname][1] += 1
                if ok:
                    field_stats[fname][0] += 1
                else:
                    mismatches.append(msg)

            if pred_cat != row["expected_category"]:
                confusion[(row["expected_category"], pred_cat)] += 1

        passed = len(mismatches) == 0
        split_stats[dataset_type][1] += 1
        if passed:
            split_stats[dataset_type][0] += 1
        else:
            errors.append((case_id, dataset_type, "; ".join(mismatches)))

        results.append({
            "executed_at_utc": executed_at,
            "git_sha": git_sha,
            "python_version": py_ver,
            "case_id": case_id,
            "dataset_type": dataset_type,
            "language": row.get("language", ""),
            "status": "PASS" if passed else "FAIL",
            "classification_source": cls_src,
            "expected_category": "REJECTED" if exp_rej else row["expected_category"],
            "predicted_category": f"REJECTED ({rej_reason})" if pred_rej else pred_cat,
            "expected_location": row["expected_location"],
            "predicted_location": pred_loc,
            "expected_clean_title": row["expected_clean_title"],
            "predicted_clean_title": clean_title,
            "expected_clean_company": row["expected_clean_company"],
            "predicted_clean_company": clean_co,
            "expected_salary": f"{row['expected_salary_min']}-{row['expected_salary_max']} {row['expected_currency']}/{row['expected_period']}",
            "predicted_salary": f"{s_min}-{s_max} {s_curr}/{s_period}",
            "expected_work_arrangement": row["expected_work_arrangement"],
            "predicted_work_arrangement": pred_mode,
            "expected_job_type": row["expected_job_type"],
            "predicted_job_type": pred_type,
            "error_details": "; ".join(mismatches),
        })

    with output_csv.open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(results[0].keys()))
        writer.writeheader()
        writer.writerows(results)

    print(f"Run Metadata: executed_at={executed_at} | git_sha={git_sha} | python={py_ver} | dataset={input_csv.name}")
    print(f"Report CSV:   {output_csv}")
    print("\nAccuracy by Dataset Split:")
    for split, (p, t) in sorted(split_stats.items()):
        print(f"  - {split:24s}: {p}/{t} ({(p / t) * 100:.2f}%)")

    print("\nPer-Field Accuracy (All Labeled Rows):")
    for fname, (p, t) in sorted(field_stats.items()):
        print(f"  - {fname:20s}: {p}/{t} ({(p / t) * 100:.2f}%)")

    if confusion:
        print("\nCategory Confusion Pairs (Expected -> Predicted):")
        for (exp_c, pred_c), cnt in confusion.most_common():
            print(f"  - {exp_c} -> {pred_c}: {cnt}")

    if errors:
        print(f"\nError Analysis ({len(errors)} failing rows):")
        for cid, split, detail in errors:
            print(f"  - [{split}] {cid}: {detail}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
