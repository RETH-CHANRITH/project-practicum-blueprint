from pydantic_settings import BaseSettings, SettingsConfigDict

class Settings(BaseSettings):
    PROJECT_NAME: str = "JobMatch Cambodia API"
    API_V1_STR: str = "/api/v1"
    
    # Database
    POSTGRES_USER: str = "jobmatch_user"
    POSTGRES_PASSWORD: str = "jobmatch_password"
    POSTGRES_DB: str = "jobmatch_db"
    POSTGRES_HOST: str = "localhost"
    POSTGRES_PORT: int = 5432
    DATABASE_URL: str = "postgresql://jobmatch_user:jobmatch_password@localhost:5432/jobmatch_db"
    
    # Security
    SECRET_KEY: str = "dev-insecure-secret-key-change-in-production"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440  # 24 hours
    
    # Standalone Worker Schedule (run via `python -m app.worker`; never inside uvicorn API server)
    SCRAPER_INTERVAL_MINUTES: int = 15   # worker cycle interval (near real-time; minimum 1 minute)
    # Comma-separated public job-site URLs (listing or single job pages) for the generic `web` source
    WEB_SOURCE_URLS: str = ""
    AUTO_SCRAPER_ENABLED: bool = False   # kept False: API server never scrapes in-process

    # Recommendation Engine
    WARM_EMBEDDINGS_ON_STARTUP: bool = False

    # Optional Google Gemini API (OFF by default so demos run cleanly without external AI keys)
    GEMINI_ENABLED: bool = False
    GEMINI_API_KEY: str = ""
    GEMINI_MODEL: str = "gemini-3.5-flash-lite"

    # Telegram AI Extraction Mode: "rule" (regex only) | "hybrid" (rules first, Gemini Flash Vision
    # only on uncertain/poster Telegram posts when GEMINI_ENABLED+GEMINI_API_KEY are set) | "ai_full"
    TELEGRAM_AI_MODE: str = "hybrid"
    TELEGRAM_VISION_TIMEOUT_SECONDS: int = 20
    TELEGRAM_VISION_MIN_INTERVAL_SECONDS: float = 4.0

    # Email & OTP Settings
    SMTP_HOST: str = "smtp.gmail.com"
    SMTP_PORT: int = 587
    SMTP_USER: str = ""
    SMTP_PASSWORD: str = ""
    SMTP_FROM_EMAIL: str = ""
    SMTP_ENABLED: bool = False

    # Social OAuth Providers (Google, Facebook, Telegram)
    GOOGLE_WEB_CLIENT_ID: str = ""
    GOOGLE_WEB_CLIENT_SECRET: str = ""
    GOOGLE_IOS_CLIENT_ID: str = ""
    GOOGLE_ANDROID_CLIENT_ID: str = ""
    FACEBOOK_APP_ID: str = ""
    FACEBOOK_APP_SECRET: str = ""
    TELEGRAM_BOT_USERNAME: str = ""
    TELEGRAM_BOT_TOKEN: str = ""
    # Optional dynamic comma-separated Telegram channels for the telegram source plug-in
    TELEGRAM_CHANNELS: str = ""
    # Enable automatic text/PDF extraction from public job document links (Google Docs, .docx, .pdf)
    TELEGRAM_DOC_EXTRACT_ENABLED: bool = True

    # Optional Per-Source HTTP/HTTPS Proxy (OFF by default; direct HTTP is default)
    PROXY_ENABLED: bool = False
    PROXY_URL: str = ""
    PROXY_ENABLED_SOURCES: str = ""

    # Optional Decodo (formerly Smartproxy) Integration — strictly for explicitly allowlisted authorized sources
    DECODO_ENABLED: bool = False
    DECODO_MODE: str = "web_api"  # "web_api" (POST https://data.decodo.com/v1/scrape) or "proxy" (gate.decodo.com:7000)
    DECODO_API_URL: str = "https://data.decodo.com/v1/scrape"
    DECODO_API_KEY: str = ""
    DECODO_PROXY_HOST: str = "gate.decodo.com"
    DECODO_PROXY_PORT: int = 7000
    DECODO_PROXY_USERNAME: str = ""
    DECODO_PROXY_PASSWORD: str = ""
    DECODO_TIMEOUT_SECONDS: int = 20
    DECODO_ALLOWED_DOMAINS: str = ""  # Comma-separated explicit allowlist (linkedin.com is always hard-blocked)

    # Optional Authorized LinkedIn Partner API / Approved Job Feed Integration
    LINKEDIN_PARTNER_API_ENABLED: bool = False
    LINKEDIN_API_BASE_URL: str = ""
    LINKEDIN_ACCESS_TOKEN: str = ""
    LINKEDIN_AUTHORIZED_FEED_URL: str = ""
    LINKEDIN_API_TIMEOUT_SECONDS: int = 15

    # Optional Official ReliefWeb API v2 Appname (free UN OCHA registration — avoids cloud WAF on RSS)
    RELIEFWEB_APPNAME: str = ""

    # Optional Monid Gateway API (crawl4ai /linkedin/jobs — public Cambodia job listings only)
    MONID_ENABLED: bool = False
    MONID_API_KEY: str = ""
    MONID_API_BASE_URL: str = "https://api.monid.ai/v1"
    MONID_LINKEDIN_QUERIES: str = (
        "software engineer,developer,IT,data,devops OR cloud,QA OR tester,"
        "mobile developer OR flutter,frontend OR backend OR web developer,"
        "network engineer,cybersecurity,product manager OR UX OR UI designer,"
        "AI OR machine learning,accountant OR finance,marketing OR sales"
    )
    MONID_LINKEDIN_LOCATION: str = "Cambodia"
    MONID_LINKEDIN_PAGE_SIZE: int = 60
    MONID_LINKEDIN_MAX_PAGES: int = 2
    MONID_LINKEDIN_WITH_DESCRIPTION: bool = True
    MONID_LINKEDIN_MAX_COST_PER_CALL: float = 0.01
    MONID_LINKEDIN_TIMEOUT_SECONDS: int = 120
    MONID_LINKEDIN_MIN_INTERVAL_HOURS: float = 4.0

    # Stage 3c: Strict Job Quality & Completeness Gate (dynamic env-configurable)
    JOB_QUALITY_GATE_ENABLED: bool = True
    JOB_MIN_DESCRIPTION_CHARS: int = 50
    JOB_MIN_DESCRIPTION_WORDS: int = 8
    JOB_QUALITY_MIN_SIGNALS: int = 2

    # Optional Bilingual RAG Chatbot (BGE-M3 / MiniLM + Qdrant / Postgres + Qwen 3 / Gemini)
    RAG_ENABLED: bool = False
    RAG_TOP_K: int = 5
    RAG_EMBEDDING_PROVIDER: str = "local"  # "local" (MiniLM) or "api" (BGE-M3 OpenAI-compatible/HF API)
    RAG_EMBEDDING_API_URL: str = ""
    RAG_EMBEDDING_API_KEY: str = ""
    RAG_EMBEDDING_MODEL: str = "BAAI/bge-m3"
    RAG_VECTOR_STORE: str = "postgres"  # "postgres" (hybrid in-process) or "qdrant" (Qdrant REST API)
    QDRANT_URL: str = ""
    QDRANT_API_KEY: str = ""
    QDRANT_COLLECTION: str = "jobmatch_jobs"
    RAG_LLM_PROVIDER: str = "auto"  # "auto" | "openai_compatible" (Groq Qwen 3.8 27B) | "gemini"
    RAG_LLM_API_URL: str = ""       # e.g. https://api.groq.com/openai/v1/chat/completions
    RAG_LLM_API_KEY: str = ""
    RAG_LLM_MODEL: str = "qwen/qwen3.8-27b"  # Free Groq Qwen 3.8 27B (Reasoning + Tool Use + Vision)
    RAG_LLM_TIMEOUT_SECONDS: int = 16

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    def is_proxy_enabled_for(self, source_name: str) -> bool:
        """Return True only when optional proxy is enabled globally AND for `source_name`."""
        if not self.PROXY_ENABLED or not source_name:
            return False
        clean = source_name.strip().lower()
        if not clean or clean == "linkedin":
            return False
        enabled_set = {
            s.strip().lower()
            for s in (self.PROXY_ENABLED_SOURCES or "").split(",")
            if s.strip()
        }
        return clean in enabled_set

settings = Settings()
