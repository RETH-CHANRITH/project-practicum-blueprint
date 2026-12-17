"""
backend/scripts/labelling_sheet.py
==================================
100-row real-post accuracy evaluation toolkit for JobMatch Cambodia
(from the advisor's "Next, after this plan: measure and document").

Strict academic evaluation guarantees:
  - Balanced (stratified) sampling across all active `source_platform` values
    and processing statuses (`processed`, `duplicate`, `rejected`) by default.
  - Full-enough `raw_text_preview` (2,000 chars) so salary/deadline at the
    bottom of real Cambodian posts remain readable during human annotation.
  - Strict, format-safe field scoring:
      * Numeric salary comparison (`400` == `400.0` == `$400` == `400 USD`).
      * ISO date normalization (`2026-11-30` == `2026/11/30` == `30/11/2026`).
      * Explicit empty ground truth (`none`, `null`, `n/a`, `-`) strictly
        penalizes hallucinated salaries, deadlines, locations, or companies.
  - Computes Job-vs-NonJob Precision/Recall/F1, Duplicate Precision/Recall/F1
    & Accuracy, per-field exact accuracy, AND per-source accuracy breakdown.

Usage:
    # 1. Export a balanced 100-row sample of raw_scraped_jobs + predictions to CSV
    python scripts/labelling_sheet.py export --limit 100 --out labelling_sheet.csv

    # 2. After manually filling the `gold_*` columns in Excel / Google Sheets, score accuracy:
    python scripts/labelling_sheet.py score --csv labelling_sheet.csv
"""

from __future__ import annotations

import argparse
from collections import defaultdict
import csv
from datetime import datetime
from pathlib import Path
import re
import sys
from typing import Any, Dict, List, Optional, Tuple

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
    # Tip: leave a `gold_*` cell blank to skip scoring that field; write `none`
    # or `-` when the real post truly has NO value (strictly catches hallucinations).
    "gold_is_job",         # yes / no
    "gold_is_duplicate",   # yes / no
    "gold_title",
    "gold_company",
    "gold_location",
    "gold_salary_min",
    "gold_salary_max",
    "gold_deadline",       # YYYY-MM-DD or none
    "notes",
]

SCORED_FIELDS: Tuple[str, ...] = (
    "title",
    "company",
    "location",
    "salary_min",
    "salary_max",
    "deadline",
)

_EMPTY_SENTINELS = {"none", "null", "n/a", "na", "-", "empty"}
_NUMERIC_FIELDS = {"salary_min", "salary_max"}
_DATE_FIELDS = {"deadline"}
_STATUS_ORDER = ("processed", "duplicate", "rejected", "pending", "failed")


def _norm_str(value: Any) -> str:
    return " ".join(str(value or "").strip().lower().split())


def _is_empty_sentinel(value: Any) -> bool:
    return _norm_str(value) in _EMPTY_SENTINELS


def _parse_bool_flag(value: Any) -> Optional[bool]:
    v = _norm_str(value)
    if v in {"1", "true", "yes", "y"}:
        return True
    if v in {"0", "false", "no", "n"}:
        return False
    return None


def _format_preview_text(raw_text: Optional[str], max_chars: int) -> str:
    """Flatten HTML whitespace/blank lines into a clean single-line CSV preview.

    Note: `raw_scraped_jobs.raw_text` in the database is NEVER modified; this
    formatting applies only to the human-readable CSV preview column so Excel,
    Google Sheets, and code editors display exactly 1 line per row.
    """
    lines = [
        re.sub(r"\s+", " ", line).strip()
        for line in (raw_text or "").replace("\r", "\n").splitlines()
    ]
    compact = " | ".join(line for line in lines if line)
    return compact[: max(200, int(max_chars))]


def _format_salary_export(value: Any) -> str:
    if value is None:
        return ""
    num = float(value)
    if num.is_integer():
        return str(int(num))
    return f"{num:.2f}".rstrip("0").rstrip(".")


def _parse_salary_number(value: Any) -> Optional[float]:
    raw = str(value or "").strip()
    if not raw or _is_empty_sentinel(raw):
        return None
    cleaned = re.sub(r"(?i)\b(usd|us\$|khr|riel|/mo|/month|per\s+month|month)\b", "", raw)
    cleaned = cleaned.replace("$", "").replace(",", "").strip()
    try:
        return float(cleaned)
    except ValueError:
        return None


