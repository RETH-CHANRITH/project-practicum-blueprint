from datetime import datetime
from sqlalchemy import (
    Column, Integer, String, Text, Boolean, Numeric, Date, DateTime, ForeignKey, CheckConstraint, Float, UniqueConstraint, JSON
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.core.database import Base

class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True, index=True)
    email = Column(String(255), unique=True, index=True, nullable=True)
    phone_number = Column(String(30), unique=True, index=True, nullable=True)
    password_hash = Column(String(255), nullable=True)
    role = Column(String(20), default="user", nullable=False)
    auth_provider = Column(String(30), default="local", server_default="local", nullable=False)
    google_id = Column(String(128), unique=True, index=True, nullable=True)
    facebook_id = Column(String(128), unique=True, index=True, nullable=True)
    telegram_id = Column(String(64), unique=True, index=True, nullable=True)
    telegram_username = Column(String(100), nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    profile = relationship("Profile", back_populates="user", uselist=False, cascade="all, delete-orphan")
    saved_jobs = relationship("SavedJob", back_populates="user", cascade="all, delete-orphan")


class Profile(Base):
    __tablename__ = "profiles"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), unique=True, nullable=False, index=True)
    full_name = Column(String(150), nullable=False)
    education = Column(String(150), nullable=True)
    experience_level = Column(String(50), default="entry", nullable=False)
    preferred_role = Column(String(100), nullable=False)
    preferred_location = Column(String(100), default="Phnom Penh", nullable=False)
    expected_salary = Column(Numeric(10, 2), nullable=True)
    avatar_url = Column(Text, nullable=True)
    date_of_birth = Column(Date, nullable=True)
    gender = Column(String(20), nullable=True)
    bio = Column(String(300), nullable=True)
    banner_template = Column(String(50), nullable=True)
    banner_url = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    user = relationship("User", back_populates="profile")
    skills = relationship("ProfileSkill", back_populates="profile", cascade="all, delete-orphan")


class Skill(Base):
    __tablename__ = "skills"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(50), unique=True, index=True, nullable=False)
    category = Column(String(50), nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    profile_skills = relationship("ProfileSkill", back_populates="skill", cascade="all, delete-orphan")
    job_skills = relationship("JobSkill", back_populates="skill", cascade="all, delete-orphan")


class ProfileSkill(Base):
    __tablename__ = "profile_skills"

    id = Column(Integer, primary_key=True, index=True)
    profile_id = Column(Integer, ForeignKey("profiles.id", ondelete="CASCADE"), nullable=False, index=True)
    skill_id = Column(Integer, ForeignKey("skills.id", ondelete="CASCADE"), nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    profile = relationship("Profile", back_populates="skills")
    skill = relationship("Skill", back_populates="profile_skills")


# -----------------------------------------------------------------------------
# Master Sources Table (Data Aggregation Channels & Portals)
# -----------------------------------------------------------------------------
class Source(Base):
    __tablename__ = "sources"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), unique=True, nullable=False, index=True)
    code = Column(String(50), unique=True, nullable=False, index=True)
    platform_type = Column(String(50), nullable=False)  # telegram | web_portal | api
    url = Column(Text, nullable=False)
    logo_url = Column(Text, nullable=True)
    is_active = Column(Boolean, default=True, nullable=False)
    scrape_interval_minutes = Column(Integer, default=60, nullable=False)
    last_scraped_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    jobs = relationship("JobListing", back_populates="job_source")


# -----------------------------------------------------------------------------
# Master Companies & Company Aliases Tables (Entity Resolution & 3NF Schema)
# -----------------------------------------------------------------------------
class Company(Base):
    __tablename__ = "companies"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(200), nullable=False, index=True)
    normalized_name = Column(String(200), unique=True, nullable=False, index=True)
    slug = Column(String(220), unique=True, nullable=False, index=True)
    logo_url = Column(Text, nullable=True)
    website_url = Column(Text, nullable=True)
    industry = Column(String(100), nullable=True, index=True)
    headquarters = Column(String(150), default="Phnom Penh", nullable=False)
    description = Column(Text, nullable=True)
    parent_company_id = Column(Integer, ForeignKey("companies.id", ondelete="SET NULL"), nullable=True)
    is_verified = Column(Boolean, default=False, nullable=False, index=True)
    verification_status = Column(String(20), default="unverified", nullable=False)
    verification_method = Column(String(100), nullable=True)
    verified_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    jobs = relationship("JobListing", back_populates="company_rel")
    aliases = relationship("CompanyAlias", back_populates="company", cascade="all, delete-orphan")


