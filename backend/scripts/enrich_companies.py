"""
backend/scripts/enrich_companies.py
Thin CLI around app.services.company_enricher.

Usage:
    cd backend && tests/venv/bin/python scripts/enrich_companies.py [--no-gemini]
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.core.database import SessionLocal
from app.services.company_enricher import enrich_companies


def main() -> None:
    db = SessionLocal()
    try:
        stats = enrich_companies(db, use_gemini="--no-gemini" not in sys.argv)
        print("Company enrichment:", stats)
    finally:
        db.close()


if __name__ == "__main__":
    main()
