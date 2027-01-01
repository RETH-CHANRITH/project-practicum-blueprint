from typing import List, Optional, Dict, Any, Literal
from datetime import datetime
from pydantic import BaseModel, EmailStr, Field, ConfigDict, field_validator, model_validator
from app.core.phone_utils import normalize_phone_number

# ---------------------------------------------------------
# Standard Error Envelope (Phase 3.4 Convention)
# ---------------------------------------------------------
class ErrorDetail(BaseModel):
    code: str
    message: str
    details: list = []

class ErrorResponse(BaseModel):
    error: ErrorDetail


# ---------------------------------------------------------
# Auth Schemas (EP-02, EP-03)
# ---------------------------------------------------------
class UserRegisterRequest(BaseModel):
    full_name: Optional[str] = Field(
        default=None,
        max_length=150,
        description="Optional candidate full name",
    )
    email: EmailStr
    phone_number: Optional[str] = Field(
        default=None,
        description="Optional Cambodian/E.164 phone number",
    )
    password: str = Field(..., min_length=8, description="Password must be at least 8 characters")

    @field_validator("full_name")
    @classmethod
    def _clean_full_name(cls, v: Optional[str]) -> Optional[str]:
        if v is None:
            return None
        cleaned = v.strip()
        return cleaned or None

    @field_validator("phone_number")
    @classmethod
    def _validate_phone(cls, v: Optional[str]) -> Optional[str]:
        return normalize_phone_number(v)

class UserLoginRequest(BaseModel):
    identifier: Optional[str] = Field(
        default=None,
        description="Email address or phone number",
    )
    email: Optional[EmailStr] = None
    phone_number: Optional[str] = None
    password: str

    @model_validator(mode="after")
    def _ensure_login_identifier(self) -> "UserLoginRequest":
        raw = (self.identifier or self.email or self.phone_number or "").strip()
        if not raw:
            raise ValueError("Please enter your email or phone number")
        self.identifier = raw
        return self

class UserResponse(BaseModel):
    id: int
    email: Optional[str] = ""
    phone_number: Optional[str] = None
    role: str
    auth_provider: str = "local"
    telegram_username: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)

class RegisterResponse(BaseModel):
    user_id: int
    email: str
    phone_number: Optional[str] = None
    role: str
    auth_provider: str = "local"
    token: str

class LoginResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse


# ---------------------------------------------------------
# Social OAuth Schemas (EP-22, EP-23, EP-24, EP-25)
# ---------------------------------------------------------
class GoogleSocialLoginRequest(BaseModel):
    id_token: Optional[str] = Field(default=None, description="Google OAuth2 ID token (JWT)")
    access_token: Optional[str] = Field(default=None, description="Fallback Google OAuth access token")

    @model_validator(mode="after")
    def _require_token(self) -> "GoogleSocialLoginRequest":
        if not (self.id_token or self.access_token):
            raise ValueError("Either id_token or access_token is required")
        return self


class FacebookSocialLoginRequest(BaseModel):
    access_token: str = Field(..., min_length=10, description="Facebook user OAuth access token")


class TelegramWidgetLoginRequest(BaseModel):
    id: int
    first_name: str
    last_name: Optional[str] = None
    username: Optional[str] = None
    photo_url: Optional[str] = None
    auth_date: int
    hash: str


class TelegramStartResponse(BaseModel):
    state: str
    bot_username: str
    bot_url: str
    expires_in_seconds: int


class TelegramPollResponse(BaseModel):
    status: Literal["pending", "verified", "expired"]
    auth: Optional[LoginResponse] = None


# ---------------------------------------------------------
# OTP Schemas (EP-14, EP-15)
# ---------------------------------------------------------
class OTPSendRequest(BaseModel):
    email: EmailStr
    purpose: str = Field(default="login_or_verify", description="Purpose: register, login, reset, or login_or_verify")

class OTPSendResponse(BaseModel):
    message: str
    email: str
    expires_in_seconds: int
    dev_code: Optional[str] = None

class OTPVerifyRequest(BaseModel):
    email: EmailStr
    code: str = Field(..., min_length=6, max_length=6, description="6-digit verification code")
    purpose: str = Field(default="login_or_verify")

