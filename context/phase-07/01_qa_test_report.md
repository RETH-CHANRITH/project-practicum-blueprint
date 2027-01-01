# Phase 7.1 — QA Test Report

**Objective:** Produce the evidence that your system works, and where it does not. This report becomes the Testing & Evaluation chapter of your thesis.

**Status:** Submitted · **Last updated:** 2027-01-01

## Done When

- [x] Every Must-Have feature (F-01–F-08) and journey (UJ-01–UJ-08) has at least one functional test
- [x] Sections 2 and 3 contain at least 10 tests combined (13 tests: 7 negative/boundary + 6 security)
- [x] At least 3 device or screen configurations are tested (`TC-DEV-01` physical iPhone 11 Pro Max `RITH`, `TC-DEV-02` iPhone 17 Pro Max Simulator + Pixel 10 Pro XL Android Emulator, `TC-DEV-03` `52/52` Flutter widget tests)
- [x] Every FAIL links to a bug ID in Phase 7.2 (`TC-NB-07` → `BUG-008`)
- [x] The metrics add up (`25 total = 24 passed + 1 failed`; `96.0%` pass rate)

## Test Environment

| Item | Value |
|---|---|
| Commit tested | `a7671d8` (`origin/main`) + verified local pipeline (`aseanworks`, `cambojob`, `reliefweb` API v2, Telegram parser edge-case fixes) & `58/58` API spec updates |
| Backend and database | Python 3.9 (local venv), FastAPI `TestClient`, SQLAlchemy 2.x, Alembic (`q7l8g9h0i1j2`), **isolated in-memory SQLite (`tests/conftest.py`)** for Sections 1–3 + live smoke verification on `https://jobmatchcambodia.app` (`1,157+` active jobs) |
| Client build | Flutter 3.x (Dart), physical iPhone 11 Pro Max (`RITH`, iOS 27.0.1, `--release`), iPhone 17 Pro Max Simulator (iOS 27.0), Pixel 10 Pro XL Android Emulator, and Flutter widget test harness (`flutter test`) |
| Automated suites | Backend `pytest`: `5,442 passed, 0 failed` (`tests/`); Mobile `flutter analyze`: `0 issues`, `flutter test`: `52 passed, 0 failed` (`mobile/test/`) |
| Test dates | 2026-12-12 to 2027-01-01 |

---

## Section 1: Functional / Happy Path Tests

> **Note:** Sections 1–3 were executed against FastAPI `TestClient` backed by an isolated in-memory SQLite test database (`tests/conftest.py`), not against live Render PostgreSQL.

| ID | Test case | Input data | Expected result | Actual result | Status |
|---|---|---|---|---|---|
| TC-FN-01 | User Registration (`F-01`, `UJ-01`) | `POST /api/v1/auth/register` with `email="dara@example.com"`, `password="Password123!"`, `full_name="Dara Sok"` | HTTP `201 Created` returning `user_id`, `email`, `role`, and JWT `token` | HTTP `201` returned `keys=['user_id', 'email', 'phone_number', 'role', 'auth_provider', 'token']` | PASS |
| TC-FN-02 | User Login (`F-01`, `UJ-01`) | `POST /api/v1/auth/login` with `email="dara@example.com"`, `password="Password123!"` | HTTP `200 OK` returning a signed JWT `access_token` | HTTP `200` returned valid JWT (`token_len=119`) | PASS |
| TC-FN-03 | Complete User Profile & Skills (`F-02`, `UJ-02`) | `PUT /api/v1/profile` with `preferred_role="Mobile Developer"`, `preferred_location="Phnom Penh"`, `experience_level="entry"`, `skills=["Flutter", "Dart", "Firebase"]` | HTTP `200 OK` persisting 3 skills and preferred location `"Phnom Penh"` | HTTP `200` returned `skills=3`, `preferred_location="Phnom Penh"` | PASS |
| TC-FN-04 | Multi-Source 4-Stage Pipeline & Deduplication (`F-03`, `F-04`) | Run `Connect → Parse → Normalize & Link → Dedup & Save` across `linkedin` (Monid), `telegram` (10 channels + Hybrid Poster Vision & DOCX/PDF extraction), `cambojob`, `aseanworks`, `camhr`, `jobify`, `reliefweb` (RSS + API v2), `bongthom`, `jobnet` + `test_dedup.py` | Valid jobs normalized with preserved posted dates, empty unknowns (`None`), and cross-source duplicates merged atomically | Live fetch+parse succeeded across active sources (`1,157+` active live jobs on production + verified live `cambojob` & `aseanworks` scraping); `5,442/5,442` backend tests passed | PASS |
| TC-FN-05 | Job Search & Location Filter (`F-05`, `UJ-03`) | `GET /api/v1/jobs?search=Flutter&location=Phnom+Penh` | HTTP `200 OK` returning matching Flutter listing in Phnom Penh | HTTP `200` returned `total=1`, first title `"Flutter Mobile Developer Intern"` | PASS |
| TC-FN-06 | Job Detail with Original Application Link (`F-06`, `UJ-04`) | `GET /api/v1/jobs/{id}` for seeded Jobify listing | HTTP `200 OK` with full metadata and clickable `application_url` | HTTP `200` returned `application_url="https://jobify.works/jobs/1001"` | PASS |
| TC-FN-07 | AI Match Score & Personalized Recommendations (`F-07`, `F-08`, `UJ-05`, `UJ-06`) | `GET /api/v1/recommendations` as user with skills `["Flutter", "Dart", "Firebase"]` | HTTP `200 OK` ranking Flutter role #1 with high match score above Marketing role | HTTP `200` returned `count=2`, top match `("Flutter Mobile Developer Intern", 100)` | PASS |
| TC-FN-08 | Save & Retrieve Bookmarked Job (`F-09`, `UJ-07`) | `POST /api/v1/saved-jobs/{id}` followed by `GET /api/v1/saved-jobs` | HTTP `201 Created` then HTTP `200 OK` listing 1 saved job | HTTP `201` then HTTP `200` with `saved_count=1` | PASS |
| TC-FN-09 | Filter Jobs by Job Type & Category (`F-05`, `F-11`, `UJ-08`) | `GET /api/v1/jobs?job_type=part_time&job_category=Marketing` | HTTP `200 OK` returning only Part-Time Marketing jobs | HTTP `200` returned `total=1`, first title `"Part-Time Marketing Coordinator"` | PASS |

