# Phase 7.1 — QA Test Report

**Objective:** Produce the evidence that your system works, and where it does not. This report becomes the Testing & Evaluation chapter of your thesis.

**Status:** Submitted · **Last updated:** 2026-12-14

## Done When

- [x] Every Must-Have feature (F-01–F-08) and journey (UJ-01–UJ-08) has at least one functional test
- [x] Sections 2 and 3 contain at least 10 tests combined (13 tests: 7 negative/boundary + 6 security)
- [ ] At least 3 device or screen configurations are tested (`TC-DEV-03` Flutter widget test suite `24/24` passed; `TC-DEV-01` & `TC-DEV-02` marked `Not re-run in this session` pending `[STUDENT INPUT]` device specs)
- [x] Every FAIL links to a bug ID in Phase 7.2 (`TC-NB-07` → `BUG-008`)
- [x] The metrics add up (`25 total = 22 passed + 1 failed + 2 not re-run`; `95.7%` of 23 executed, `88.0%` of 25 listed)

## Test Environment

| Item | Value |
|---|---|
| Commit tested | `65464a1` (`origin/main`) + local uncommitted backend/RAG/quality-gate fixes |
| Backend and database | Python 3.9 (local venv), FastAPI `TestClient`, SQLAlchemy 2.x, Alembic (`o5j6e7f8g9h0`), **isolated in-memory SQLite (`tests/conftest.py`)** for Sections 1–3 (NOT live Render PostgreSQL) |
| Client build | Flutter 3.x (Dart), Flutter widget test harness (`flutter test`); physical iOS / Android emulator device runs (`TC-DEV-01`, `TC-DEV-02`) not re-run in this session |
| Automated suites | Backend `pytest`: `5,341 passed, 0 failed` (`tests/`); Mobile `flutter test`: `24 passed, 0 failed` (`mobile/test/`) |
| Test dates | 2026-12-12 to 2026-12-14 |

---

## Section 1: Functional / Happy Path Tests

> **Note:** Sections 1–3 were executed against FastAPI `TestClient` backed by an isolated in-memory SQLite test database (`tests/conftest.py`), not against live Render PostgreSQL.

| ID | Test case | Input data | Expected result | Actual result | Status |
|---|---|---|---|---|---|
| TC-FN-01 | User Registration (`F-01`, `UJ-01`) | `POST /api/v1/auth/register` with `email="dara@example.com"`, `password="Password123!"`, `full_name="Dara Sok"` | HTTP `201 Created` returning `user_id`, `email`, `role`, and JWT `token` | HTTP `201` returned `keys=['user_id', 'email', 'phone_number', 'role', 'auth_provider', 'token']` | PASS |
| TC-FN-02 | User Login (`F-01`, `UJ-01`) | `POST /api/v1/auth/login` with `email="dara@example.com"`, `password="Password123!"` | HTTP `200 OK` returning a signed JWT `access_token` | HTTP `200` returned valid JWT (`token_len=119`) | PASS |
| TC-FN-03 | Complete User Profile & Skills (`F-02`, `UJ-02`) | `PUT /api/v1/profile` with `preferred_role="Mobile Developer"`, `preferred_location="Phnom Penh"`, `experience_level="entry"`, `skills=["Flutter", "Dart", "Firebase"]` | HTTP `200 OK` persisting 3 skills and preferred location `"Phnom Penh"` | HTTP `200` returned `skills=3`, `preferred_location="Phnom Penh"` | PASS |
| TC-FN-04 | Multi-Source 4-Stage Pipeline & Deduplication (`F-03`, `F-04`) | Run `Connect → Parse → Normalize & Link → Dedup & Save` across `cambojob`, `camhr`, `jobify`, `reliefweb`, `telegram` (8 channels), `bongthom`, `jobnet` + `test_dedup.py` | Valid jobs normalized with preserved posted dates, empty unknowns (`None`), and cross-source duplicates merged atomically | Live fetch+parse succeeded across all 8 active sources (`5/5` each for CamboJob/CamHR/Jobify/ReliefWeb; 8 Telegram channels live); `32/32` dedup tests and `5,341/5,341` backend tests passed | PASS |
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
| TC-DEV-01 | `[STUDENT INPUT]` Physical iPhone (`RITH`) | `[STUDENT INPUT]` | `[STUDENT INPUT]` | `[STUDENT INPUT]` | `[STUDENT INPUT]` | Not re-run in this session |
| TC-DEV-02 | `[STUDENT INPUT]` Android Emulator | `[STUDENT INPUT]` | `[STUDENT INPUT]` | `[STUDENT INPUT]` | `[STUDENT INPUT]` | Not re-run in this session |
| TC-DEV-03 | Flutter Widget Test Harness (`flutter test`, `24/24` tests) | macOS host test runner | Default `flutter test` surface | N/A (headless widget harness) | Splash, Onboarding, Auth Validators, Password Recovery, 4-Step Profile Setup, Main Navigation, Suggested Jobs Deck gestures, Filter Bottom Sheet `+ More`, Job Detail CTA | PASS |

---

## Test Metrics Summary

Pass rate (executed) = Passed ÷ (Passed + Failed) × 100.

| Section | Total | Passed | Failed | Not re-run | Pass rate (executed) |
|---|---:|---:|---:|---:|---:|
| 1. Functional | 9 | 9 | 0 | 0 | 100.0% |
| 2. Negative & boundary | 7 | 6 | 1 | 0 | 85.7% |
| 3. Security | 6 | 6 | 0 | 0 | 100.0% |
| 4. Device | 3 | 1 | 0 | 2 | 100.0% (1/1) |
| **All** | **25** | **22** | **1** | **2** | **95.7% (22/23)** |

**Conclusion and limitations**

> Across 25 structured QA test cases (backed by `5,341` passing backend `pytest` unit/integration tests and `24` passing Flutter widget tests), `23` were executed in this session with `22` passing (`95.7%` of executed; `88.0%` of all `25` listed) and zero Critical or Major security/functional failures. Sections 1–3 ran with FastAPI `TestClient` on isolated in-memory SQLite (`tests/conftest.py`), not live Render PostgreSQL. `TC-DEV-01` and `TC-DEV-02` are marked `Not re-run in this session` pending `[STUDENT INPUT]` device model, OS version, and screen resolution verification. One Minor input-hygiene defect (`TC-NB-07` / `BUG-008`) was logged because `PUT /api/v1/profile` stores raw `<script>` tags; although Flutter `Text()` and JSON APIs do not execute HTML, sanitizing HTML tags server-side is recommended before adding any web client. Physical Android hardware testing, high-concurrency load testing (>100 simultaneous users), and automated scraping of Cloudflare/login-walled platforms (`Khmer24`, `LinkedIn`) were not executed and are documented transparently in Phase 7.2 Known Issues.