def _norm_date(value: Any) -> str:
    raw = str(value or "").strip()
    if not raw or _is_empty_sentinel(raw):
        return ""
    # Strip ISO/SQL timestamp suffix if present (e.g. "2026-11-30T00:00:00" or "2026-11-30 00:00:00")
    iso_part = raw.split("T", 1)[0].strip()
    if " " in iso_part and ":" in iso_part.split(" ", 1)[1]:
        iso_part = iso_part.split(" ", 1)[0].strip()
    for fmt in ("%Y-%m-%d", "%Y/%m/%d", "%d/%m/%Y", "%d-%m-%Y", "%m/%d/%Y", "%d-%b-%Y", "%d %b %Y", "%b %d, %Y"):
        try:
            return datetime.strptime(iso_part, fmt).date().isoformat()
        except ValueError:
            continue
    return _norm_str(raw)


def _field_values_match(field: str, predicted_raw: Any, gold_raw: Any) -> bool:
    """Strict, format-aware equality check for a single evaluated field."""
    pred_norm = _norm_str(predicted_raw)
    if _is_empty_sentinel(gold_raw):
        return pred_norm == ""

    if field in _NUMERIC_FIELDS:
        pred_num = _parse_salary_number(predicted_raw)
        gold_num = _parse_salary_number(gold_raw)
        if pred_num is not None and gold_num is not None:
            return abs(pred_num - gold_num) <= 1e-2
        return pred_norm == _norm_str(gold_raw)

    if field in _DATE_FIELDS:
        return _norm_date(predicted_raw) == _norm_date(gold_raw)

    return pred_norm == _norm_str(gold_raw)


def _select_stratified_rows(rows: List[RawScrapedJob], limit: int) -> List[RawScrapedJob]:
    """
    Round-robin across `source_platform`, and within each source round-robin
    across processing statuses (`processed`, `duplicate`, `rejected`, ...) so
    every active source and edge-case status is fairly represented.
    """
    if len(rows) <= limit:
        return rows

    by_source_status: Dict[str, Dict[str, List[RawScrapedJob]]] = defaultdict(
        lambda: defaultdict(list)
    )
    for row in rows:
        src = (row.source_platform or "unknown").strip().lower()
        st = (row.processing_status or "unknown").strip().lower()
        by_source_status[src][st].append(row)

    # Flatten each source into a status-interleaved queue (newest-first per bucket)
    source_queues: Dict[str, List[RawScrapedJob]] = {}
    for src in sorted(by_source_status.keys()):
        buckets = by_source_status[src]
        status_keys = [s for s in _STATUS_ORDER if s in buckets] + sorted(
            s for s in buckets if s not in _STATUS_ORDER
        )
        queue: List[RawScrapedJob] = []
        idx = 0
        while True:
            added = False
            for st in status_keys:
                bucket = buckets[st]
                if idx < len(bucket):
                    queue.append(bucket[idx])
                    added = True
            if not added:
                break
            idx += 1
        source_queues[src] = queue

    selected: List[RawScrapedJob] = []
    sources = sorted(source_queues.keys())
    idx = 0
    while len(selected) < limit:
        added = False
        for src in sources:
            q = source_queues[src]
            if idx < len(q):
                selected.append(q[idx])
                added = True
                if len(selected) >= limit:
                    break
        if not added:
            break
        idx += 1
    return selected


