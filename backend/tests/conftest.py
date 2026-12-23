"""
backend/tests/conftest.py
=========================
Shared pytest fixtures so tests run on a fresh, isolated test database with
`get_db` overridden — never mutating the live development PostgreSQL database.
"""

from __future__ import annotations

import os
import tempfile
from typing import Generator
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.ext.compiler import compiles
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.pool import StaticPool

# Point the app's global engine (SessionLocal / get_db) at an isolated throwaway
# SQLite file BEFORE the app is imported, so tests never need live PostgreSQL and
# never touch the development database. Override with TEST_DATABASE_URL.
_TEST_DB_FILE = os.path.join(tempfile.gettempdir(), "jobmatch_pytest.sqlite3")
os.environ["DATABASE_URL"] = os.getenv("TEST_DATABASE_URL") or f"sqlite:///{_TEST_DB_FILE}"
# Ensure pytest NEVER spends external paid API credits (Monid / Qwen / Gemini) by accident
os.environ["MONID_ENABLED"] = "false"
os.environ["GEMINI_ENABLED"] = "false"
os.environ["RAG_LLM_API_KEY"] = ""
os.environ["RAG_LLM_API_URL"] = ""
os.environ["TELEGRAM_DOC_EXTRACT_ENABLED"] = "false"
os.environ["TELEGRAM_VISION_MIN_INTERVAL_SECONDS"] = "0"

from app.core.database import Base, get_db, engine as _global_engine
import app.models  # noqa: F401  (register all tables)
from main import app


@compiles(JSONB, "sqlite")
def _compile_jsonb_sqlite(_type, _compiler, **_kw):
    return "JSON"


@pytest.fixture
def test_db() -> Generator[Session, None, None]:
    """Yield a fresh, empty database session (SQLite in-memory or TEST_DATABASE_URL)."""
    test_url = os.getenv("TEST_DATABASE_URL", "sqlite:///:memory:")
    if test_url.startswith("sqlite"):
        engine = create_engine(
            test_url,
            connect_args={"check_same_thread": False},
            poolclass=StaticPool,
        )
    else:
        engine = create_engine(test_url)
    Base.metadata.create_all(bind=engine)
    TestingSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    db = TestingSessionLocal()
    try:
        yield db
    finally:
        db.close()
        Base.metadata.drop_all(bind=engine)
        engine.dispose()


@pytest.fixture
def test_client(test_db: Session) -> Generator[TestClient, None, None]:
    """FastAPI TestClient wired to the isolated `test_db` via `get_db` override."""
    def _override_get_db() -> Generator[Session, None, None]:
        yield test_db

    app.dependency_overrides[get_db] = _override_get_db
    try:
        with TestClient(app) as client:
            yield client
    finally:
        app.dependency_overrides.pop(get_db, None)


@pytest.fixture(scope="session", autouse=True)
def _isolated_global_database() -> Generator[None, None, None]:
    """Create all tables on the isolated global engine once per test session."""
    Base.metadata.drop_all(bind=_global_engine)
    Base.metadata.create_all(bind=_global_engine)
    # Many API tests expect the standard demo data (sources, jobs, demo users).
    from seed import seed_database
    seed_database()
    yield
    Base.metadata.drop_all(bind=_global_engine)
    _global_engine.dispose()
    if os.path.exists(_TEST_DB_FILE):
        os.remove(_TEST_DB_FILE)
