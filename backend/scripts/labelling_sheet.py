"""
backend/scripts/labelling_sheet.py
==================================
100-row real-post accuracy evaluation toolkit for JobMatch Cambodia
(from the advisor's "Next, after this plan: measure and document").

Usage:
    # 1. Export a 100-row sample of raw_scraped_jobs + current pipeline predictions to CSV
    python scripts/labelling_sheet.py export --limit 100 --out labelling_sheet.csv

    # 2. After manually filling the `gold_*` columns in Excel / Google Sheets, score accuracy:
    python scripts/labelling_sheet.py score --csv labelling_sheet.csv
"""

from __future__ import annotations

import argparse
import csv
from pathlib import Path
import sys
from typing import Any, Dict, List, Optional

# Ensure `backend/` is importable when invoked as `python scripts/labelling_sheet.py`
_BACKEND_ROOT = Path(__file__).resolve().parents[1]
if str(_BACKEND_ROOT) not in sys.path:
    sys.path.insert(0, str(_BACKEND_ROOT))

from sqlalchemy.orm import Session

from app.models.models import JobListing, RawScrapedJob

CSV_COLUMNS = [
    "raw_id",
    "source_platform",
    "source_url",
    "raw_text_preview",
    "predicted_status",
    "predicted_is_job",
    "predicted_is_duplicate",
    "predicted_title",
    "predicted_company",
    "predicted_location",
    "predicted_salary_min",
    "predicted_salary_max",
    "predicted_deadline",
    "predicted_match_reason",
    "predicted_rejection_reason",
    # Human-annotated ground-truth columns (fill these in Excel / Sheets)
    "gold_is_job",         # yes / no
    "gold_is_duplicate",   # yes / no
    "gold_title",
    "gold_company",
    "gold_location",
    "gold_salary_min",
    "gold_salary_max",
    "gold_deadline",       # YYYY-MM-DD or blank
    "notes",
]


def _norm_str(value: Any) -> str:
    return " ".join(str(value or "").strip().lower().split())


def _parse_bool_flag(value: Any) -> Optional[bool]:
    v = _norm_str(value)
    if v in {"1", "true", "yes", "y"}:
        return True
    if v in {"0", "false", "no", "n"}:
        return False
    return None


def export_labelling_sheet(
    db: Session,
    out_path: Path,
    limit: int = 100,
) -> int:
    """Export up to `limit` rows from `raw_scraped_jobs` joined with `job_listings` to CSV."""
    rows = (
        db.query(RawScrapedJob)
        .order_by(RawScrapedJob.id.desc())
        .limit(max(1, int(limit)))
        .all()
    )
    job_ids = [r.processed_job_id for r in rows if r.processed_job_id is not None]
    jobs_by_id: Dict[int, JobListing] = {}
    if job_ids:
        for job in db.query(JobListing).filter(JobListing.id.in_(job_ids)).all():
            jobs_by_id[job.id] = job

    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("w", newline="", encoding="utf-8-sig") as f:
        writer = csv.DictWriter(f, fieldnames=CSV_COLUMNS)
        writer.writeheader()
        for r in rows:
            job = jobs_by_id.get(r.processed_job_id) if r.processed_job_id else None
            is_job = r.processing_status in ("processed", "duplicate")
            is_dup = r.processing_status == "duplicate"
            writer.writerow(
                {
                    "raw_id": r.id,
                    "source_platform": r.source_platform,
                    "source_url": r.source_url or "",
                    "raw_text_preview": (r.raw_text or "").replace("\r", " ")[:400],
                    "predicted_status": r.processing_status,
                    "predicted_is_job": "yes" if is_job else "no",
                    "predicted_is_duplicate": "yes" if is_dup else "no",
                    "predicted_title": (job.title if job else r.raw_title) or "",
                    "predicted_company": (job.company if job else r.raw_company) or "",
                    "predicted_location": (job.location if job else r.raw_location) or "",
                    "predicted_salary_min": (str(float(job.salary_min)) if job and job.salary_min is not None else ""),
                    "predicted_salary_max": (str(float(job.salary_max)) if job and job.salary_max is not None else ""),
                    "predicted_deadline": (job.deadline.isoformat() if job and job.deadline else ""),
                    "predicted_match_reason": r.match_reason or "",
                    "predicted_rejection_reason": r.rejection_reason or "",
                    "gold_is_job": "",
                    "gold_is_duplicate": "",
                    "gold_title": "",
                    "gold_company": "",
                    "gold_location": "",
                    "gold_salary_min": "",
                    "gold_salary_max": "",
                    "gold_deadline": "",
                    "notes": "",
                }
            )
    return len(rows)