def export_labelling_sheet(
    db: Session,
    out_path: Path,
    limit: int = 100,
    *,
    stratified: bool = True,
    preview_chars: int = 2000,
) -> int:
    """Export up to `limit` rows from `raw_scraped_jobs` joined with `job_listings` to CSV."""
    target_limit = max(1, int(limit))
    if stratified:
        all_rows = (
            db.query(RawScrapedJob)
            .order_by(RawScrapedJob.id.desc())
            .all()
        )
        rows = _select_stratified_rows(all_rows, target_limit)
    else:
        rows = (
            db.query(RawScrapedJob)
            .order_by(RawScrapedJob.id.desc())
            .limit(target_limit)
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
                    "raw_text_preview": _format_preview_text(r.raw_text, preview_chars),
                    "predicted_status": r.processing_status,
                    "predicted_is_job": "yes" if is_job else "no",
                    "predicted_is_duplicate": "yes" if is_dup else "no",
                    "predicted_title": (job.title if job else r.raw_title) or "",
                    "predicted_company": (job.company if job else r.raw_company) or "",
                    "predicted_location": (job.location if job else r.raw_location) or "",
                    "predicted_salary_min": _format_salary_export(job.salary_min if job else None),
                    "predicted_salary_max": _format_salary_export(job.salary_max if job else None),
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


def _new_bucket() -> Dict[str, Any]:
    return {
        "labelled_rows": 0,
        "job_tp": 0,
        "job_fp": 0,
        "job_fn": 0,
        "job_tn": 0,
        "dup_tp": 0,
        "dup_fp": 0,
        "dup_fn": 0,
        "dup_tn": 0,
        "fields": {field: {"evaluated": 0, "correct": 0} for field in SCORED_FIELDS},
    }


def _record_row(bucket: Dict[str, Any], row: Dict[str, Any], gold_job: bool) -> None:
    bucket["labelled_rows"] += 1
    pred_job = _parse_bool_flag(row.get("predicted_is_job")) is True

    if pred_job and gold_job:
        bucket["job_tp"] += 1
    elif pred_job and not gold_job:
        bucket["job_fp"] += 1
    elif not pred_job and gold_job:
        bucket["job_fn"] += 1
    else:
        bucket["job_tn"] += 1

    gold_dup = _parse_bool_flag(row.get("gold_is_duplicate"))
    if gold_dup is not None:
        pred_dup = _parse_bool_flag(row.get("predicted_is_duplicate")) is True
        if pred_dup and gold_dup:
            bucket["dup_tp"] += 1
        elif pred_dup and not gold_dup:
            bucket["dup_fp"] += 1
        elif not pred_dup and gold_dup:
            bucket["dup_fn"] += 1
        else:
            bucket["dup_tn"] += 1

    if gold_job:
        for field in SCORED_FIELDS:
            gold_raw = row.get(f"gold_{field}")
            if not _norm_str(gold_raw):
                continue
            bucket["fields"][field]["evaluated"] += 1
            if _field_values_match(field, row.get(f"predicted_{field}"), gold_raw):
                bucket["fields"][field]["correct"] += 1


def _summarize_gate(tp: int, fp: int, fn: int, tn: int) -> Dict[str, Any]:
    total = tp + fp + fn + tn
    precision = tp / (tp + fp) if (tp + fp) else 0.0
    recall = tp / (tp + fn) if (tp + fn) else 0.0
    f1 = (2 * precision * recall / (precision + recall)) if (precision + recall) else 0.0
    accuracy = (tp + tn) / total if total else 0.0
    return {
        "tp": tp,
        "fp": fp,
        "fn": fn,
        "tn": tn,
        "precision": round(precision, 4),
        "recall": round(recall, 4),
        "f1": round(f1, 4),
        "accuracy": round(accuracy, 4),
    }


def _finalize_bucket(bucket: Dict[str, Any]) -> Dict[str, Any]:
    dup_total = bucket["dup_tp"] + bucket["dup_fp"] + bucket["dup_fn"] + bucket["dup_tn"]
    dup_gate = (
        _summarize_gate(bucket["dup_tp"], bucket["dup_fp"], bucket["dup_fn"], bucket["dup_tn"])
        if dup_total
        else None
    )
    field_accuracy = {
        field: (
            round(st["correct"] / st["evaluated"], 4) if st["evaluated"] else None
        )
        for field, st in bucket["fields"].items()
    }
    field_counts = {
        field: {"correct": st["correct"], "evaluated": st["evaluated"]}
        for field, st in bucket["fields"].items()
    }
    return {
        "labelled_rows": bucket["labelled_rows"],
        "job_gate": _summarize_gate(
            bucket["job_tp"], bucket["job_fp"], bucket["job_fn"], bucket["job_tn"]
        ),
        "duplicate_accuracy": dup_gate["accuracy"] if dup_gate else None,
        "duplicate_gate": dup_gate,
        "field_accuracy": field_accuracy,
        "field_counts": field_counts,
    }


def score_labelling_sheet(csv_path: Path) -> Dict[str, Any]:
    """Compute Job-vs-NonJob P/R/F1, Duplicate P/R/F1 & accuracy, per-field accuracy, and per-source breakdown."""
    overall = _new_bucket()
    by_source_buckets: Dict[str, Dict[str, Any]] = defaultdict(_new_bucket)
    total_rows = 0

    with csv_path.open("r", newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        for row in reader:
            total_rows += 1
            gold_job = _parse_bool_flag(row.get("gold_is_job"))
            if gold_job is None:
                continue
            src = _norm_str(row.get("source_platform")) or "unknown"
            _record_row(overall, row, gold_job)
            _record_row(by_source_buckets[src], row, gold_job)

    summary = _finalize_bucket(overall)
    summary["total_rows"] = total_rows
    summary["by_source"] = {
        src: _finalize_bucket(b)
        for src, b in sorted(by_source_buckets.items())
    }
    return summary


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="JobMatch 100-row accuracy labelling toolkit.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_exp = sub.add_parser("export", help="Export sampled raw_scraped_jobs rows to CSV.")
    p_exp.add_argument("--limit", type=int, default=100)
    p_exp.add_argument("--out", type=Path, default=Path("labelling_sheet.csv"))
    p_exp.add_argument(
        "--no-stratify",
        action="store_true",
        help="Disable balanced per-source sampling and export strictly the newest rows.",
    )
    p_exp.add_argument(
        "--preview-chars",
        type=int,
        default=2000,
        help="Max characters of raw_text exported into raw_text_preview (default: 2000).",
    )

    p_score = sub.add_parser("score", help="Score a human-labelled CSV sheet.")
    p_score.add_argument("--csv", type=Path, required=True)

    args = parser.parse_args(argv)
    if args.cmd == "export":
        from app.core.database import SessionLocal

        db = SessionLocal()
        try:
            count = export_labelling_sheet(
                db,
                args.out,
                limit=args.limit,
                stratified=not args.no_stratify,
                preview_chars=args.preview_chars,
            )
            mode = "newest-only" if args.no_stratify else "stratified across sources/statuses"
            print(f"Exported {count} rows ({mode}) to {args.out}")
        finally:
            db.close()
        return 0

    metrics = score_labelling_sheet(args.csv)
    print(f"Labelled rows: {metrics['labelled_rows']} / {metrics['total_rows']}")
    jg = metrics["job_gate"]
    print(
        f"Job vs Non-Job -> Precision: {jg['precision']:.2%}, Recall: {jg['recall']:.2%}, "
        f"F1: {jg['f1']:.2%}, Acc: {jg['accuracy']:.2%} "
        f"(TP={jg['tp']}, FP={jg['fp']}, FN={jg['fn']}, TN={jg['tn']})"
    )
    dg = metrics["duplicate_gate"]
    if dg is not None:
        print(
            f"Duplicate gate -> Accuracy: {dg['accuracy']:.2%}, Precision: {dg['precision']:.2%}, "
            f"Recall: {dg['recall']:.2%}, F1: {dg['f1']:.2%} "
            f"(TP={dg['tp']}, FP={dg['fp']}, FN={dg['fn']}, TN={dg['tn']})"
        )
    print("Per-field exact-match accuracy:")
    for field, acc in metrics["field_accuracy"].items():
        counts = metrics["field_counts"][field]
        if acc is not None:
            print(f"  {field:12s}: {acc:6.2%} ({counts['correct']}/{counts['evaluated']})")
    if metrics["by_source"]:
        print("\nPer-source breakdown:")
        for src, sdata in metrics["by_source"].items():
            sjg = sdata["job_gate"]
            print(
                f"  {src:12s}: n={sdata['labelled_rows']:3d} | "
                f"Job F1={sjg['f1']:6.2%} | "
                f"Title={('%.1f%%' % (sdata['field_accuracy']['title'] * 100)) if sdata['field_accuracy']['title'] is not None else 'n/a'} | "
                f"SalaryMin={('%.1f%%' % (sdata['field_accuracy']['salary_min'] * 100)) if sdata['field_accuracy']['salary_min'] is not None else 'n/a'}"
            )
    return 0


if __name__ == "__main__":
    sys.exit(main())
