import logging
import threading
from contextlib import asynccontextmanager
from datetime import datetime
from pathlib import Path
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from app.core.config import settings
import app.models  # ensure all SQLAlchemy models are registered

logger = logging.getLogger(__name__)

# NOTE: Database schema is managed exclusively through Alembic migrations
# (`alembic upgrade head`). Background job scraping runs in the separate
# worker process (`python -m app.worker`), never inside the API web server.

def _warm_embeddings_background() -> None:
    """Pre-load MiniLM & active job embeddings off the startup path so the
    first /recommendations request responds in ~0.15s instead of cold-loading."""
    try:
        from app.core.database import SessionLocal
        from app.services.matching_engine import warm_job_embeddings
        with SessionLocal() as db:
            warm_job_embeddings(db)
        logger.info("Background MiniLM job embedding cache warmed.")
    except Exception as exc:
        logger.warning("Background embedding warm-up skipped: %s", exc)


@asynccontextmanager
async def lifespan(app: FastAPI):
    from app.services.auto_scraper_scheduler import auto_scraper_scheduler

    auto_scraper_scheduler.start()
    if settings.WARM_EMBEDDINGS_ON_STARTUP:
        threading.Thread(
            target=_warm_embeddings_background,
            name="minilm-warmup",
            daemon=True,
        ).start()

    try:
        yield
    finally:
        auto_scraper_scheduler.stop()

app = FastAPI(
    title=settings.PROJECT_NAME,
    openapi_url=f"{settings.API_V1_STR}/openapi.json",
    docs_url="/docs",
    lifespan=lifespan
)

# Enable CORS for Flutter mobile client
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

from app.api.auth import router as auth_router
from app.api.profile import router as profile_router
from app.api.skills import router as skills_router
from app.api.jobs import router as jobs_router
from app.api.sources import router as sources_router
from app.api.saved_jobs import router as saved_jobs_router
from app.api.recommendations import router as recommendations_router
from app.api.admin import router as admin_router
from app.api.companies import router as companies_router
from app.api.chat import router as chat_router
from app.api.events import router as events_router
from app.api.themes import router as themes_router

app.include_router(auth_router, prefix=settings.API_V1_STR)
app.include_router(profile_router, prefix=settings.API_V1_STR)
app.include_router(skills_router, prefix=settings.API_V1_STR)
app.include_router(sources_router, prefix=settings.API_V1_STR)
app.include_router(companies_router, prefix=settings.API_V1_STR)
app.include_router(jobs_router, prefix=settings.API_V1_STR)
app.include_router(saved_jobs_router, prefix=settings.API_V1_STR)
app.include_router(recommendations_router, prefix=settings.API_V1_STR)
app.include_router(admin_router, prefix=settings.API_V1_STR)
app.include_router(chat_router, prefix=settings.API_V1_STR)
app.include_router(events_router, prefix=settings.API_V1_STR)
app.include_router(themes_router, prefix=settings.API_V1_STR)

_UPLOADS_DIR = Path(__file__).resolve().parent / "uploads"
(_UPLOADS_DIR / "avatars").mkdir(parents=True, exist_ok=True)
(_UPLOADS_DIR / "banners").mkdir(parents=True, exist_ok=True)
app.mount("/uploads", StaticFiles(directory=str(_UPLOADS_DIR)), name="uploads")

_THEMES_STATIC_DIR = Path(__file__).resolve().parent / "static" / "themes"
_THEMES_STATIC_DIR.mkdir(parents=True, exist_ok=True)
app.mount("/static/themes", StaticFiles(directory=str(_THEMES_STATIC_DIR)), name="themes_static")

_ADMIN_UI_DIR = Path(__file__).resolve().parent / "admin_ui"
if _ADMIN_UI_DIR.is_dir():
    app.mount("/admin", StaticFiles(directory=str(_ADMIN_UI_DIR), html=True), name="admin_ui")

@app.get(f"{settings.API_V1_STR}/health", tags=["System"])
@app.get("/health", tags=["System"])
def health_check():
    """EP-01 Health Check Endpoint"""
    return {
        "status": "ok",
        "timestamp": datetime.utcnow().isoformat() + "Z"
    }

@app.api_route(
    f"{settings.API_V1_STR}/{{full_path:path}}",
    methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS", "HEAD"],
    include_in_schema=False,
)
def api_not_found(full_path: str):
    """Ensure unknown /api/v1/* endpoints always return JSON 404 instead of falling through to root StaticFiles."""
    raise HTTPException(status_code=404, detail="Not Found")

# Serve Admin Web Dashboard directly at `/` (e.g. https://jobmatchcambodia.app)
# Mounted last so `/api/v1/*`, `/docs`, `/health`, `/uploads`, and `/admin` take priority.
if _ADMIN_UI_DIR.is_dir():
    app.mount("/", StaticFiles(directory=str(_ADMIN_UI_DIR), html=True), name="root_ui")
else:
    @app.get("/", tags=["System"])
    def root():
        return {
            "message": "Welcome to JobMatch Cambodia API",
            "docs": "/docs"
        }