class CompanyAlias(Base):
    __tablename__ = "company_aliases"

    id = Column(Integer, primary_key=True, index=True)
    company_id = Column(Integer, ForeignKey("companies.id", ondelete="CASCADE"), nullable=False, index=True)
    source_id = Column(Integer, ForeignKey("sources.id", ondelete="SET NULL"), nullable=True, index=True)
    alias_name = Column(String(200), nullable=False)
    normalized_alias = Column(String(200), nullable=False, index=True)
    is_verified = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)

    company = relationship("Company", back_populates="aliases")
    source = relationship("Source")

    __table_args__ = (
        UniqueConstraint("company_id", "normalized_alias", name="uq_company_aliases_company_alias"),
    )


class JobListing(Base):
    __tablename__ = "job_listings"

    id = Column(Integer, primary_key=True, index=True)
    source_id = Column(Integer, ForeignKey("sources.id", ondelete="SET NULL"), nullable=True, index=True)
    company_id = Column(Integer, ForeignKey("companies.id", ondelete="SET NULL"), nullable=True, index=True)
    title = Column(String(200), nullable=False, index=True)
    company = Column(String(255), nullable=False, index=True)
    location = Column(String(255), default="", nullable=False)
    experience_level = Column(String(50), default="entry", nullable=False)
    job_type = Column(String(50), default="full_time", nullable=False)
    salary_min = Column(Numeric(10, 2), nullable=True)
    salary_max = Column(Numeric(10, 2), nullable=True)
    salary_currency = Column(String(10), default="USD", nullable=False)
    salary_period = Column(String(20), default="monthly", nullable=True)  # monthly | yearly | hourly | daily
    is_negotiable = Column(Boolean, default=False, nullable=False)
    description = Column(Text, nullable=False)
    source = Column(String(50), nullable=False)
    source_url = Column(Text, unique=True, nullable=False)
    company_url = Column(Text, nullable=True)                       # company website link
    company_logo_url = Column(Text, nullable=True)                  # company logo image URL
    raw_title = Column(String(255), nullable=True)                  # original uncleaned title
    normalized_location = Column(String(255), nullable=True)        # standardized location for filtering
    openings = Column(Integer, default=1, nullable=True)            # total number of available openings
    source_post_id = Column(String(100), nullable=True, index=True) # external platform post ID
    posted_at = Column(Date, nullable=True)
    deadline = Column(Date, nullable=True)
    work_arrangement = Column(String(50), nullable=True)            # on-site | hybrid | remote
    job_category = Column(String(100), default="Unknown", nullable=False, index=True)
    job_subcategory = Column(String(100), default="Unknown", nullable=False)
    job_level = Column(String(50), default="Unknown", nullable=False, index=True)
    classification_confidence = Column(Float, nullable=True)
    classification_source = Column(String(20), default="rule", nullable=False)     # rule | minilm | qwen | gemini
    scraped_at = Column(DateTime(timezone=True), nullable=True)     # when the scraper last collected this
    last_seen_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    status = Column(String(20), default="active", nullable=False)   # active | expired | closed
    application_url = Column(Text, nullable=True)                   # direct apply link (if different from source_url)
    apply_email = Column(String(255), nullable=True)
    apply_phone = Column(String(100), nullable=True)
    apply_telegram = Column(String(100), nullable=True)
    dedup_hash = Column(String(64), nullable=True, index=True)      # SHA-256 fingerprint for duplicate detection
    duplicate_of = Column(Integer, ForeignKey("job_listings.id", ondelete="SET NULL"), nullable=True, index=True)
    is_active = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    skills = relationship("JobSkill", back_populates="job", cascade="all, delete-orphan")
    saved_by = relationship("SavedJob", back_populates="job", cascade="all, delete-orphan")
    job_source = relationship("Source", back_populates="jobs")
    company_rel = relationship("Company", back_populates="jobs")

    __table_args__ = (
        UniqueConstraint("source", "source_post_id", name="uq_job_listings_source_post_id"),
        CheckConstraint(
            "experience_level IN ('internship', 'entry', 'junior', 'mid', 'senior', 'lead', 'manager', 'executive')",
            name="ck_job_listings_experience_level",
        ),
        CheckConstraint(
            "job_type IN ('full_time', 'part_time', 'internship', 'contract', 'freelance')",
            name="ck_job_listings_job_type",
        ),
        CheckConstraint(
            "work_arrangement IS NULL OR work_arrangement IN ('on-site', 'hybrid', 'remote')",
            name="ck_job_listings_work_arrangement",
        ),
        CheckConstraint(
            "status IN ('active', 'expired', 'closed')",
            name="ck_job_listings_status",
        ),
        CheckConstraint(
            "duplicate_of IS NULL",
            name="ck_job_listings_no_duplicate_rows",
        ),
    )


