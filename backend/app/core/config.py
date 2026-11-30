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
    
    # Scraper & Background Scheduler
    SCRAPER_INTERVAL_MINUTES: int = 30   # default: scrape every 30 minutes
    AUTO_SCRAPER_ENABLED: bool = True

    # Recommendation Engine
    WARM_EMBEDDINGS_ON_STARTUP: bool = False

    # Optional Google Gemini API (F-04 Smart Scraper/Classifier + F-14 Career Chat)
    GEMINI_ENABLED: bool = True
    GEMINI_API_KEY: str = ""
    GEMINI_MODEL: str = "gemini-3-flash-preview"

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

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

settings = Settings()
