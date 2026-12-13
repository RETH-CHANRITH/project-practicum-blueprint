"""
manual_to_import.py
===================
Turn job listings YOU saved by hand (copied from the page, or from your own
LinkedIn data export) into the JSON your admin import endpoint accepts.

No network access, no scraping. It only reformats data you give it.

Usage:
    python manual_to_import.py jobs.csv --source linkedin -o linkedin_import.json
    python manual_to_import.py jobs.csv --source khmer24  -o khmer24_import.json

CSV columns (header row required; only title + description are mandatory):
    title, company, location, posted_at, employment_type, seniority,
    source_url, company_url, company_logo_url, description,
    salary_min, salary_max, salary_currency, salary_period
"""

from __future__ import annotations

import argparse
import csv
import json
import sys

SOURCE_LABELS = {"linkedin": "LinkedIn", "khmer24": "Khmer24"}

TEXT_KEYS = [
    "title", "company", "location", "posted_at", "employment_type", "seniority",
    "source_url", "company_url", "company_logo_url", "salary_currency", "salary_period",
]


def _num(val: str) -> float | None:
    try:
        return float(val.replace(",", "")) if val else None
    except ValueError:
        return None


def to_import_item(source: str, row: dict) -> dict | None:
    r = {k: ((row.get(k) or "").strip() or None) for k in TEXT_KEYS}
    description = (row.get("description") or "").strip()
    if not r["title"] or len(r["title"]) < 3 or not r["source_url"] or len(description) < 20:
        return None

    lo = _num((row.get("salary_min") or "").strip())
    hi = _num((row.get("salary_max") or "").strip())
    salary = None
    if lo is not None or hi is not None:
        salary = {"min": lo, "max": hi, "currency": r["salary_currency"], "negotiable": False}

    return {
        "source": SOURCE_LABELS[source],
        "title": r["title"],
        "company": r["company"],
        "location": r["location"],
        "description": description,
        "posted_at": r["posted_at"],
        "source_url": r["source_url"],
        "application_url": r["source_url"],
        "company_url": r["company_url"],
        "company_logo_url": r["company_logo_url"],
        "job_type": r["employment_type"],
        "salary": salary,
        "salary_period": r["salary_period"] if salary else None,
        "insights": {"job_type": r["employment_type"], "seniority": r["seniority"]},
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("csv_file")
    ap.add_argument("--source", required=True, choices=sorted(SOURCE_LABELS))
    ap.add_argument("-o", "--output", required=True)
    args = ap.parse_args()

    items, skipped = [], 0
    with open(args.csv_file, newline="", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            item = to_import_item(args.source, row)
            if item is None:
                skipped += 1
            else:
                items.append(item)

    with open(args.output, "w", encoding="utf-8") as f:
        json.dump(items, f, ensure_ascii=False, indent=2)

    print(f"wrote {len(items)} records to {args.output} ({skipped} skipped: missing title/description)")
    return 0


if __name__ == "__main__":
    sys.exit(main())