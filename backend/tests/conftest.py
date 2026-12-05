"""
backend/tests/conftest.py
=========================
Shared pytest fixtures so tests run on a fresh, isolated test database with
`get_db` overridden — never mutating the live development PostgreSQL database.
"""

from __future__ import annotations

import os
from typing import Generator
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.ext.compiler import compiles
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.pool import StaticPool

from app.core.database import Base, get_db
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
