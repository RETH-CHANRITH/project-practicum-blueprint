import pytest
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.core.database import Base
from app.models.models import Company, CompanyAlias, JobListing
from app.services.company_resolver import resolve_company, generate_company_slug
from app.services.dedup_manager import save_job_with_dedup


@pytest.fixture
def db_session():
    """In-memory SQLite database for testing company resolution."""
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(engine)
    Session = sessionmaker(bind=engine)
    session = Session()
    yield session
    session.close()


def test_generate_company_slug():
    assert generate_company_slug("ABA Bank") == "aba-bank"
    assert generate_company_slug("Smart Axiata Co., Ltd.") == "smart-axiata-co-ltd"
    assert generate_company_slug("🔥 Hot Startup 2026") == "hot-startup-2026"


def test_resolve_new_company(db_session):
    company, is_new = resolve_company(
        db=db_session,
        raw_company_name="ABA Bank (Cambodia) Plc.",
        logo_url="https://example.com/aba.png"
    )
    db_session.commit()

    assert is_new is True
    assert company is not None
    assert company.id is not None
    assert company.name == "ABA Bank (Cambodia) Plc."
    assert company.normalized_name == "aba bank"
    assert company.slug == "aba-bank"
    assert company.logo_url == "https://example.com/aba.png"


def test_resolve_existing_company_canonical_match(db_session):
    # First creation
    comp1, is_new1 = resolve_company(db=db_session, raw_company_name="Smart Axiata")
    db_session.commit()
    assert is_new1 is True

    # Second incoming job with legal suffix
    comp2, is_new2 = resolve_company(db=db_session, raw_company_name="Smart Axiata Co., Ltd.")
    assert is_new2 is False
    assert comp2.id == comp1.id


def test_resolve_company_alias(db_session):
    # Create canonical company
    comp, _ = resolve_company(db=db_session, raw_company_name="ABA Bank")
    db_session.commit()

    # Add verified alias for alternative legal name
    alias = CompanyAlias(
        company_id=comp.id,
        alias_name="Advanced Bank of Asia Ltd",
        normalized_alias="advanced bank of asia",
        is_verified=True
    )
    db_session.add(alias)
    db_session.commit()

    # Now scrape an incoming job with the alternative legal name
    resolved, is_new = resolve_company(db=db_session, raw_company_name="Advanced Bank of Asia Ltd")
    assert is_new is False
    assert resolved.id == comp.id


def test_save_job_with_dedup_links_company_id(db_session):
    job_payload = {
        "title": "Flutter Developer",
        "company": "Wing Bank (Cambodia) Plc.",
        "location": "Phnom Penh",
        "source": "Telegram",
        "source_post_id": "9991",
        "source_url": "https://t.me/jobs/9991"
    }

    job, is_new, _ = save_job_with_dedup(db=db_session, job_data=job_payload)
    db_session.commit()

    assert job.id is not None
    assert job.company_id is not None

    canonical_comp = db_session.query(Company).filter(Company.id == job.company_id).first()
    assert canonical_comp is not None
    assert canonical_comp.normalized_name == "wing bank"


@pytest.mark.parametrize(
    "garbage_name",
    [
        "",
        "   ",
        "(function(){window.__cfRLUnblockHandlers=true;})()",
        "<script>alert(1)</script>",
        "a",
    ],
)
def test_resolve_company_rejects_empty_short_and_script_garbage(db_session, garbage_name):
    """Verify resolver refuses empty strings, 1-char noise, and injected JS/Cloudflare snippets."""
    comp, is_new = resolve_company(db=db_session, raw_company_name=garbage_name)
    assert comp is None
    assert is_new is False