class OTPVerifyResponse(BaseModel):
    message: str
    access_token: Optional[str] = None
    token_type: str = "bearer"
    user: Optional[UserResponse] = None


# ---------------------------------------------------------
# Forgot / Reset Password Schemas (EP-26, EP-27, EP-28)
# ---------------------------------------------------------
class ForgotPasswordRequest(BaseModel):
    identifier: str = Field(..., description="Registered email address or phone number")

    @field_validator("identifier")
    @classmethod
    def _clean_identifier(cls, v: str) -> str:
        cleaned = (v or "").strip()
        if not cleaned:
            raise ValueError("Please enter your email or phone number")
        return cleaned


class ForgotPasswordResponse(BaseModel):
    message: str
    masked_email: Optional[str] = None
    expires_in_seconds: int = 600


class VerifyResetOtpRequest(ForgotPasswordRequest):
    code: str = Field(..., min_length=6, max_length=6, description="6-digit reset OTP code")

    @field_validator("code")
    @classmethod
    def _clean_code(cls, v: str) -> str:
        cleaned = (v or "").strip()
        if len(cleaned) != 6 or not cleaned.isdigit():
            raise ValueError("Verification code must be 6 digits")
        return cleaned


class VerifyResetOtpResponse(BaseModel):
    valid: bool = True
    message: str


class ResetPasswordRequest(VerifyResetOtpRequest):
    new_password: str = Field(..., min_length=8, description="New password (minimum 8 characters)")


class ResetPasswordResponse(BaseModel):
    message: str


class ChangePasswordRequest(BaseModel):
    current_password: Optional[str] = Field(None, description="Current password (required for local accounts)")
    new_password: str = Field(..., min_length=8, description="New password (minimum 8 characters)")


class UpdateContactRequest(BaseModel):
    email: Optional[EmailStr] = Field(None, description="Updated email address")
    phone_number: Optional[str] = Field(None, description="Updated phone number (e.g. +85512345678)")
    current_password: Optional[str] = Field(None, description="Current password to confirm contact change")


# ---------------------------------------------------------
# Profile & Skills Schemas (EP-04, EP-05)
# ---------------------------------------------------------
class ProfileBase(BaseModel):
    full_name: str
    education: Optional[str] = None
    experience_level: str = "entry"
    preferred_role: str
    preferred_location: str = "Phnom Penh"
    expected_salary: Optional[float] = None
    avatar_url: Optional[str] = None
    date_of_birth: Optional[str] = Field(None, max_length=20, description="Optional ISO date YYYY-MM-DD")
    gender: Optional[str] = Field(None, max_length=20, description="Optional gender: male | female")
    bio: Optional[str] = Field(None, max_length=300, description="Optional short candidate bio")
    banner_template: Optional[str] = Field(None, max_length=50, description="Optional profile banner template key")
    banner_url: Optional[str] = Field(None, description="Optional uploaded custom profile banner image URL")

class ProfileAvatarUploadRequest(BaseModel):
    image_base64: str = Field(..., min_length=16, description="Base64-encoded PNG/JPEG/WEBP image")
    content_type: str = Field(default="image/jpeg", description="MIME type of uploaded avatar")

class ProfileUpdateRequest(ProfileBase):
    skills: List[str] = []

class ProfileResponse(ProfileBase):
    id: int
    user_id: int
    skills: List[str] = []
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------
# Skill Schemas (EP-06)
# ---------------------------------------------------------
class SkillResponse(BaseModel):
    id: int
    name: str
    category: str

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------
# Source Schemas (Master Recruitment Sources)
# ---------------------------------------------------------
class SourceResponse(BaseModel):
    id: int
    name: str
    code: str
    platform_type: str
    url: str
    logo_url: Optional[str] = None
    is_active: bool
    scrape_interval_minutes: int
    last_scraped_at: Optional[datetime] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)

class SourceListResponse(BaseModel):
    total: int
    sources: List[SourceResponse]