class JobSkill(Base):
    __tablename__ = "job_skills"

    id = Column(Integer, primary_key=True, index=True)
    job_id = Column(Integer, ForeignKey("job_listings.id", ondelete="CASCADE"), nullable=False, index=True)
    skill_id = Column(Integer, ForeignKey("skills.id", ondelete="CASCADE"), nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    job = relationship("JobListing", back_populates="skills")
    skill = relationship("Skill", back_populates="job_skills")


class SavedJob(Base):
    __tablename__ = "saved_jobs"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    job_id = Column(Integer, ForeignKey("job_listings.id", ondelete="CASCADE"), nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    user = relationship("User", back_populates="saved_jobs")
    job = relationship("JobListing", back_populates="saved_by")


class EmailOTP(Base):
    __tablename__ = "email_otps"

    id = Column(Integer, primary_key=True, index=True)
    email = Column(String(255), nullable=False, index=True)
    code = Column(String(6), nullable=False)
    purpose = Column(String(50), default="login_or_verify", nullable=False)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    is_used = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)


# -----------------------------------------------------------------------------
# Unified Strict Bronze / Raw Scraped Jobs Staging Table (All Platforms)
# -----------------------------------------------------------------------------
class RawScrapedJob(Base):
    """Single unified Bronze/Raw staging table for untouched scraped data across
    all platforms (Telegram, BongThom, LinkedIn, JobNet, Khmer24, CamboJob, Web)
    before Stage 2 cleaning, normalization, classification, and deduplication."""
    __tablename__ = "raw_scraped_jobs"

    __table_args__ = (
        CheckConstraint(
            "processing_status IN ('pending', 'processed', 'duplicate', 'rejected', 'failed')",
            name="ck_raw_scraped_jobs_status",
        ),
        CheckConstraint(
            "source_platform IN ('telegram', 'bongthom', 'linkedin', 'jobnet', 'khmer24', 'cambojob', 'camhr', 'jobify', 'reliefweb', 'aseanworks', 'web')",
            name="ck_raw_scraped_jobs_platform",
        ),
        CheckConstraint(
            "length(trim(raw_text)) > 0",
            name="ck_raw_scraped_jobs_nonempty_text",
        ),
        CheckConstraint(
            "processing_status NOT IN ('processed', 'duplicate') OR processed_job_id IS NOT NULL",
            name="ck_raw_scraped_jobs_processed_lineage",
        ),
        CheckConstraint(
            "processing_status NOT IN ('rejected', 'failed') OR rejection_reason IS NOT NULL",
            name="ck_raw_scraped_jobs_rejection_audit",
        ),
    )

    id = Column(Integer, primary_key=True, index=True)
    source_id = Column(Integer, ForeignKey("sources.id", ondelete="SET NULL"), nullable=True, index=True)
    source_platform = Column(String(50), nullable=False, index=True)
    source_name = Column(String(120), nullable=False)
    external_id = Column(String(120), nullable=True, index=True)
    source_url = Column(Text, nullable=True)

    # Full untouched raw scraped fields (zero normalized/classified fields)
    raw_title = Column(Text, nullable=True)
    raw_company = Column(Text, nullable=True)
    raw_company_url = Column(Text, nullable=True)
    raw_company_logo_url = Column(Text, nullable=True)
    raw_location = Column(Text, nullable=True)
    raw_salary = Column(Text, nullable=True)
    raw_job_type = Column(String(80), nullable=True)
    raw_work_arrangement = Column(String(80), nullable=True)
    raw_experience_level = Column(String(80), nullable=True)
    raw_openings = Column(String(40), nullable=True)
    raw_language = Column(String(30), nullable=True)
    raw_posted_at = Column(Text, nullable=True)
    raw_deadline = Column(Text, nullable=True)
    raw_application_url = Column(Text, nullable=True)
    raw_email = Column(String(255), nullable=True)
    raw_phone = Column(String(100), nullable=True)
    raw_telegram = Column(String(100), nullable=True)
    raw_text = Column(Text, nullable=False)
    raw_payload = Column(JSON().with_variant(JSONB(), "postgresql"), nullable=True)

    # Deduplication fingerprint & strict Stage 2 lineage tracking
    content_hash = Column(String(64), unique=True, nullable=False)
    processing_status = Column(String(20), default="pending", server_default="pending", nullable=False, index=True)
    processed_job_id = Column(Integer, ForeignKey("job_listings.id", ondelete="SET NULL"), nullable=True, index=True)
    match_reason = Column(String(100), nullable=True)
    rejection_reason = Column(Text, nullable=True)

    scraped_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    last_seen_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    processed_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    source_rel = relationship("Source", foreign_keys=[source_id])
    processed_job = relationship("JobListing", foreign_keys=[processed_job_id])

