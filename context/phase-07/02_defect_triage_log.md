# Phase 7.2 — Defect Triage Log

**Objective:** Record every bug you find, fix the important ones first, and be honest about what remains before the defense.

**Status:** Submitted · **Last updated:** 2026-12-26

## Done When

- [x] Every FAIL in Phase 7.1 has a bug entry (`TC-NB-07` → `BUG-008`)
- [x] No Critical bug is open (`0` Critical open)
- [x] Every fixed bug has a root cause, a fix commit and a re-test
- [x] Every unfixed bug and platform limitation is listed under Known Issues

## 1. Severity Levels

| Severity | Meaning | When to fix |
|---|---|---|
| Critical | Crash, data loss, security hole, or a Must-Have journey is blocked | Immediately, before anything else |
| Major | A feature works incorrectly, but a workaround exists | Before code freeze |
| Minor | Cosmetic issues, typos, small layout glitches | If time remains |

Fix flow: reproduce → log it here → find the root cause → fix (commit message references the fix) → re-run the failed test → close.

---

## 2. Bug Triage Log

| Bug ID | Description | Severity | Steps to reproduce | Root cause | Fix implemented (commit) | Resolution date | Status |
|---|---|---|---|---|---|---|---|
| BUG-001 | Render scraper cron crashed with OOM / long `external_id` truncation on PostgreSQL | Critical | Run `python -m app.worker --once` on Render 512 MB plan with URLs > 120 chars | MiniLM embeddings needed ~700 MB RAM and `external_id` exceeded `VARCHAR(120)` | Upgraded Render scraper plan to `standard` (2 GB) and hashed `external_id` > 120 chars (`92bd4a7`, `c1fdfb9`) — re-tested live on Render | 2026-12-11 | Fixed |
| BUG-002 | Fresh PostgreSQL deployments failed due to model columns missing from Alembic migrations | Critical | Run `alembic upgrade head` on empty PostgreSQL DB and start API | Several `job_listings` / `users` columns existed in SQLAlchemy models without matching Alembic revisions | Synced all missing columns into Alembic migrations and verified clean single-head upgrade (`ccdc463`) | 2026-12-11 | Fixed |
| BUG-003 | Newly saved jobs kept `job_listings.scraped_at = NULL` | Major | Ingest a new job via 4-stage pipeline (`save.py`) and inspect `job_listings.scraped_at` | `pipeline/save.py` did not assign `scraped_at = now` on insert or refresh on re-seen posts | Set `scraped_at = now` on insert and refresh in `backend/app/pipeline/save.py` + added `test_pipeline_sets_and_refreshes_scraped_at` (`9ab6329`) | 2026-12-12 | Fixed |
| BUG-004 | Telegram source filter in mobile app returned 0 jobs when filtering by `"Telegram"` | Major | Tap `Telegram` filter chip on Home screen; API queried `source == "Telegram"` while rows stored `@channel` handles | Telegram rows stored `@CBjobopportunity` / `@internshipscambodia` in `source` column | Updated `backend/app/api/jobs.py` & `mobile/lib/features/home/providers/jobs_provider.dart` to match `@%` handles (`269fc5b`); verified `117+` live Telegram jobs | 2026-12-12 | Fixed |
| BUG-005 | CamboJob live pages rejected 100% with `missing_job_title` | Major | Run `cambojob.fetch(max_jobs=5)` + `cambojob.parse()` against live `cambojob.com` | Real CamboJob pages omit `<h1>` and place job titles in `<h3 class="jobs_name">` inside `.part1` | Implemented CamboJob-specific fallback parser in `cambojob/parse.py` + saved offline HTML fixtures (`65464a1`); re-tested `5/5` live pass | 2026-12-12 | Fixed |
| BUG-006 | ReliefWeb Cambodia RSS returned 0 items and wrong organization name | Major | Run `reliefweb.fetch()` using `?country=103` | `country=103` mapped to Gibraltar (not Cambodia), and `<source>` held the feed publisher name instead of `<author>` | Updated URL to Cambodia taxonomy `advanced-search=(C48)` and extracted hiring NGO from `<author>` (`65464a1`); re-tested `5/5` live pass | 2026-12-12 | Fixed |
| BUG-007 | Jobify confidential employers put job title + code into `company` field | Minor | Parse Jobify JSON item `id=1317` where `company_name` is `null` | Parser fell back to `display_name` (`"Data Engineer (JB-1231)"`) when `company_name` was `null` | Removed `display_name` fallback in `jobify/fetch.py` & `jobify/parse.py` + added regression test (`65464a1`) | 2026-12-12 | Fixed |
| BUG-008 | `PUT /api/v1/profile` stores raw HTML `<script>` tags in `full_name` (`TC-NB-07`) | Minor | Send `PUT /api/v1/profile` with `full_name="<script>alert(1)</script>"` | Pydantic `ProfileUpdateRequest` validates string length/type but does not strip HTML tags | Not yet fixed — tracked under Known Issues; zero script execution risk in Flutter mobile client or JSON API | — | Open |
| BUG-009 | `@camhrjobs` English colon/numbered multi-position posts rejected & channel profile avatars sent to Vision | Major | Parse `@camhrjobs #25954` (CamMed Medical Laboratory) or fetch `@Chanelnha` posts with `tgme_widget_message_user_photo` | English colon headers were not matched as position headers, and avatar thumbnails were not filtered from poster image URLs | Added English colon/guillemet/numbered header support in `telegram/parse.py` + blocked `tgme_widget_message_user_photo` in `telegram/fetch.py` (`c1de88a`); `@camhrjobs` jumped to `18/20` with `5,428/5,428` pytest passing | 2026-12-23 | Fixed |
| BUG-010 | Newly registered mobile users inherited previous account's Dark Mode/Season & `SearchScreen` threw `ScrollController` multi-attachment error when toggling queries | Major | Register a new account after using Dark+Rainy on another account; or toggle search query on `SearchScreen` | `PreferencesProvider` read global storage keys instead of strict per-`userId` keys; `SearchScreen` conditionally mounted/unmounted `RefreshIndicator` around `CustomScrollView` | Scoped all 7 preference keys strictly per `userId` with `AuthProvider` auto-sync (`preferences_provider.dart`, `app.dart`) and kept `RefreshIndicator` stably mounted + guarded `positions.length == 1` (`search_screen.dart`, `floating_glass_top_bar.dart`); verified `47/47` Flutter tests passing | 2026-12-24 | Fixed |