def score_labelling_sheet(csv_path: Path) -> Dict[str, Any]:
    """Compute Job-vs-NonJob Precision/Recall/F1, Duplicate accuracy, and per-field accuracy."""
    tp = fp = fn = tn = 0
    dup_total = dup_correct = 0
    field_stats = {
        field: {"evaluated": 0, "correct": 0}
        for field in ("title", "company", "location", "salary_min", "salary_max", "deadline")
    }
    total_rows = 0
    labelled_rows = 0

    with csv_path.open("r", newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        for row in reader:
            total_rows += 1
            gold_job = _parse_bool_flag(row.get("gold_is_job"))
            if gold_job is None:
                continue
            labelled_rows += 1
            pred_job = _parse_bool_flag(row.get("predicted_is_job")) is True

            if pred_job and gold_job:
                tp += 1
            elif pred_job and not gold_job:
                fp += 1
            elif not pred_job and gold_job:
                fn += 1
            else:
                tn += 1

            gold_dup = _parse_bool_flag(row.get("gold_is_duplicate"))
            if gold_dup is not None:
                dup_total += 1
                pred_dup = _parse_bool_flag(row.get("predicted_is_duplicate")) is True
                if pred_dup == gold_dup:
                    dup_correct += 1

            if gold_job:
                for field in field_stats:
                    gold_val = _norm_str(row.get(f"gold_{field}"))
                    if not gold_val:
                        continue
                    pred_val = _norm_str(row.get(f"predicted_{field}"))
                    field_stats[field]["evaluated"] += 1
                    if pred_val == gold_val:
                        field_stats[field]["correct"] += 1

    precision = tp / (tp + fp) if (tp + fp) else 0.0
    recall = tp / (tp + fn) if (tp + fn) else 0.0
    f1 = (2 * precision * recall / (precision + recall)) if (precision + recall) else 0.0
    dup_acc = dup_correct / dup_total if dup_total else 0.0

    field_accuracy = {
        field: (
            round(st["correct"] / st["evaluated"], 4) if st["evaluated"] else None
        )
        for field, st in field_stats.items()
    }
    return {
        "total_rows": total_rows,
        "labelled_rows": labelled_rows,
        "job_gate": {
            "tp": tp,
            "fp": fp,
            "fn": fn,
            "tn": tn,
            "precision": round(precision, 4),
            "recall": round(recall, 4),
            "f1": round(f1, 4),
        },
        "duplicate_accuracy": round(dup_acc, 4) if dup_total else None,
        "field_accuracy": field_accuracy,
    }


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="JobMatch 100-row accuracy labelling toolkit.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_exp = sub.add_parser("export", help="Export sampled raw_scraped_jobs rows to CSV.")
    p_exp.add_argument("--limit", type=int, default=100)
    p_exp.add_argument("--out", type=Path, default=Path("labelling_sheet.csv"))

    p_score = sub.add_parser("score", help="Score a human-labelled CSV sheet.")
    p_score.add_argument("--csv", type=Path, required=True)

    args = parser.parse_args(argv)
    if args.cmd == "export":
        from app.core.database import SessionLocal

        db = SessionLocal()
        try:
            count = export_labelling_sheet(db, args.out, limit=args.limit)
            print(f"Exported {count} rows to {args.out}")
        finally:
            db.close()
        return 0

    metrics = score_labelling_sheet(args.csv)
    print(f"Labelled rows: {metrics['labelled_rows']} / {metrics['total_rows']}")
    jg = metrics["job_gate"]
    print(
        f"Job vs Non-Job -> Precision: {jg['precision']:.2%}, Recall: {jg['recall']:.2%}, F1: {jg['f1']:.2%} "
        f"(TP={jg['tp']}, FP={jg['fp']}, FN={jg['fn']}, TN={jg['tn']})"
    )
    if metrics["duplicate_accuracy"] is not None:
        print(f"Duplicate detection accuracy: {metrics['duplicate_accuracy']:.2%}")
    for field, acc in metrics["field_accuracy"].items():
        if acc is not None:
            print(f"  Field '{field}' exact-match accuracy: {acc:.2%}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
