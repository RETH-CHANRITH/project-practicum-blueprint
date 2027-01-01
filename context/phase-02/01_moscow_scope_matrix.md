# Phase 2.1 — MoSCoW Scope Matrix

**Objective:** Decide exactly what you will build, and just as importantly what you will not build. This matrix protects you from scope creep for the rest of the project.

**Status:** Submitted · **Last updated:** 2026-10-15

## Done When

- [x] Every feature has a stable ID (F-01, F-02, …), exactly one priority and a pain point
- [x] At least 3 Won't-Have items are listed

## 1. Priority Rules

| Priority | Rule |
|---|---|
| Must-Have | Without it, the core journey cannot be demonstrated at the defense. |
| Should-Have | Important, but the app still works without it. Built only once all Must-Haves are done. |
| Could-Have | Nice to have (visual polish, extras). Only if time remains. |
| Won't-Have | Explicitly out of scope for this project. Becomes "future work" in your thesis. |

## 2. MoSCoW Matrix

IDs never change. If a feature changes priority, change the Priority column and note it in Section 3.

| ID | Feature | Priority | Pain point | Why this priority |
|---|---|---|---|---|
| F-01 | User Registration & Login (email + password) | Must | PP-01 | Without an account the system cannot store a profile or compute a match score |
| F-02 | User Profile (skills, education, experience, preferred role, preferred location) | Must | PP-04 | Profile data is the input to AI matching; without it the core AI feature cannot run |
| F-03 | Job Aggregation from at least 2 external sources | Must | PP-01 | Aggregation is the entire value proposition; one source is just a normal job app |
| F-04 | Data Cleaning & Normalization pipeline (title standardization, deduplication) | Must | PP-02, PP-03 | Without this, aggregated data is noisy and the match score is inaccurate |
| F-05 | Job Search with keyword and basic filters (title, location, job type) | Must | PP-01, PP-02 | Core job-discovery feature required for the defense demo |
| F-06 | Job Detail view with application link to original source | Must | PP-01 | Users must be able to act on a listing; without a link the app is a dead end |
| F-07 | AI Job Matching — match score (%) per listing based on user profile skills | Must | PP-04 | The AI feature is the project's key differentiator and must be demonstrated at defense |
| F-08 | Personalized Job Recommendations feed (ranked by match score) | Must | PP-04 | Directly demonstrates the AI output to the user; required for defense demo |
| F-09 | Saved Jobs (bookmark a listing) | Should | PP-01 | Useful for the user flow but the app still works without it |
| F-10 | CV / Resume file upload on profile | Should | PP-04 | Enriches matching data, but skill-tag matching works without it |
| F-11 | Advanced filters (salary range, experience level, date posted) | Should | PP-02 | Improves search quality; core search still works without these extra filters |
| F-12 | Push notifications for new matching jobs | Could | PP-01 | Nice engagement feature; not needed to demonstrate core functionality |
| F-13 | AI explanation of match result ("You match because…") | Could | PP-04 | Makes the AI more transparent; match score alone is sufficient for the defense |
| F-14 | AI Career Chatbot (bilingual Q&A via Gemini using profile & MiniLM matches) | Could | PP-04 | Added as optional secondary AI alongside MiniLM (`EP-21 POST /api/v1/chat`) |
| F-15 | Automated CV generation | Won't | — | Out of scope; requires a separate document-generation subsystem |
| F-16 | Company profile pages | Won't | — | Not necessary for job aggregation; significantly increases scope |
| F-17 | In-app job application (apply without leaving the app) | Won't | — | Requires partnerships with job sources; applying via external link is sufficient |

## 3. Scope Changes

After this phase, scope is frozen so you can focus on building. Changes are still possible: agree each one with your advisor and note it here.