@pytest.mark.parametrize(
    "raw_name,expected_clean,expected_slug",
    [
        ("Phillip Bank, Doun Penh | Phnom Penh", "Phillip Bank", "phillip-bank"),
        ("KB PRASAC Bank, Chamkar Mon | Phnom Penh", "KB PRASAC Bank", "kb-prasac-bank"),
        ("ABA Bank,\r\n ", "ABA Bank", "aba-bank"),
    ],
)
def test_resolve_company_strips_jobnet_location_suffixes(db_session, raw_name, expected_clean, expected_slug):
    """Verify resolver cleans JobNet ', District | Province' suffixes before canonicalizing."""
    comp, is_new = resolve_company(db=db_session, raw_company_name=raw_name)
    db_session.commit()
    assert is_new is True
    assert comp is not None
    assert comp.name == expected_clean
    assert comp.slug == expected_slug


def test_resolve_company_enriches_missing_logo_and_website(db_session):
    """Verify subsequent resolutions enrich missing logo_url and website_url without duplicating company."""
    c1, new1 = resolve_company(db=db_session, raw_company_name="Cellcard")
    db_session.commit()
    assert new1 is True
    assert c1.logo_url is None

    c2, new2 = resolve_company(
        db=db_session,
        raw_company_name="Cellcard",
        logo_url="https://example.com/cellcard.png",
        website_url="https://www.cellcard.com.kh",
    )
    assert new2 is False
    assert c2.id == c1.id
    assert c2.logo_url == "https://example.com/cellcard.png"
    assert c2.website_url == "https://www.cellcard.com.kh"


def test_resolve_company_auto_create_false_returns_none(db_session):
    """Verify auto_create=False performs lookup-only without creating a DB row."""
    comp, is_new = resolve_company(db=db_session, raw_company_name="Brand New Unseen Firm", auto_create=False)
    assert comp is None
    assert is_new is False
    assert db_session.query(Company).count() == 0


@pytest.mark.parametrize(
    "raw_a,raw_b",
    [
        ("ACLEDA Bank", "ACLEDA Bank Plc."),
        ("Canadia Bank", "Canadia Bank (Cambodia) Plc"),
        ("Chip Mong Group", "Chip Mong Group Co., Ltd."),
        ("Cellcard", "Cellcard Cambodia Ltd."),
        ("Metfone", "Metfone Co., Ltd"),
        ("Wing Bank", "Wing Bank (Cambodia) Plc."),
        ("KB PRASAC Bank", "KB PRASAC Bank Plc."),
        ("Phillip Bank", "Phillip Bank Plc."),
    ],
)
def test_resolve_company_legal_suffix_variants_merge_to_one_entity(db_session, raw_a, raw_b):
    """Verify legal corporate suffix variations resolve to the exact same canonical company ID."""
    c1, new1 = resolve_company(db=db_session, raw_company_name=raw_a)
    db_session.commit()
    assert new1 is True

    c2, new2 = resolve_company(db=db_session, raw_company_name=raw_b)
    assert new2 is False
    assert c2.id == c1.id


@pytest.mark.parametrize(
    "name_a,name_b",
    [
        ("ABA Bank", "ACLEDA Bank"),
        ("Smart Axiata", "Cellcard"),
        ("Phillip Bank", "Wing Bank"),
        ("Chip Mong Land", "Borey Peng Huoth"),
    ],
)
def test_resolve_company_distinct_employers_never_falsely_merged(db_session, name_a, name_b):
    """Verify distinct Cambodian employers stay separate canonical entities."""
    c1, _ = resolve_company(db=db_session, raw_company_name=name_a)
    db_session.commit()
    c2, new2 = resolve_company(db=db_session, raw_company_name=name_b)
    db_session.commit()
    assert new2 is True
    assert c1.id != c2.id


@pytest.mark.parametrize(
    "raw_name,expected_slug",
    [
        ("KB PRASAC Bank", "kb-prasac-bank"),
        ("E-Money Payment Solutions", "e-money-payment-solutions"),
        ("Sathapana Bank Plc.", "sathapana-bank-plc"),
        ("   Spaces   Everywhere   ", "spaces-everywhere"),
        ("!!!", "company"),
    ],
)
def test_generate_company_slug_edge_cases(raw_name, expected_slug):
    """Verify URL slug generation handles punctuation, hyphens, spaces, and symbol-only inputs."""
    assert generate_company_slug(raw_name) == expected_slug