# ---------------------------------------------------------
# Job Listing Schemas (EP-07, EP-08)
# ---------------------------------------------------------
class JobItemResponse(BaseModel):
    id: int
    source_id: Optional[int] = None
    company_id: Optional[int] = None
    title: str
    company: str
    location: str
    experience_level: str
    job_type: str
    salary_min: Optional[float] = None
    salary_max: Optional[float] = None
    salary_currency: str = "USD"
    salary_period: Optional[str] = "monthly"  # monthly | yearly | hourly | daily
    is_negotiable: bool = False
    # --- New fields (teacher recommendation) ---
    work_arrangement: Optional[str] = None    # on-site | hybrid | remote
    job_category: Optional[str] = "Unknown"
    job_subcategory: Optional[str] = "Unknown"
    job_level: Optional[str] = "Unknown"
    classification_confidence: Optional[float] = None
    classification_source: Optional[str] = "rule"
    status: str = "active"                    # active | expired | closed
    application_url: Optional[str] = None     # direct apply link
    company_url: Optional[str] = None         # company website
    company_logo_url: Optional[str] = None    # company logo URL
    raw_title: Optional[str] = None           # uncleaned title
    normalized_location: Optional[str] = None # standardized location for filtering
    openings: Optional[int] = 1               # total number of openings
    source_post_id: Optional[str] = None      # external platform post ID
    scraped_at: Optional[datetime] = None     # when scraper last collected this
    dedup_hash: Optional[str] = None          # MD5 fingerprint
    apply_email: Optional[str] = None         # extracted HR email
    apply_phone: Optional[str] = None         # extracted HR phone
    apply_telegram: Optional[str] = None      # extracted HR Telegram handle
    # -------------------------------------------
    source: str
    source_url: str
    posted_at: Optional[str] = None
    deadline: Optional[str] = None
    skills: List[str] = []

    model_config = ConfigDict(from_attributes=True)

class JobListResponse(BaseModel):
    total: int
    jobs: List[JobItemResponse]

class JobDetailResponse(JobItemResponse):
    description: str
    created_at: Optional[datetime] = None


# ---------------------------------------------------------
# Saved Job Schemas (EP-10, EP-11)
# ---------------------------------------------------------
class SavedJobResponse(BaseModel):
    id: int
    job: JobItemResponse
    saved_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------
# AI Recommendation Schemas (EP-09)
# ---------------------------------------------------------
class RecommendationItemResponse(BaseModel):
    job: JobItemResponse

    # ── Metric 1: transparent skill-gap metric ─────────────────────────
    required_skill_coverage: float = Field(
        ...,
        ge=0.0, le=1.0,
        description=(
            "Fraction of a job's required skills that the candidate already has. "
            "Range 0.0–1.0. 1.0 = candidate meets every listed skill."
        )
    )

    # ── Metric 2: semantic text-embedding similarity ────────────────────
    semantic_similarity: float = Field(
        ...,
        ge=0.0, le=1.0,
        description=(
            "Normalised semantic similarity between the candidate's text embedding "
            "and the job description embedding. "
            "Model: paraphrase-multilingual-MiniLM-L12-v2 (English + Khmer). "
            "Formula: (raw_cosine + 1) / 2, mapping [-1, 1] → [0, 1]. "
            "0.5 = orthogonal / unrelated; 1.0 = identical meaning. "
            "This is a ranking score, not a hiring probability."
        )
    )

    # ── Metric 3: configurable weighted combination ─────────────────────
    ranking_score: float = Field(
        ...,
        ge=0.0, le=1.0,
        description=(
            "Normalised weighted average used for sorting: "
            "(w_skill × required_skill_coverage + w_semantic × semantic_similarity) "
            "/ (w_skill + w_semantic). "
            "Guaranteed to be in [0.0, 1.0] without clamping when both inputs "
            "are in [0.0, 1.0] and at least one weight is positive. "
            "Default weights: w_skill=0.7, w_semantic=0.3 (configurable via query params)."
        )
    )

    # ── Explainability breakdown ────────────────────────────────────────
    matched_skills: List[str] = []
    missing_skills: List[str] = []

    # ── Legacy integer percentage (kept for backwards compatibility) ────
    match_score: int = Field(
        ...,
        ge=0, le=100,
        description="Integer percentage of required_skill_coverage × 100 (backwards compat)."
    )

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------
# Admin Scraper Schemas (EP-13)
# ---------------------------------------------------------
class ScrapeRequest(BaseModel):
    source: str = Field(
        default="all",
        description="Target source: 'all', 'linkedin', 'linkedin:<keyword>', 'telegram', 'khmer24', 'bongthom', 'jobnet', 'cambojob', 'workingna', specific channel name, or web URL."
    )
    dry_run: bool = Field(
        default=False,
        description="If true, simulates ingestion without modifying database."
    )
    process_immediately: bool = Field(
        default=True,
        description="If false, Stage 1 only lands raw rows in raw_scraped_jobs (status='pending'); job_listings stays untouched until EP-30 (POST /admin/raw-jobs/process) runs Stage 2."
    )

