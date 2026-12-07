# Phase 5.1 — Backend Sub-Deliverables

**Objective:** Build the backend in four small, verifiable pieces so that you always have something working, and record how to rebuild the database from scratch.

**Status:** Submitted · **Last updated:** 2026-12-07

## Done When

- [x] SD-1 to SD-8 are Done, each with verification evidence
- [x] Every Must-Have endpoint passes in your API test collection (shown in Phase 5.2)
- [x] The runbook rebuilds the database from scratch (reset, migrate, seed) on a fresh clone
- [x] No real secrets are committed; `backend/.env.example` lists every variable

## 1. Sub-Deliverables

| SD | Scope | Done when | Endpoints | Target date | Status | Evidence |
|---|---|---|---|---|---|---|
| SD-1 | Database setup & migrations | All Phase 3.3 tables created in PostgreSQL with indexes, relationships, 25-point job attributes, Alembic migrations, cross-source deduplication schema, and seed data | none | 2026-10-18 | Done | `backend/app/models/models.py`, `backend/alembic/`, `backend/seed.py` |
| SD-2 | Authentication & authorization | Register (email/phone), login (email/phone), email OTP verification, forgot/verify-otp/reset password via Email OTP, Google/Facebook/Telegram social OAuth, token issuing, and role middleware (`user`, `admin`) | EP-02, EP-03, EP-14, EP-15, EP-22, EP-23, EP-24, EP-25, EP-26, EP-27, EP-28 | 2026-11-30 | Done | `backend/app/api/auth.py`, `social_auth_service.py`, `email_service.py`, `deps.py`, `tests/test_auth.py` |
| SD-3 | Core CRUD entities | Create/read/update/delete for the primary resources: profiles, skills, jobs, bookmarks, and recruitment sources | EP-04, EP-05, EP-06, EP-07, EP-08, EP-10, EP-11, EP-12, EP-16, EP-17 | 2026-10-18 | Done | `backend/app/api/profile.py`, `jobs.py`, `skills.py`, `saved_jobs.py`, `sources.py` |
| SD-4 | Complex business logic, modular 4-stage pipeline & AI matching | Decoupled standalone worker (`python -m app.worker`) + modular 4-stage pipeline (`app/pipeline/`: Fetch → Parse → Normalize/Link → Atomic Dedup/Save), dual-metric AI job recommendation engine (`required_skill_coverage` + `semantic_similarity` -> `ranking_score`), 3-tier cross-source dedup with anti-phishing protection & zero duplicate rows in `job_listings` | EP-01, EP-09, EP-13, EP-29, EP-30 | 2026-12-06 | Done | `backend/app/worker.py`, `backend/app/pipeline/`, `backend/app/services/matching_engine.py`, `tests/test_pipeline_modules.py`, `tests/test_four_stage_pipeline.py`, `tests/test_api_contracts.py` |
| SD-5 | Canonical Company Management & Entity Resolution | 3NF canonical `companies` and `company_aliases` tables, fuzzy/alias resolver with anti-unsafe merging, auto-linking during deduplication, endpoints EP-18 to EP-20 | EP-18, EP-19, EP-20 | 2026-11-04 | Done | `backend/app/models/models.py`, `company_resolver.py`, `api/companies.py`, `test_company_resolver.py`, `test_companies_api.py` |
| SD-6 | Universal Multi-Industry & Seniority Expansion | Catalog expanded to 50 skills across Banking, Accounting, Marketing, HR, Sales, Design, IT, Languages; universal personas (entry, mid, senior); verified multi-industry live AI matching | EP-06, EP-07, EP-09 | 2026-11-09 | Done | `backend/seed.py`, `backend/app/services/matching_engine.py`, `tests/test_jobs.py` |
| SD-7 | Bilingual Normalization & Salary/Location Pipeline | Dual-currency USD & KHR (`៛`, `រៀល`), period extraction (`hourly`, `daily`, `monthly`, `yearly`), exact single salary preservation (no 1.3x inflation), 25-province bilingual registry with unspaced Khmer containment, unknown date/location kept empty | EP-07, EP-08, EP-13 | 2026-12-06 | Done | `backend/app/pipeline/normalize.py`, `backend/app/pipeline/tools/text_rules.py`, `backend/app/services/job_classifier.py`, `tests/test_bilingual_normalization.py` |
| SD-8 | Strict 2-Role System & RBAC Security Verification | Candidate (`user`) and Administrator (`admin`) role boundary verification; candidate blocked from admin endpoints (403 Forbidden); verification of 0 employer accounts in database | EP-02, EP-03, EP-13 | 2026-11-09 | Done | `backend/app/api/deps.py`, `tests/test_roles_rbac.py` |

## 2. Implementation Notes