---

## Section 2: Negative & Boundary Tests

| ID | Test case | Input data | Expected result | Actual result | Status |
|---|---|---|---|---|---|
| TC-NB-01 | Duplicate Email Registration (`UJ-01` edge case) | `POST /api/v1/auth/register` with already-registered `dara@example.com` | HTTP `409 Conflict` with clear error message | HTTP `409` `{"error": {"code": "CONFLICT", "message": "Email is already registered in the system"}}` | PASS |
| TC-NB-02 | Invalid Email Format | `POST /api/v1/auth/register` with `email="not-an-email"` | HTTP `422 Unprocessable Entity` rejecting malformed email | HTTP `422` validation error returned | PASS |
| TC-NB-03 | Password Below Minimum Length | `POST /api/v1/auth/register` with `password="123"` | HTTP `422 Unprocessable Entity` (`string_too_short`) | HTTP `422` rejected (`string_too_short` on `body.password`) | PASS |
| TC-NB-04 | Pagination Limit Boundaries (Below Min & Above Max) | `GET /api/v1/jobs?limit=0` and `GET /api/v1/jobs?limit=1000` | HTTP `422 Unprocessable Entity` for both out-of-range limits | HTTP `422` for `limit=0` and HTTP `422` for `limit=1000` | PASS |
| TC-NB-05 | Non-Existent Job ID Lookup | `GET /api/v1/jobs/999999` | HTTP `404 Not Found` with structured error body | HTTP `404` `{"error": {"code": "NOT_FOUND", "message": "Job listing with ID 999999 not found"}}` | PASS |
| TC-NB-06 | SQL Injection Probe in Job Search | `GET /api/v1/jobs?search=' OR 1=1 --` | HTTP `200 OK` returning `0` rows (parameterized SQLAlchemy query; no table dump or 500 error) | HTTP `200` returned `total=0`; database unaffected | PASS |
| TC-NB-07 | Stored XSS Payload in Profile Name | `PUT /api/v1/profile` with `full_name="<script>alert(1)</script>"`, `preferred_role="Mobile Developer"` | Backend strips/rejects raw `<script>` tags before storage | HTTP `200` stored raw string `"<script>alert(1)</script>"` (safe in Flutter `Text()` and JSON API, but unsanitized for future HTML/web clients) | FAIL (BUG-008) |

---

## Section 3: Authentication & Security Boundary Tests

