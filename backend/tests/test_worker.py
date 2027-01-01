"""
backend/tests/test_worker.py
============================
Contract tests verifying the advisor's target architecture:
  1. API process (`main.py`) NEVER calls `Base.metadata.create_all` and NEVER
     runs the background scraper loop inside the web server.
  2. Standalone worker (`python -m app.worker`) runs strict Stage 1 -> Stage 2
     Bronze -> Gold ETL (`process_immediately=False` -> `process_pending_raw_jobs`).
  3. Optional external services (Gemini, Decodo, LinkedIn Partner API) and
     in-process auto-scraping default to OFF (`False`) in Pydantic Settings.
  4. Alembic migrations start from baseline `000000000001` so `alembic upgrade head`
     can build an empty PostgreSQL database from scratch.
"""

from pathlib import Path
from unittest.mock import MagicMock, patch

from app.core.config import Settings
from app import worker


BACKEND_ROOT = Path(__file__).resolve().parents[1]


def test_api_main_has_no_create_all_and_no_in_process_scraper():
    main_source = (BACKEND_ROOT / "main.py").read_text(encoding="utf-8")
    assert "Base.metadata.create_all" not in main_source
    assert "auto_scrape_loop" not in main_source


def test_optional_external_services_default_off():
    # Instantiate Settings ignoring local .env overrides to verify code defaults
    defaults = Settings(_env_file=None)
    assert defaults.AUTO_SCRAPER_ENABLED is False
    assert defaults.GEMINI_ENABLED is False
    assert defaults.DECODO_ENABLED is False
    assert defaults.LINKEDIN_PARTNER_API_ENABLED is False
    assert defaults.PROXY_ENABLED is False


def test_alembic_baseline_migration_exists_and_is_linked():
    versions_dir = BACKEND_ROOT / "alembic" / "versions"
    baseline = versions_dir / "000000000001_initial_base_schema.py"
    second = versions_dir / "cc7e0eccd8d8_add_duplicate_of_and_cross_source_dedup.py"
    assert baseline.exists()
    assert "down_revision: Union[str, Sequence[str], None] = None" in baseline.read_text(encoding="utf-8")
    assert "down_revision: Union[str, Sequence[str], None] = '000000000001'" in second.read_text(encoding="utf-8")


def test_worker_declares_plugin_sources_list():
    from app.pipeline.sources import (
        aseanworks,
        bongthom,
        cambojob,
        camhr,
        jobify,
        jobnet,
        khmer24,
        linkedin,
        reliefweb,
        telegram,
        web,
    )

    assert worker.SOURCES == [
        telegram,
        bongthom,
        jobnet,
        web,
        linkedin,
        khmer24,
        cambojob,
        camhr,
        jobify,
        reliefweb,
        aseanworks,
    ]


def test_worker_cycle_enforces_single_bronze_to_gold_route():
    fake_db = MagicMock()
    with (
        patch("app.worker.SessionLocal", return_value=fake_db),
        patch(
            "app.worker.connect_all",
            return_value={
                "total_staged_pending": 6,
                "sources": [
                    {"source": "telegram", "staged_pending": 4, "error": None},
                    {"source": "bongthom", "staged_pending": 2, "error": None},
                ],
            },
        ) as mock_connect,
        patch(
            "app.worker.process_pending",
            return_value={"scanned": 6, "processed": 5, "duplicates": 1, "rejected": 0, "failed": 0},
        ) as mock_process,
    ):
        summary = worker.run_worker_cycle(process_limit=150, skip_scrape=False)

    mock_connect.assert_called_once_with(fake_db, list(worker.SOURCES))
    mock_process.assert_called_once_with(
        fake_db,
        sources=list(worker.SOURCES),
        limit=150,
        source_platform=None,
    )
    fake_db.close.assert_called_once()
    assert summary["status"] == "success"
    assert summary["staged_pending"] == 6
    assert summary["processed"] == 5
    assert summary["duplicates"] == 1


def test_worker_cli_once_and_process_only_flags():
    with patch(
        "app.worker.run_worker_cycle",
        return_value={
            "status": "success",
            "reset_to_pending": 0,
            "staged_pending": 0,
            "sources": [],
            "scanned": 3,
            "processed": 3,
            "duplicates": 0,
            "rejected": 0,
            "failed": 0,
        },
    ) as mock_cycle:
        exit_code = worker.main(["--once", "--process-only", "--limit", "50"])

    assert exit_code == 0
    mock_cycle.assert_called_once_with(
        process_limit=50,
        skip_scrape=True,
        rerun=False,
        source_names=None,
    )