| Date | Change | Why |
|---|---|---|
| 2026-10-23 | Added Email OTP verification (EP-14: POST /api/v1/auth/otp/send, EP-15: POST /api/v1/auth/otp/verify) | Enhanced candidate verification and passwordless flow with 6-digit Email OTP |
| 2026-10-23 | Expanded JobListing schema with 7 recommended attributes (work_arrangement, salary_period, dedup_hash, etc.) | Enriched job discovery, deduplication, and candidate matching pipeline |
| 2026-11-02 | Extended F-04 (Data Cleaning & Normalization) to include TypeSafe AI Jev-powered job classification: `job_category`, `job_subcategory`, `job_level` fields with hybrid Python fallback strategy. Added 4 new additive columns to `job_listings`. New service: `backend/app/services/job_classifier.py`. Does not modify recommendation engine. | Academic advisor recommendation to improve structured job classification for thesis defense |
| 2026-11-28 | Enhanced `F-04` (Smart Scraper & Classifier) with optional online Gemini (`gemini-3-flash-preview`) rescue for weak/`Unknown` Khmer & English scrapes while keeping deterministic rules + local MiniLM intact offline; upgraded `F-14` (AI Career Chatbot, `Won't` -> `Could`) via `EP-21 POST /api/v1/chat` grounded on candidate profile and MiniLM job matches. | Student enhancement adding bilingual Gemini capabilities alongside local MiniLM without replacing existing offline AI |
| 2026-11-29 | Extended `F-01` (User Registration & Login) to store optional unique normalized `phone_number` on `users` and accept email **or** phone number at login (`EP-02`, `EP-03`) | Student mobile enhancement enabling Cambodian phone number registration and sign-in alongside email |
| 2026-11-30 | Extended `F-01` (User Registration & Login) with real OAuth social authentication for **Google, Facebook, and Telegram** (`EP-22` to `EP-25`), adding `auth_provider`, `google_id`, `facebook_id`, `telegram_id`, `telegram_username`, and nullable `email` / `password_hash` on `users` | Student mobile enhancement enabling fast 1-tap candidate onboarding and sign-in via Google, Facebook, or Telegram |
| 2026-11-30 | Extended `F-01` (User Registration & Login) with **Forgot Password & Password Reset** via 6-digit Email OTP (`EP-26 POST /api/v1/auth/password/forgot`, `EP-27 POST /api/v1/auth/password/reset`) accepting registered email or phone number | Essential account recovery flow for candidates using email/phone + password sign-in |
| 2026-12-11 | Refactored `F-03` & `F-04` into a single 4-stage re-runnable pipeline (`app/pipeline/`: Connect → Parse → Normalize & Link → Dedup & Save) run by a standalone worker (`python -m app.worker`, default 15-min interval) with plug-in sources (`telegram`, `bongthom`, `jobnet`, generic `web`, and authorized `linkedin`); removed legacy `scraper.py`, `raw_processor.py`, `raw_staging.py`, and `scheduler.py`; routed `EP-13` / `EP-30` through the same pipeline; isolated `pytest` onto a throwaway test DB. | Architecture review alignment: eliminate dual ingestion routes, keep raw rows immutable and re-runnable, separate scraping from the FastAPI web server, and ensure Alembic-only schema management |
| 2026-12-15 | Added lightweight **Admin Web Dashboard** (`GET /admin`, static modular UI in `backend/admin_ui/`) strictly for the existing `admin` pipeline-management role (`user` / `admin` 2-role scope preserved — no employer/recruiter portal, zero new DB tables). Reuses existing tested endpoints (`EP-03`, `EP-13`, `EP-21`, `EP-29`, `EP-30`, `GET /api/v1/admin/stats`, `GET /api/v1/jobs`, `GET /api/v1/sources`). | Visual monitoring and one-click management of the 4-stage ingestion pipeline, Raw Queue, Job Sources, and AI Pipeline Assistant for thesis defense demos |
| 2026-12-16 | Extended **Admin Web Dashboard** with full admin-only CRUD, automation, and real-time SSE push (`EP-31`–`EP-44`, zero new DB tables / zero schema migrations): Job Listing Edit (`EP-38`), Hide/Trash/Undo Restore (`EP-31`/`EP-32`/`EP-43`), Normalized Skills Add/Delete (`EP-34`/`EP-37`), User Role & Delete control with self-account protection (`EP-33`/`EP-39`/`EP-40`), Raw Queue single-row Retry ETL + diagnostics (`EP-41`), persistent Auto-Scraper & Schedule with custom source auto-save/removal (`EP-35`/`EP-36`/`EP-42`), structured multi-source JD formatter, and `<100ms` real-time Server-Sent Events push (`EP-44`) with animated live updates. | Completes full real-time production control for the `admin` role while keeping the strict 2-role (`user`/`admin`) scope and Alembic schema untouched |
| 2026-12-21 | Post-advisor-review upgrades to `F-03` & `F-04` (zero DB schema changes): (1) Added **Monid LinkedIn Cambodia** connector (`crawl4ai /linkedin/jobs`) with village mis-geocoding filter, AI-training spam exclusion, newest `(title, company)` dedup, and 4-hour cooldown; (2) Upgraded **Telegram pipeline** across **10 individual official Cambodian channels** (rendered individually in Admin Dashboard, never merged) with bilingual Khmer+English parsing, Hybrid Vision poster OCR (`TELEGRAM_AI_MODE=hybrid`), honest `NULL` optional fields, promo-bot exclusion, and strict non-job rejection (scholarships, exchange programs, fellowships, contests, free workshops); (3) Replaced legacy Jev/`qwen3-8b` with **Groq `qwen/qwen3.8-27b`** (Primary LLM + Vision) + **`gemini-3-flash-preview`** (Backup) while preserving **Local Bilingual Rules** & **MiniLM/BGE-M3** Matching Engine; (4) Added structured bullet-point rejection diagnostics in Admin Raw Queue and PostgreSQL `VARCHAR` truncation safety in Stage 4b `save.py`. | Advisor Sopheak's post-meeting recommendations to improve Cambodia LinkedIn coverage, Telegram data quality/transparency, and bilingual AI classification accuracy |
| 2026-12-23 | Admin Dashboard & Pipeline Operations polish (`F-03` / `F-04` / Admin UI, zero DB schema changes): (1) Tightened Stage 2/3c quality gate (rejects CV promos, NGO tenders/RFPs, Career Center banners, broken fragments, and company-only titles; accepts verified external portal summary cards and triggers Hybrid AI Vision on generic corporate banners like `WE'RE HIRING \| CHIP MONG SUPERMARKET`); (2) Removed retired `@BongThomCom` Telegram channel (keeping BongThom Web Portal intact); (3) Added **EP-45** (`POST /api/v1/admin/raw-jobs/retry-batch`) + Raw Queue one-by-one, multi-select, and Select All batch retry UI; (4) Added **Scrape Feed** chronological timeline page (`Today` / `Yesterday` / exact Date & Time + dynamic per-day source counts & calendar picker); (5) Upgraded Admin UI with full Desktop/MacBook/Tablet/Mobile responsive layout, dynamic auto-updating Left → Right topbar source logo stream, and 60fps Light ↔ Dark View Transition optimization. | Operational efficiency for inspecting daily scraped vacancies by source/time, re-processing rejected raw posts in batches after parser improvements, and cross-device admin usability |
| 2027-01-01 | Added **EP-46** (`GET /api/v1/themes` + `/static/themes/*`) for ABA-style On-Demand Downloadable Cambodian Cultural & Lifestyle Theme Packs (`Khmer Heritage`, `Bon Om Touk`, `Pchum Ben`, `Golden Land`, `Khmer New Year`, `Retro Phnom Penh`, `Dots`) with Mini-Phone live preview cards, local offline caching, and strictly per-user Appearance Studio (zero DB schema changes). | Enhances Cambodian cultural localization and personalization while keeping initial mobile app binary lightweight via on-demand theme asset downloads |