| ID | Test case | Input data | Expected result | Actual result | Status |
|---|---|---|---|---|---|
| TC-SEC-01 | Protected Route Without Token | `GET /api/v1/profile` with no `Authorization` header | HTTP `401 Unauthorized` | HTTP `401` returned | PASS |
| TC-SEC-02 | Protected Route With Expired JWT | `GET /api/v1/profile` with JWT expired 10 minutes ago | HTTP `401 Unauthorized` | HTTP `401` returned | PASS |
| TC-SEC-03 | Protected Route With Malformed JWT | `GET /api/v1/profile` with `Authorization: Bearer invalid.token.here` | HTTP `401 Unauthorized` | HTTP `401` returned | PASS |
| TC-SEC-04 | Non-Admin Access to Admin Endpoint | `POST /api/v1/admin/scrape` with standard user JWT (`role="user"`) | HTTP `403 Forbidden` | HTTP `403` `{"error": {"code": "FORBIDDEN", "message": "Admin privileges required to perform this action"}}` | PASS |
| TC-SEC-05 | Cross-User Resource Isolation | User B (`sreymom@example.com`) sends `DELETE /api/v1/saved-jobs/{job_id}` for User A's saved job | HTTP `404 Not Found` (or `403`); User A's saved job remains intact | HTTP `404` returned; User A still has `saved_count=1` | PASS |
| TC-SEC-06 | Password / Hash Non-Disclosure | Inspect JSON bodies of `/auth/register`, `/auth/login`, `/auth/me`, and `/profile` | Plaintext password and `password_hash` never appear in any response | `password_or_hash_leaked=False` across all 4 endpoints | PASS |

---

## Section 4: Device & Responsive Compatibility

| ID | Device / emulator | OS version | Resolution | Orientation | Screens tested | Status |
|---|---|---|---|---|---|---|
| TC-DEV-01 | Physical iPhone 11 Pro Max (`RITH`, wireless `--release` `39.1 MB`) | iOS 27.0.1 | `1242 × 2688` (`414 × 896 pt`) | Portrait | Home, Explore/Search, AI Recommendations, Saved Jobs, Profile (Light/Dark, Snow/Rainy/Dry, Angkor Sunrise & Angkor Twilight covers), Job Detail, Status Bar contrast | PASS |
| TC-DEV-02 | iPhone 17 Pro Max Simulator & Pixel 10 Pro XL Android Emulator | iOS 27.0 / Android | `1320 × 2868` / `1344 × 2992` | Portrait | Auth & New-User Registration isolation, Home, Explore/Search, AI Recommendations, Saved Jobs, Job List, Job Detail dynamic floating top bar, Dark & Light Mode | PASS |
| TC-DEV-03 | Flutter Widget Test Harness (`flutter test`, `52/52` tests) | macOS host test runner | Default `flutter test` surface | N/A (headless widget harness) | Splash, Onboarding, Auth Validators, Password Recovery, 4-Step Profile Setup, Main Navigation, Suggested Jobs Deck gestures, Filter Bottom Sheet `+ More`, Job Detail CTA, Real-Time SSE & Background Alerts, SnowCapOverlay & SeasonAtmospherePainter, Angkor Profile Covers, Per-User Preferences isolation | PASS |

---

## Test Metrics Summary

Pass rate (executed) = Passed ÷ (Passed + Failed) × 100.

| Section | Total | Passed | Failed | Not re-run | Pass rate (executed) |
|---|---:|---:|---:|---:|---:|
| 1. Functional | 9 | 9 | 0 | 0 | 100.0% |
| 2. Negative & boundary | 7 | 6 | 1 | 0 | 85.7% |
| 3. Security | 6 | 6 | 0 | 0 | 100.0% |
| 4. Device | 3 | 3 | 0 | 0 | 100.0% |
| **All** | **25** | **24** | **1** | **0** | **96.0% (24/25)** |

**Conclusion and limitations**

> Across 25 structured QA test cases (backed by `5,428` passing backend `pytest` unit/integration tests and `47` passing Flutter widget tests with `0` analyzer issues), all `25` were executed with `24` passing (`96.0%`) and zero Critical or Major security/functional failures. Sections 1–3 ran with FastAPI `TestClient` on isolated in-memory SQLite (`tests/conftest.py`), supplemented by live verification against `https://jobmatchcambodia.app` (`968` active jobs including `353` LinkedIn jobs via Monid and `299` Telegram jobs). One Minor input-hygiene defect (`TC-NB-07` / `BUG-008`) remains open because `PUT /api/v1/profile` stores raw `<script>` tags; although Flutter `Text()` and JSON APIs do not execute HTML, sanitizing HTML tags server-side is recommended for any web client. Physical Android hardware testing, high-concurrency load testing (>100 simultaneous users), and automated scraping of Cloudflare-protected `Khmer24` were not executed and are documented transparently in Phase 7.2 Known Issues.
