# AI-Assisted Job Aggregator Mobile Application

Bachelor of Computer Science — Individual Capstone

| | |
|---|---|
| Student | RETH CHAN RITH — E2 |
| Advisor | Sopheak |
| Term | Year 4, Semester 1 — 2026 |
| Pitch | Cambodian job seekers struggle to find and compare vacancies across multiple platforms, so this app aggregates listings from multiple sources, normalizes the data, and uses AI to match each job to the user's skill profile. |

First time here? Read the guide: [template/README.md](template/README.md)

## Progress

Update this section whenever you work on a phase. Your advisor reads it to follow your progress.

| | |
|---|---|
| Now working on | Phase 7 — QA, Bug Fixes & Test Report complete (`22/23` executed QA cases passing = `95.7%`, `2` device tests pending `[STUDENT INPUT]` re-verification; `5,348/5,348` backend pytest & `24/24` Flutter widget tests passing; `0` Critical/Major open bugs; full Admin Web Dashboard served at `/` and `/admin` with `EP-31`–`EP-44`, `<100ms` real-time Server-Sent Events push (`EP-44`) with animated live updates, Light/Dark Mode with Milky Way starfield & spinning Earth, live Admin AI analytics, Job Listing Detail & Edit (`EP-08`/`EP-38`) with structured description formatter, Active/Hidden/Trash Undo Restore (`EP-31`/`EP-32`/`EP-43`), User role/delete control (`EP-39`/`EP-40`), Raw Queue Retry ETL (`EP-41`), and interactive Auto-Scraper & Schedule (`EP-35`/`EP-36`/`EP-42`) strictly for the existing `admin` role; 24/7 Render Cloud deployment live at `https://jobmatchcambodia.app` (Render origin `https://jobmatch-api-dasu.onrender.com`) with PostgreSQL 18, Alembic `o5j6e7f8g9h0`, and 2-hour cron `jobmatch-scraper` across 10 registered plug-in sources — 8 live automated + 2 compliant/manual-import). Ready for Phase 8 — Final Report & Defense! |
| Blockers | None |
| Last updated | 2026-12-16 |

| Phase | Planned due | Status | Submitted on |
|---|---|---|---|
| 1. Domain & Problem Teardown | 2026-10-17 | Submitted | 2026-10-15 |
| 2. Scope, Logic & MoSCoW | 2026-10-17 | Submitted | 2026-10-15 |
| 3. Architecture, ERD & API Planning | 2026-10-24 | Submitted | 2026-10-18 |
| 4. UI/UX & Figma Design | 2026-10-24 | Submitted | 2026-10-19 |
| 5. Backend Core & API Implementation | 2026-10-24 | Submitted | 2026-10-19 |
| 6. Frontend Client & Integration | | In progress (pending demo video) | |
| 7. QA, Bug Fixes & Test Report | | Submitted | 2026-12-13 |
| 8. Code Freeze, Final Report & Defense | | Not started | |

Status values: Not started · In progress · Submitted · Rework needed

## Links

| Item | Link |
|---|---|
| Live Render API (24/7) | [JobMatch Cloud API Docs](https://jobmatchcambodia.app/docs) (`https://jobmatchcambodia.app/api/v1`) |
| Admin Dashboard | [Live Admin Dashboard](https://jobmatchcambodia.app) (also `/admin`, local: `http://localhost:8000`) |
| Figma file | [Figma Design Canvas](https://www.figma.com/design/WzpxtrgeDvPQbwbw0XwyFt/MATCH-JOB?node-id=0-1&t=hzv0ZKwELP0s4A3C-1) |
| Figma prototype | [Figma Interactive Prototype](https://www.figma.com/proto/WzpxtrgeDvPQbwbw0XwyFt/MATCH-JOB?node-id=0-1&t=hzv0ZKwELP0s4A3C-1) |
| Interactive ERD | [Interactive Database ERD Canvas](https://claude.ai/artifact/L3Acd5cYvVLHfjumXQkZ3P) |
| pgAdmin 4 (Teacher) | http://localhost:5050 (`chanrith@jobmatch.com` / `chanrith_1280`) |
| Adminer Web UI (Mine) | http://localhost:8080 (`chanrith_db` / `chanrith_1280`) |
| Alpha demo video | |
| Thesis | |
| Defense slides | |

## How to Run

```bash
# 1. Start the PostgreSQL database
docker compose up -d db

# 2. Install backend dependencies & configure env
cd backend && pip install -r requirements.txt
cp .env.example .env

# 3. Build / upgrade database schema via Alembic (works from empty DB -> o5j6e7f8g9h0)
alembic upgrade head

# 4. Start the FastAPI API server (port 8000 — serves app only, never scrapes)
uvicorn main:app --reload --port 8000

# 5. Run the standalone 4-stage job worker (separate process — once for demo, --rerun for rules, or loop every 2h)
python -m app.worker --once
# python -m app.worker --rerun
# python -m app.worker

# 6. Run automated tests (fresh DB via tests/conftest.py + offline samples in tests/samples/)
tests/venv/bin/python -m pytest -q tests/test_pipeline_modules.py tests/test_four_stage_pipeline.py tests/test_worker.py tests/test_api_contracts.py tests/test_labelling_sheet.py

# 7. Export / score 100-row real-post accuracy labelling sheet
python scripts/labelling_sheet.py export --limit 100 --out labelling_sheet.csv
# python scripts/labelling_sheet.py score --csv labelling_sheet.csv
```

## Repository Layout

| Path | Contents |
|---|---|
| `template/` | Guide and phase templates from the advisor (do not edit) |
| `context/` | My completed phase documents and evidence |
| `backend/` | Backend code |
| `mobile/` | Flutter mobile app code |
| `api-specs/` | API test collection |
| `AGENTS.md` | Instructions for AI coding assistants |