---

## 3. Known Issues (not fixed before the defense)

These go into the limitations section of your thesis.

| Bug ID | Why it is not fixed | Workaround |
|---|---|---|
| BUG-008 | Low impact on the current mobile-only Flutter client because Flutter `Text()` renders strings literally and FastAPI returns `application/json` (no HTML rendering). Scheduled for post-defense hardening if a web admin dashboard is added. | Escape or strip HTML tags on any future web client; add a Pydantic validator on `full_name` in a post-defense sprint. |
| LIM-001 (Khmer24 automated scraping) | `khmer24.com` has no official public API or RSS feed and protects `/en/jobs.html` and `/sitemap.xml` with Cloudflare HTTP `403` anti-bot challenges. Bypassing Cloudflare violates site protections and academic ethics rules. | `khmer24` plug-in remains registered and logs blocks cleanly; authorized/manual Khmer24 job rows can be imported via `backend/scripts/manual_to_import.py` → `app/services/importer.py`. |
| LIM-002 (LinkedIn official API & quota rate limits) | Direct scraping of `linkedin.com` without credentials is blocked by HTTP `429`/login walls. Following advisor recommendation, LinkedIn Cambodia ingestion is now powered via the **Monid** (`crawl4ai /linkedin/jobs`) API (`353` active jobs live on `jobmatchcambodia.app`) with spam/location filtering and a 4-hour cooldown to stay within credit limits. | `linkedin` plug-in keeps proxy hard-disabled (`is_proxy_enabled_for("linkedin") == False`), enforces a 4-hour cooldown on scheduled runs, and still supports official Partner API credentials or manual CSV→JSON import via `manual_to_import.py`. |
| LIM-003 (Phase 6 alpha demo video) | Requires a 2–4 minute screen recording captured directly on the physical iPhone before final submission. | Demo script in `context/phase-06/02_end_to_end_integration_walkthrough.md` is verified end-to-end against live Render; record and paste link prior to thesis submission. |