- **SD-1 (Database Setup & Alembic Migrations):** Tables created in PostgreSQL 16 Alpine Docker container with SQLAlchemy ORM declarative models. Managed strictly via Alembic migrations (`000000000001` baseline → `m3h4c5d6e7f8` head; no `create_all`, verified on a brand-new empty DB). Live schema contains **13 clean tables**: `users`, `profiles`, `skills`, `profile_skills`, `sources`, `companies`, `company_aliases`, `raw_scraped_jobs` (unified Bronze raw staging table with immutable `raw_text`, `match_reason`, and `processing_status`), `job_listings` (Master Clean Gold table with `source_id`, `company_id`, classification fields, contact channels, `last_seen_at`, and 5 canonical PostgreSQL `CHECK` constraints including `duplicate_of IS NULL` — 0 duplicate rows), `job_skills`, `saved_jobs`, `email_otps`, and `alembic_version`.
- **SD-2 (Authentication & Security):** Cryptographic password hashing using `bcrypt`. Stateless JWT Bearer tokens signed with HMAC-SHA256. 6-digit cryptographic Email OTP verification with live Gmail SMTP and anti-reuse protection. Role-Based Access Control (`role == "admin"`) enforced via FastAPI dependency injection.
- **SD-3 (Core CRUD Resources):** All endpoints implement Pydantic V2 request/response schema validation. Job discovery supports search by title, company, description, and filter by source (JobNet, BongThom, Khmer24, Telegram), experience level, location, and incremental sync (`since=`). Duplicate job rows are cleanly hidden from candidate discovery.
- **SD-4 (AI Engine, Auto-Scraping, Deduplication & Classification):**
  - AI engine combines explainable skill coverage with dense multilingual vector embeddings via `paraphrase-multilingual-MiniLM-L12-v2` (384-dimensional dense vectors supporting English + Khmer Unicode script).
  - Standalone worker (`backend/app/worker.py`, `SOURCES = [telegram, bongthom, jobnet]`) runs completely decoupled from FastAPI (`main.py` is API-only) via `--once`, `--rerun`, `--process-only`, or a 2-hour loop (`SCRAPER_INTERVAL_MINUTES=120`). It drives the modular 4-stage pipeline in `backend/app/pipeline/`: Stage 1 Fetch (`sources/<source>/fetch.py` + polite `tools/http.py` with `robots.txt`, delay, `429`/`503` stop, `known_ids`, `proxy=False`) → Stage 2 Parse (`sources/<source>/parse.py` returning `ParsedPost` or raising `NotAJob("image only"` / `"volunteering_not_a_job"`) → Stage 3 Normalize & Link (`normalize.py` pure + `link.py` read-only) → Stage 4 Dedup & Atomic Save (`dedup.py` + `save.py` in a single `db.begin_nested()` transaction). Admin endpoints `EP-29` and `EP-30` provide observability and on-demand processing.
  - Cross-source deduplication engine (`app/pipeline/dedup.py` + `save.py`) uses 3-tier matching (`dedup_hash` SHA-256, contact matching, and title/company fuzzy matching) with anti-phishing isolation (contacts from duplicates are never copied into the primary job). Duplicate posts never enter `job_listings` (`duplicate_of IS NULL` enforced at DB level); they are recorded in `raw_scraped_jobs` with `processing_status='duplicate'`, `processed_job_id`, and `match_reason`.
  - Hybrid Job Classification (`backend/app/services/job_classifier.py`, called from `app/pipeline/link.py`): 4-tier pipeline combining optional TypeSafe AI Jev API (`classification_source='jev'`), deterministic bilingual Python rules (`classification_source='rule'`), local `paraphrase-multilingual-MiniLM-L12-v2` zero-shot fallback (`classification_source='minilm'`), and optional online Gemini (`GEMINI_ENABLED=false` by default). Works 100% offline automatically via Rules + MiniLM. Legacy `backend/app/services/scraper.py` is kept only as a deprecated reference.
  - AI Career Chatbot (`EP-21 POST /api/v1/chat`, `backend/app/services/chat_service.py`): Bilingual Khmer + English Q&A grounded on candidate profile, skills, and MiniLM job matches, with deterministic offline fallback.
- **SD-7 (Bilingual Normalization Pipeline):** Comprehensive dual-currency parsing supporting USD and KHR (`៛`, `រៀល`), period detection (`hourly`, `daily`, `monthly`, `yearly`), and exact single salary preservation (no arbitrary 1.3x multiplier inflation). Location normalization covers all 25 Cambodian provinces/capital using substring containment for unspaced Khmer text (`\u1780`–`\u17ff`) and word-boundary matching for Latin abbreviations (`PP`, `SR`).
- **SD-8 (RBAC Enforcement & Two-Role System):** Enforces a strict two-role boundary: `user` (candidate) and `admin` (system administrator), with 0 employer accounts. Verified through automated tests (`test_roles_rbac.py`) ensuring candidates receive 403 Forbidden on administrative endpoints.

## 3. Environment & Database Migration Runbook

| Task | Command |
|---|---|
| Create the env file | `cp backend/.env.example backend/.env` |
| Start the database | `docker compose up -d db` |
| Run database migrations | `cd backend && alembic upgrade head` |
| Create tables & run seeds | `cd backend && python seed.py` |
| Reset the database | `docker compose down -v && docker compose up -d db && cd backend && alembic upgrade head && python seed.py` |
| Start the API on port 8000 | `cd backend && uvicorn main:app --reload --port 8000` |
| Run the standalone worker | `cd backend && python -m app.worker --once` (or `--rerun` / continuous loop) |
| Run core pipeline & contract tests | `cd backend && tests/venv/bin/python -m pytest -q tests/test_pipeline_modules.py tests/test_four_stage_pipeline.py tests/test_worker.py tests/test_api_contracts.py tests/test_labelling_sheet.py` |
| Export / score 100-row accuracy sheet | `cd backend && python scripts/labelling_sheet.py export --limit 100 --out labelling_sheet.csv` |
| Check health endpoint | `curl http://localhost:8000/api/v1/health` |

### Seeded Test Accounts (Local Testing Only):

| Role | Email | Password | Purpose |
|---|---|---|---|
| Admin | `admin@jobmatch.com` | `AdminPassword123!` | System admin, EP-13 scraping triggers, admin stats |
| Admin (Dev) | `rith512@gmail.com` | `12345678` | Alternate admin login |
| Candidate (Junior IT) | `dara@example.com` | `Password123!` | Test candidate with Flutter/Dart skills for AI matching |
| Candidate (Mid Marketing) | `sreymom@example.com` | `Password123!` | Test candidate with Digital Marketing/Social Media skills |
| Candidate (Senior Banking) | `bopha@example.com` | `Password123!` | Test candidate with Accounting/Banking/Finance skills |
