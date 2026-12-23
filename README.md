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
| Now working on | Phase 6–7 — Backend, ETL Pipeline & Admin Dashboard live on `https://jobmatchcambodia.app` (commit `90c853e`): **Monid LinkedIn Cambodia** (`crawl4ai /linkedin/jobs` with village/AI-gig spam filters & 4h cooldown), **10 individual official Cambodian Telegram channels** with **Hybrid Vision poster OCR** (Groq `qwen/qwen3.8-27b` primary + `gemini-3-flash-preview` backup, multi-role poster & generic-banner rescue, strict non-job/tender/scholarship rejection) + **Local Bilingual Rules** & **MiniLM/BGE-M3** Matching Engine; **Raw Queue One-by-One & Batch Retry (`EP-45`)** with structured rejection diagnostics; new **Scrape Feed** chronological timeline (`Today` / `Yesterday` / exact Date & Time + dynamic per-day source counts); **Full Responsive Admin UI** (Desktop, MacBook, Tablet, Mobile) with **dynamic Left → Right topbar source logo stream** and **60fps Light ↔ Dark transition** (`5,403+` backend pytest & `25/25` Flutter widget tests passing; `0` Critical/Major bugs). |
| Blockers | None |
| Last updated | 2026-12-23 |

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