class ScrapeResponse(BaseModel):
    status: str
    source: str
    new_jobs_added: int
    duplicates_skipped: int = 0
    total_jobs: int
    channel: Optional[str] = None
    saved_job: Optional[Dict[str, Any]] = None
    message: Optional[str] = None

class AdminStatsResponse(BaseModel):
    total_candidates: int
    total_jobs: int
    total_skills: int
    active_sources: List[str]
    jobs_by_source: Dict[str, int] = {}
    telegram_channels: List[str] = []
    auto_scraper_status: str = "active"  # 'active', 'running', 'idle'
    last_scraped_at: Optional[str] = None
    next_scrape_in_minutes: Optional[int] = None


# ---------------------------------------------------------
# Company & Entity Resolution Schemas (EP-16, EP-17, EP-18)
# ---------------------------------------------------------
class CompanyAliasResponse(BaseModel):
    id: int
    alias_name: str
    normalized_alias: str
    is_verified: bool
    source_id: Optional[int] = None

    model_config = ConfigDict(from_attributes=True)


class CompanyBase(BaseModel):
    name: str
    logo_url: Optional[str] = None
    website_url: Optional[str] = None
    industry: Optional[str] = None
    headquarters: Optional[str] = "Phnom Penh"
    description: Optional[str] = None


class CompanyCreate(CompanyBase):
    pass


class CompanyResponse(CompanyBase):
    id: int
    normalized_name: str
    slug: str
    is_verified: bool
    verification_status: str
    verified_at: Optional[datetime] = None
    created_at: datetime
    updated_at: datetime
    active_jobs_count: Optional[int] = 0

    model_config = ConfigDict(from_attributes=True)


class CompanyDetailResponse(CompanyResponse):
    aliases: List[CompanyAliasResponse] = []


class CompanyResolveRequest(BaseModel):
    raw_name: Optional[str] = Field(None, description="Raw company name string extracted from scraper")
    company: Optional[str] = Field(None, description="Alternative field for company name")
    name: Optional[str] = Field(None, description="Alternative field for company name")
    source_id: Optional[int] = None


class CompanyResolveResponse(BaseModel):
    raw_name: str
    normalized_name: str
    resolved: bool
    is_new: bool
    company: Optional[CompanyResponse] = None


class JobIngestRequest(BaseModel):
    title: str = Field(..., description="Job title")
    company: str = Field(..., description="Company name")
    location: Optional[str] = "Phnom Penh"
    description: Optional[str] = ""
    source: Optional[str] = "Telegram"
    source_url: Optional[str] = None
    salary_min: Optional[float] = None
    salary_max: Optional[float] = None
    salary_currency: Optional[str] = "USD"
    is_negotiable: Optional[bool] = False
    job_type: Optional[str] = "full-time"
    experience_level: Optional[str] = "entry"
    work_arrangement: Optional[str] = "on-site"
    apply_email: Optional[str] = None
    apply_phone: Optional[str] = None
    apply_telegram: Optional[str] = None
    skills: List[str] = Field(default_factory=list)


class JobIngestResponse(BaseModel):
    job_id: int
    title: str
    company: str
    canonical_company_id: Optional[int] = None
    is_duplicate: bool
    duplicate_of: Optional[int] = None
    job_category: str
    job_subcategory: str
    job_level: str
    status: str


# ---------------------------------------------------------
# AI Career Chat Schemas (EP-21 / F-14)
# ---------------------------------------------------------

class ChatMessageTurn(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(..., min_length=1, max_length=2000)


class AppliedJobContext(BaseModel):
    job_id: Optional[int] = None
    title: str = Field(..., min_length=1, max_length=200)
    company: str = Field("", max_length=160)
    location: Optional[str] = Field(None, max_length=120)
    applied_at: Optional[str] = Field(None, max_length=64)


class PastChatSessionContext(BaseModel):
    title: str = Field(..., min_length=1, max_length=160)
    updated_at: Optional[str] = Field(None, max_length=64)
    summary: str = Field(..., min_length=1, max_length=800)


class ChatRequest(BaseModel):
    message: str = Field(..., min_length=1, max_length=2000, description="Candidate question in Khmer or English")
    job_id: Optional[int] = Field(None, description="Optional job ID for job-specific advice")
    model: Optional[str] = Field(None, max_length=80, description="Optional preferred AI model tier: gemini | qwen3 | local-fallback")
    history: List[ChatMessageTurn] = Field(default_factory=list, max_length=12)
    past_sessions: List[PastChatSessionContext] = Field(
        default_factory=list,
        max_length=8,
        description="Optional recent saved Chat History summaries for cross-session continuity (strictly per user)",
    )
    applied_jobs: List[AppliedJobContext] = Field(
        default_factory=list,
        max_length=15,
        description="Optional list of jobs the candidate has applied to (for tailored interview preparation & Q&A)",
    )
    bio: Optional[str] = Field(None, max_length=300, description="Optional candidate short bio")


class ChatResponse(BaseModel):
    reply: str
    model: str
    source: str  # gemini | fallback
    used_job_id: Optional[int] = None


# ---------------------------------------------------------
# Raw Staging Pipeline Schemas (EP-29, EP-30)
# ---------------------------------------------------------

class RawScrapedJobResponse(BaseModel):
    id: int
    source_id: Optional[int] = None
    source_platform: str
    source_name: str
    external_id: Optional[str] = None
    source_url: Optional[str] = None
    raw_title: Optional[str] = None
    raw_company: Optional[str] = None
    raw_company_url: Optional[str] = None
    raw_company_logo_url: Optional[str] = None
    raw_location: Optional[str] = None
    raw_salary: Optional[str] = None
    raw_job_type: Optional[str] = None
    raw_work_arrangement: Optional[str] = None
    raw_experience_level: Optional[str] = None
    raw_openings: Optional[str] = None
    raw_language: Optional[str] = None
    raw_posted_at: Optional[str] = None
    raw_deadline: Optional[str] = None
    raw_application_url: Optional[str] = None
    raw_email: Optional[str] = None
    raw_phone: Optional[str] = None
    raw_telegram: Optional[str] = None
    raw_text: str
    processing_status: str
    processed_job_id: Optional[int] = None
    rejection_reason: Optional[str] = None
    scraped_at: Optional[datetime] = None
    last_seen_at: Optional[datetime] = None
    processed_at: Optional[datetime] = None

    model_config = ConfigDict(from_attributes=True)


class RawScrapedJobListResponse(BaseModel):
    total: int
    counts_by_status: dict
    items: List[RawScrapedJobResponse]


class ProcessRawJobsRequest(BaseModel):
    limit: int = Field(50, ge=1, le=500)
    source_platform: Optional[str] = None


class ProcessRawJobsResponse(BaseModel):
    status: str
    scanned: int
    processed: int
    duplicates: int
    rejected: int
    failed: int


# ---------------------------------------------------------------------------
# Admin Management Endpoints (EP-31 – EP-34)
# ---------------------------------------------------------------------------

class AdminJobStatusRequest(BaseModel):
    is_active: bool


class AdminJobActionResponse(BaseModel):
    id: int
    is_active: Optional[bool] = None
    status: Optional[str] = None
    deleted: bool = False
    message: str


class AdminUserSummary(BaseModel):
    id: int
    email: Optional[str] = None
    phone_number: Optional[str] = None
    role: str
    auth_provider: str = "email"
    full_name: Optional[str] = None
    avatar_url: Optional[str] = None
    preferred_role: Optional[str] = None
    preferred_location: Optional[str] = None
    experience_level: Optional[str] = None
    skills: List[str] = []
    created_at: Optional[datetime] = None


class AdminUserListResponse(BaseModel):
    total: int
    candidates: int
    admins: int
    items: List[AdminUserSummary]


class AdminSkillCreateRequest(BaseModel):
    name: str = Field(..., min_length=1, max_length=100)
    category: str = Field("General", min_length=1, max_length=100)


# ---------------------------------------------------------------------------
# Auto-Scraper Schedule Endpoints (EP-35, EP-36)
# ---------------------------------------------------------------------------

class ScraperScheduleSourceItem(BaseModel):
    key: str
    label: str
    category: str
    supports_auto: bool = True
    total_jobs: int = 0
    selected: bool = False
    logo_url: Optional[str] = None
    is_custom: bool = False


class ScraperRunHistoryItem(BaseModel):
    started_at: Optional[str] = None
    finished_at: Optional[str] = None
    trigger: str = "auto"
    sources: List[str] = []
    staged: int = 0
    processed: int = 0
    duplicates: int = 0
    rejected: int = 0
    status: str = "success"
    message: str = ""


class ScraperScheduleResponse(BaseModel):
    enabled: bool
    interval_minutes: int
    cron_expression: str
    render_cron_schedule: str = "0 */2 * * *"
    status: str  # running | scheduled | paused
    process_immediately: bool = True
    selected_sources: List[str] = []
    available_sources: List[ScraperScheduleSourceItem] = []
    last_run_at: Optional[str] = None
    next_run_at: Optional[str] = None
    last_run_summary: Optional[str] = None
    total_runs: int = 0
    run_history: List[ScraperRunHistoryItem] = []


class ScraperScheduleUpdateRequest(BaseModel):
    enabled: Optional[bool] = None
    interval_minutes: Optional[int] = Field(None, ge=5, le=1440)
    selected_sources: Optional[List[str]] = None
    process_immediately: Optional[bool] = None


# ---------------------------------------------------------------------------
# Extended Admin Production Control Schemas (EP-38 – EP-41)
# ---------------------------------------------------------------------------

class AdminJobUpdateRequest(BaseModel):
    title: Optional[str] = Field(None, min_length=2, max_length=255)
    company: Optional[str] = Field(None, min_length=1, max_length=255)
    location: Optional[str] = Field(None, max_length=255)
    job_category: Optional[str] = Field(None, max_length=120)
    job_subcategory: Optional[str] = Field(None, max_length=120)
    job_level: Optional[str] = Field(None, max_length=80)
    job_type: Optional[str] = Field(None, max_length=80)
    work_arrangement: Optional[str] = Field(None, max_length=80)
    salary_min: Optional[int] = Field(None, ge=0)
    salary_max: Optional[int] = Field(None, ge=0)
    is_negotiable: Optional[bool] = None
    deadline: Optional[str] = Field(None, max_length=40)
    description: Optional[str] = None


class AdminUserRoleRequest(BaseModel):
    role: Literal["user", "admin"]


class AdminRawRetryResponse(BaseModel):
    id: int
    processing_status: str
    processed_job_id: Optional[int] = None
    rejection_reason: Optional[str] = None
    message: str


class AdminRawBatchRetryRequest(BaseModel):
    raw_ids: Optional[List[int]] = Field(None, max_length=200)
    status_filter: Optional[Literal["rejected", "failed", "pending", "all_retryable"]] = None
    limit: int = Field(100, ge=1, le=200)


class AdminRawBatchRetryResponse(BaseModel):
    retried: int
    processed: int
    duplicates: int
    rejected: int
    failed: int
    message: str
    results: List[AdminRawRetryResponse] = Field(default_factory=list)


class AdminJobListResponse(BaseModel):
    total: int
    active_count: int
    hidden_count: int
    trash_count: int
    jobs: List[JobItemResponse]



