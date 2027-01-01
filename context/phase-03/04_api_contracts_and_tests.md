# Phase 3.4 — API Contracts & Test Collection

**Objective:** Specify every endpoint before you implement it, and write a test request for each one in your API testing tool. The tests fail now and turn green during Phase 5.

**Status:** Submitted · **Last updated:** 2026-10-18

## Done When

- [x] Every endpoint has an ID (EP-01, EP-02, …) and a contract card (Section 3)
- [x] Every Must-Have journey step is covered by an endpoint
- [x] The test collection in `api-specs/` has one request per endpoint, named with its EP-ID

## 1. Conventions (all projects)

- Local base URL `http://localhost:8000`; every route starts with `/api/v1`.
- Request and response bodies are JSON.
- Protected routes need the header `Authorization: Bearer <token>`.
- Standard error response format:
  ```json
  {
    "error": {
      "code": "NOT_FOUND",
      "message": "Readable error description",
      "details": []
    }
  }
  ```
- Standard HTTP status codes: `200 OK`, `201 Created`, `400 Validation Error`, `401 Unauthorized`, `403 Forbidden`, `404 Not Found`, `409 Conflict`, `500 Server Error`.

## 2. API Specification Table

| ID    | Method | Endpoint                    | Description                                                          | Auth required | Feature    |
| ----- | ------ | --------------------------- | -------------------------------------------------------------------- | ------------- | ---------- |
| EP-01 | GET    | /api/v1/health              | Service health check                                                 | No            | n/a        |
| EP-02 | POST   | /api/v1/auth/register       | Register a new user account                                          | No            | F-01       |
| EP-03 | POST   | /api/v1/auth/login          | Authenticate user and receive JWT token                              | No            | F-01       |
| EP-04 | GET    | /api/v1/profile             | Retrieve current user profile and skills                             | Yes           | F-02       |
| EP-05 | PUT    | /api/v1/profile             | Update candidate profile, experience, and skill tags                 | Yes           | F-02, F-07 |
| EP-06 | GET    | /api/v1/skills              | Get master list of normalized skill tags for chip selection          | No            | F-02       |
| EP-07 | GET    | /api/v1/jobs                | Search and filter aggregated jobs by keyword, category, location     | No            | F-05       |
| EP-08 | GET    | /api/v1/jobs/{id}           | Get detailed job view with full requirements and external apply link | No            | F-06       |
| EP-09 | GET    | /api/v1/recommendations     | AI matching: get personalized job feed ranked by Match Score %       | Yes           | F-07, F-08 |
| EP-10 | GET    | /api/v1/saved-jobs          | Get list of bookmarked job listings                                  | Yes           | F-09       |
| EP-11 | POST   | /api/v1/saved-jobs/{job_id} | Bookmark a job listing for future review                             | Yes           | F-09       |
| EP-12 | DELETE | /api/v1/saved-jobs/{job_id} | Remove a bookmark                                                    | Yes           | F-09       |
| EP-13 | POST   | /api/v1/admin/scrape        | Trigger background ingestion of target sources                       | Yes (Admin)   | F-03, F-04 |
| EP-14 | POST   | /api/v1/auth/otp/send       | Generate and send 6-digit OTP code to email                          | No            | F-01       |
| EP-15 | POST   | /api/v1/auth/otp/verify     | Verify 6-digit OTP code and issue JWT session                        | No            | F-01       |
| EP-16 | GET    | /api/v1/sources             | List all supported Cambodian recruitment job sources                 | No            | F-03, F-04 |
| EP-17 | GET    | /api/v1/sources/{id}        | Get detail of a specific recruitment source                          | No            | F-03, F-04 |
| EP-21 | POST   | /api/v1/chat                | AI Career Chatbot grounded in candidate profile & MiniLM matches     | Yes           | F-14       |
| EP-22 | POST   | /api/v1/auth/social/google  | Verify Google OAuth ID token and issue JWT session                   | No            | F-01       |
| EP-23 | POST   | /api/v1/auth/social/facebook| Verify Facebook access token via Graph API and issue JWT session     | No            | F-01       |
| EP-24 | POST   | /api/v1/auth/social/telegram/start | Initiate Telegram Bot deep-link sign-in session (or verify widget payload at `POST /api/v1/auth/social/telegram`) | No | F-01 |
| EP-25 | GET    | /api/v1/auth/social/telegram/status/{state} | Poll Telegram sign-in verification status and receive JWT session | No | F-01 |
| EP-26 | POST   | /api/v1/auth/password/forgot | Request 6-digit Email OTP to reset a forgotten password              | No            | F-01       |
| EP-27 | POST   | /api/v1/auth/password/reset  | Verify 6-digit password reset OTP and update password                | No            | F-01       |
| EP-28 | POST   | /api/v1/auth/password/verify-otp | Pre-verify 6-digit password reset OTP before password entry screen | No            | F-01       |

## 3. Endpoint Contract Cards

---

### EP-02 — POST /api/v1/auth/register

Registers a new candidate account. Accepts an optional Cambodian/E.164 `phone_number` (normalized to `+855...`).

Request body:

```json
{
  "email": "dara@example.com",
  "phone_number": "012 345 678",
  "password": "Password123!"
}
```

Success response, 201 Created:

```json
{
  "user_id": 1,
  "email": "dara@example.com",
  "phone_number": "+85512345678",
  "role": "user",
  "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9..."
}
```

| Error                | When it happens                                           |
| -------------------- | --------------------------------------------------------- |
| 400 VALIDATION_ERROR | Email/phone is invalid or password < 8 characters         |
| 409 CONFLICT         | Email or phone number is already registered in the system |

---

### EP-03 — POST /api/v1/auth/login

Authenticates a user by **email or phone number** (`identifier`, or backward-compatible `email` / `phone_number`) and returns a Bearer JWT token.

Request body:

```json
{
  "identifier": "dara@example.com",
  "password": "Password123!"
}
```

*(Also accepts `{"email": "...", "password": "..."}`, `{"phone_number": "012345678", "password": "..."}`, or `{"identifier": "+85512345678", "password": "..."}`.)*

Success response, 200 OK:

```json
{
  "access_token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "token_type": "bearer",
  "user": {
    "id": 1,
    "email": "dara@example.com",
    "phone_number": "+85512345678",
    "role": "user"
  }
}
```

| Error                | When it happens                          |
| -------------------- | ---------------------------------------- |
| 400 VALIDATION_ERROR | Missing email/phone or password fields   |
| 401 UNAUTHORIZED     | Incorrect email, phone number, or password |

---

### EP-04 — GET /api/v1/profile

Retrieves the logged-in user's profile and skills.

Request body: `none`

Success response, 200 OK:

```json
{
  "id": 1,
  "user_id": 1,
  "full_name": "Dara Sok",
  "education": "Bachelor of Computer Science",
  "experience_level": "entry",
  "preferred_role": "Mobile Developer",
  "preferred_location": "Phnom Penh",
  "expected_salary": 800.0,
  "skills": [
    { "id": 10, "name": "Flutter", "category": "Mobile" },
    { "id": 11, "name": "Dart", "category": "Mobile" },
    { "id": 12, "name": "Firebase", "category": "Database" }
  ]
}
```

| Error            | When it happens                    |
| ---------------- | ---------------------------------- |
| 401 UNAUTHORIZED | Bearer token is missing or expired |
| 404 NOT_FOUND    | Profile has not been created yet   |

---

### EP-05 — PUT /api/v1/profile

Updates candidate information and selected skill chips.

Request body:

```json
{
  "full_name": "Dara Sok",
  "education": "Bachelor of Computer Science",
  "experience_level": "entry",
  "preferred_role": "Mobile Developer",
  "preferred_location": "Phnom Penh",
  "expected_salary": 900.0,
  "skill_ids": [10, 11, 12]
}
```

Success response, 200 OK:

```json
{
  "status": "success",
  "message": "Profile updated successfully",
  "profile_id": 1
}
```

| Error                | When it happens                             |
| -------------------- | ------------------------------------------- |
| 400 VALIDATION_ERROR | Empty full_name or invalid experience_level |
| 401 UNAUTHORIZED     | Missing or invalid authentication token     |

---

### EP-06 — GET /api/v1/skills

Retrieves the master taxonomy of skills for the mobile chip selection UI.

Request body: `none`

Success response, 200 OK:

```json
[
  { "id": 10, "name": "Flutter", "category": "Mobile" },
  { "id": 11, "name": "Dart", "category": "Mobile" },
  { "id": 12, "name": "Firebase", "category": "Database" },
  { "id": 13, "name": "Git", "category": "Tools" },
  { "id": 20, "name": "Python", "category": "Backend" },
  { "id": 21, "name": "FastAPI", "category": "Backend" }
]
```

| Error            | When it happens           |
| ---------------- | ------------------------- |
| 500 SERVER_ERROR | Database connection issue |

---

### EP-07 — GET /api/v1/jobs

Searches and filters active aggregated vacancies. Automatically excludes duplicate listings (`duplicate_of IS NULL`).

Query Parameters: `?q=Flutter&location=Phnom+Penh&job_type=internship&since=2026-10-24T12:00:00Z&page=1&limit=20`

Request body: `none`

Success response, 200 OK:

```json
{
  "total": 45,
  "page": 1,
  "limit": 20,
  "items": [
    {
      "id": 101,
      "title": "Junior Flutter Developer",
      "company": "ABA Bank",
      "location": "Phnom Penh",
      "job_type": "internship",
      "salary_min": 700.0,
      "salary_max": 1000.0,
      "salary_currency": "USD",
      "source": "Telegram",
      "posted_at": "2026-10-15"
    }
  ]
}
```

| Error                | When it happens                              |
| -------------------- | -------------------------------------------- |
| 400 VALIDATION_ERROR | Invalid pagination parameter (e.g. page < 1) |

---

### EP-08 — GET /api/v1/jobs/{id}

Retrieves detailed job description and external application link.

Request body: `none`

Success response, 200 OK:

```json
{
  "id": 101,
  "title": "Junior Flutter Developer",
  "company": "ABA Bank",
  "location": "Phnom Penh",
  "job_type": "internship",
  "salary_min": 700.0,
  "salary_max": 1000.0,
  "salary_currency": "USD",
  "is_negotiable": false,
  "description": "We are seeking a motivated Flutter intern to build mobile features...",
  "source": "Telegram",
  "source_url": "https://t.me/internshipscambodia/515",
  "posted_at": "2026-10-15",
  "required_skills": [
    { "id": 10, "name": "Flutter" },
    { "id": 11, "name": "Dart" },
    { "id": 12, "name": "Firebase" },
    { "id": 13, "name": "Git" }
  ]
}
```

| Error         | When it happens                          |
| ------------- | ---------------------------------------- |
| 404 NOT_FOUND | Job listing with given id does not exist |

---

### EP-09 — GET /api/v1/recommendations

AI matching engine returns job listings ranked by match score percentage for the logged-in candidate.

Request body: `none`

Success response, 200 OK:

```json
[
  {
    "job_id": 101,
    "title": "Junior Flutter Developer",
    "company": "ABA Bank",
    "location": "Phnom Penh",
    "job_type": "internship",
    "salary_min": 700.0,
    "salary_max": 1000.0,
    "source": "Telegram",
    "match_score": 75.0,
    "matched_skills": ["Flutter", "Dart", "Firebase"],
    "missing_skills": ["Git"],
    "source_url": "https://t.me/internshipscambodia/515"
  }
]
```

| Error                | When it happens                                                        |
| -------------------- | ---------------------------------------------------------------------- |
| 401 UNAUTHORIZED     | Bearer token is missing or expired                                     |
| 400 VALIDATION_ERROR | User profile has no skills selected yet (returns prompt to add skills) |

---

### EP-10 — GET /api/v1/saved-jobs

Retrieves bookmarked jobs for the current user.

Request body: `none`

Success response, 200 OK:

```json
[
  {
    "saved_at": "2026-10-16T12:00:00Z",
    "job": {
      "id": 101,
      "title": "Junior Flutter Developer",
      "company": "ABA Bank",
      "salary_min": 700.0,
      "source": "Telegram"
    }
  }
]
```

| Error            | When it happens              |
| ---------------- | ---------------------------- |
| 401 UNAUTHORIZED | Missing authentication token |

---

### EP-11 — POST /api/v1/saved-jobs/{job_id}

Bookmarks a job listing.

Request body: `none`

Success response, 201 Created:

```json
{
  "status": "success",
  "message": "Job bookmarked successfully",
  "job_id": 101
}
```

| Error            | When it happens              |
| ---------------- | ---------------------------- |
| 401 UNAUTHORIZED | Missing authentication token |
| 404 NOT_FOUND    | Job listing does not exist   |
| 409 CONFLICT     | Job is already in saved list |

---

### EP-12 — DELETE /api/v1/saved-jobs/{job_id}

Removes a bookmark.

Request body: `none`

Success response, 200 OK:

```json
{
  "status": "success",
  "message": "Bookmark removed"
}
```

| Error            | When it happens              |
| ---------------- | ---------------------------- |
| 401 UNAUTHORIZED | Missing authentication token |
| 404 NOT_FOUND    | Bookmark not found           |

---

### EP-13 — POST /api/v1/admin/scrape

Admin-only endpoint to trigger a scraping cycle on target sources.

Request body:

```json
{
  "source": "all",
  "process_immediately": true
}
```

`process_immediately` (optional, default `true`): when `false`, Stage 1 only lands raw rows in `raw_scraped_jobs` with `processing_status = 'pending'` and `job_listings` stays untouched until `EP-30` (`POST /api/v1/admin/raw-jobs/process`) runs Stage 2 (clean, normalize, classify, dedup).

Success response, 200 OK:

```json
{
  "status": "completed",
  "new_jobs_added": 15,
  "duplicates_skipped": 3,
  "timestamp": "2026-10-18T08:00:00Z"
}
```

| Error            | When it happens                 |
| ---------------- | ------------------------------- |
| 401 UNAUTHORIZED | Not logged in                   |
| 403 FORBIDDEN    | User does not have 'admin' role |

---

### EP-14 — POST /api/v1/auth/otp/send

Generates a 6-digit verification code and dispatches it to the candidate's email.

Request body:

```json
{
  "email": "dara@example.com",
  "purpose": "login_or_verify"
}
```

Success response, 200 OK:

```json
{
  "message": "OTP verification code sent to your email",
  "email": "dara@example.com",
  "expires_in_seconds": 600
}
```

| Error                | When it happens              |
| -------------------- | ---------------------------- |
| 422 VALIDATION ERROR | Invalid email address format |

---

### EP-15 — POST /api/v1/auth/otp/verify

Verifies the 6-digit code. If valid, issues a Bearer JWT access token.

Request body:

```json
{
  "email": "dara@example.com",
  "code": "123456",
  "purpose": "login_or_verify"
}
```

Success response, 200 OK:

```json
{
  "message": "OTP verified successfully",
  "access_token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "token_type": "bearer",
  "user": {
    "id": 1,
    "email": "dara@example.com",
    "role": "user"
  }
}
```

| Error           | When it happens                              |
| --------------- | -------------------------------------------- |
| 400 BAD REQUEST | Incorrect, expired, or already-used OTP code |

---

### EP-16 — GET /api/v1/sources

Lists all supported Cambodian recruitment job sources (Telegram channels and Web portals) with platform metadata.

Query parameters:

- `platform_type` (optional string): Filter by platform type (`telegram`, `web_portal`)
- `is_active` (optional boolean): Filter active/inactive sources

Response body (200 OK):

```json
[
  {
    "id": 1,
    "name": "Internships Cambodia",
    "code": "internships_cambodia",
    "platform_type": "telegram",
    "url": "https://t.me/internshipscambodia",
    "logo_url": "assets/icons/telegram.png",
    "is_active": true,
    "scrape_interval_minutes": 60,
    "last_scraped_at": null,
    "created_at": "2026-11-02T04:05:03.028630Z",
    "updated_at": "2026-11-02T04:05:03.028630Z"
  }
]
```

---

### EP-17 — GET /api/v1/sources/{id}

Retrieves details of a specific recruitment source by ID.

Response body (200 OK):

```json
{
  "id": 1,
  "name": "Internships Cambodia",
  "code": "internships_cambodia",
  "platform_type": "telegram",
  "url": "https://t.me/internshipscambodia",
  "logo_url": "assets/icons/telegram.png",
  "is_active": true,
  "scrape_interval_minutes": 60,
  "last_scraped_at": null,
  "created_at": "2026-11-02T04:05:03.028630Z",
  "updated_at": "2026-11-02T04:05:03.028630Z"
}
```

| Error         | When it happens                    |
| ------------- | ---------------------------------- |
| 404 NOT FOUND | No source exists with the given ID |

---

### EP-21 — POST /api/v1/chat

Bilingual (Khmer & English) career Q&A assistant powered by Gemini (`gemini-3-flash-preview`), grounded on the authenticated candidate's profile/skills, top MiniLM job matches, and an optional `job_id`. Falls back cleanly to a deterministic skill-gap summary (`source: "fallback"`) when Gemini is offline or unavailable.

Request body:

```json
{
  "message": "What skills am I missing for Junior Flutter Developer jobs?",
  "job_id": 1,
  "model": "gemini",
  "history": [
    {"role": "user", "content": "Hi"},
    {"role": "assistant", "content": "Hello! Ask me about your matched jobs or skills."}
  ],
  "past_sessions": [
    {
      "title": "Flutter internship advice",
      "updated_at": "2027-01-01T10:30:00",
      "summary": "User: I want a Flutter internship in Phnom Penh. | AI: Focus on Dart, REST API, and Git."
    }
  ]
}
```

Optional `model` selects the preferred AI tier (`"gemini"`, `"qwen3"`, or `"local-fallback"`); when omitted, the backend auto-selects the best configured tier and degrades smoothly to `"local-fallback"`. Optional `past_sessions` (up to 8 recent saved sessions, strictly per-user) allows the AI Career Agent to read and recall earlier conversations from Chat History across new chats.

Response body (200 OK):

```json
{
  "reply": "Based on your profile, you already match Flutter and Dart...",
  "model": "gemini-3-flash-preview",
  "source": "gemini",
  "used_job_id": 1
}
```

| Error                 | When it happens                                    |
| --------------------- | -------------------------------------------------- |
| 401 UNAUTHORIZED      | Missing or invalid Bearer token                    |
| 404 NOT FOUND         | Referenced `job_id` does not exist or is inactive  |
| 422 VALIDATION ERROR  | Empty `message` or invalid message turn role       |

---

### EP-22 — POST /api/v1/auth/social/google

Verifies a Google OAuth `id_token` issued for our Google Cloud Web/iOS/Android client IDs, links or provisions the `User` and `Profile`, and returns `LoginResponse`.

Request body:

```json
{
  "id_token": "eyJhbGciOiJSUzI1NiIs..."
}
```

Success response, 200 OK: `LoginResponse` (`access_token`, `token_type`, `user` with `auth_provider: "google"`).

| Error            | When it happens                                     |
| ---------------- | --------------------------------------------------- |
| 401 UNAUTHORIZED | Google ID token is expired, forged, or wrong client |

---

### EP-23 — POST /api/v1/auth/social/facebook

Verifies a Facebook user `access_token` server-side against Graph API `debug_token` and `/me` using `FACEBOOK_APP_ID` + `FACEBOOK_APP_SECRET`, links or provisions `User` + `Profile`, and returns `LoginResponse`.

Request body:

```json
{
  "access_token": "EAA..."
}
```

Success response, 200 OK: `LoginResponse` (`access_token`, `token_type`, `user` with `auth_provider: "facebook"`).

| Error            | When it happens                                        |
| ---------------- | ------------------------------------------------------ |
| 401 UNAUTHORIZED | Facebook access token is invalid or issued for another app |

---

### EP-24 — POST /api/v1/auth/social/telegram/start (and POST /api/v1/auth/social/telegram)

Starts a time-limited (5-minute) cryptographic Telegram Bot deep-link sign-in session (`t.me/<bot>?start=auth_<state>`). *(Also supports direct Telegram Login Widget HMAC-SHA256 verification on `POST /api/v1/auth/social/telegram`.)*

Response body (200 OK):

```json
{
  "state": "signed-nonce",
  "bot_username": "jobmatch_cambodia_bot",
  "bot_url": "https://t.me/jobmatch_cambodia_bot?start=auth_signed-nonce",
  "expires_in_seconds": 300
}
```

---

### EP-25 — GET /api/v1/auth/social/telegram/status/{state}

Checks Telegram Bot updates via `TELEGRAM_BOT_TOKEN` (`getUpdates`), sends confirmation via `sendMessage` once the user presses **Start** in Telegram, provisions/links the user (`telegram_id`, `telegram_username`), and returns:

```json
{
  "status": "verified",
  "auth": {
    "access_token": "...",
    "token_type": "bearer",
    "user": { "id": 1, "email": "", "phone_number": null, "role": "user", "auth_provider": "telegram" }
  }
}
```

---

### EP-26 — POST /api/v1/auth/password/forgot

Initiates a password reset flow by accepting a candidate's registered `email` or `phone_number` (`identifier`). When a matching user with an email exists, dispatches a 6-digit Email OTP (`purpose="reset"`) via `email_service` without exposing the OTP code in the API response. Returns a generic response when no matching user exists to prevent account enumeration, or `400 BAD REQUEST` if the matched social-only account has no linked email.

Request body:

```json
{
  "identifier": "dara@example.com"
}
```

Success response, 200 OK:

```json
{
  "message": "If an account matches, a 6-digit password reset code has been sent to your email.",
  "masked_email": "d***@example.com",
  "expires_in_seconds": 600
}
```

| Error                | When it happens                                                      |
| -------------------- | -------------------------------------------------------------------- |
| 400 BAD REQUEST      | Matched social-only account has no linked email address              |
| 422 VALIDATION ERROR | Empty `identifier`                                                   |

---

### EP-27 — POST /api/v1/auth/password/reset

Verifies the 6-digit password reset OTP (`purpose="reset"`) for the account identified by `identifier` (email or phone number) and updates `users.password_hash` with the new bcrypt-hashed password (`min_length=8`). Marks the OTP as used so it cannot be replayed.

Request body:

```json
{
  "identifier": "dara@example.com",
  "code": "123456",
  "new_password": "NewSecurePassword123!"
}
```

Success response, 200 OK:

```json
{
  "message": "Password reset successfully. You can now log in with your new password."
}
```

| Error                | When it happens                                          |
| -------------------- | -------------------------------------------------------- |
| 400 BAD REQUEST      | Account invalid/unlinked, or OTP incorrect/expired/used  |
| 422 VALIDATION ERROR | OTP code length != 6 or `new_password` shorter than 8    |

---

### EP-28 — POST /api/v1/auth/password/verify-otp

Pre-validates the 6-digit password reset OTP (`purpose="reset"`) for the account identified by `identifier` (email or phone number) **without consuming the code**, allowing the mobile client to gate transition from the OTP verification screen to the separate Change Password screen where `EP-27` consumes the OTP atomically.

Request body:

```json
{
  "identifier": "dara@example.com",
  "code": "123456"
}
```

Success response, 200 OK:

```json
{
  "valid": true,
  "message": "Verification code confirmed."
}
```

| Error                | When it happens                                         |
| -------------------- | ------------------------------------------------------- |
| 400 BAD REQUEST      | Account invalid/unlinked, or OTP incorrect/expired/used |
| 422 VALIDATION ERROR | Empty `identifier` or OTP code length != 6              |

---

### EP-29 — GET /api/v1/admin/raw-jobs

Admin-only endpoint to inspect the strict raw staging table (`raw_scraped_jobs`) with status counts and pagination.

Query parameters: `status` (optional: `pending|processed|duplicate|rejected|failed`), `source_platform` (optional), `skip` (default `0`), `limit` (default `20`, max `100`).

Success response, 200 OK:

```json
{
  "total": 240,
  "counts_by_status": {
    "pending": 0,
    "processed": 175,
    "duplicate": 58,
    "rejected": 7,
    "failed": 0
  },
  "items": [
    {
      "id": 1,
      "source_id": 1,
      "source_platform": "telegram",
      "source_name": "@internshipscambodia",
      "external_id": "628",
      "source_url": "https://t.me/internshipscambodia/628",
      "raw_title": "IT Support Intern",
      "raw_company": "Redbridge Group",
      "raw_location": "Phnom Penh",
      "raw_salary": null,
      "raw_text": "...",
      "processing_status": "processed",
      "processed_job_id": 5469,
      "rejection_reason": null,
      "scraped_at": "2026-12-03T07:00:00Z",
      "processed_at": "2026-12-03T07:00:02Z"
    }
  ]
}
```

| Error            | When it happens                 |
| ---------------- | ------------------------------- |
| 401 UNAUTHORIZED | Not logged in                   |
| 403 FORBIDDEN    | User does not have 'admin' role |

---

### EP-30 — POST /api/v1/admin/raw-jobs/process

Admin-only Stage 2 processor endpoint: reads `pending` rows from `raw_scraped_jobs`, runs cleaning, normalization, classification (Rule → MiniLM → Gemini), company resolution, and deduplication, and loads only clean records into `job_listings`.

Request body:

```json
{
  "limit": 50,
  "source_platform": null
}
```

Success response, 200 OK:

```json
{
  "status": "completed",
  "scanned": 12,
  "processed": 8,
  "duplicates": 2,
  "rejected": 2,
  "failed": 0
}
```

| Error            | When it happens                 |
| ---------------- | ------------------------------- |
| 401 UNAUTHORIZED | Not logged in                   |
| 403 FORBIDDEN    | User does not have 'admin' role |

---

### EP-31 — PATCH /api/v1/admin/jobs/{job_id}/status

Admin-only endpoint to activate or deactivate a `JobListing` (soft visibility control without deleting historical staging rows).

- **Auth:** Required (`role == "admin"`)
- **Request Body:** `{ "is_active": false }`
- **Response `200 OK`:** `{ "id": 123, "is_active": false, "status": "closed", "message": "Job listing deactivated" }`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`, `404 NOT_FOUND`

---

### EP-32 — DELETE /api/v1/admin/jobs/{job_id}

Admin-only endpoint to remove a `JobListing`. By default permanently deletes the row after unlinking `raw_scraped_jobs.processed_job_id` and removing child `job_skills` and `saved_jobs`. Passing `?soft=true` moves the listing to Trash (`is_active=false`, `status="expired"`, respecting `ck_job_listings_status`) so it can be restored anytime via `EP-31` or permanently deleted later.

- **Auth:** Required (`role == "admin"`)
- **Query Params:** optional `soft` (`bool`, default `false`)
- **Response `200 OK`:** `{ "id": 123, "is_active": false, "status": "expired", "deleted": true, "message": "Job listing moved to Trash" | "Job listing deleted" }`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`, `404 NOT_FOUND`

---

### EP-33 — GET /api/v1/admin/users

Admin-only read-only directory of registered `User` accounts (`user` and `admin`) with linked `Profile` (including `avatar_url`) and normalized `Skill` names. Never discloses `password_hash`.

- **Auth:** Required (`role == "admin"`)
- **Query Params:** optional `role` (`"user"` | `"admin"`), optional `search` (matches email, phone, or full name)
- **Response `200 OK`:** `{ "total": 5, "candidates": 4, "admins": 1, "items": [...] }`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`

---

### EP-34 — POST /api/v1/admin/skills

Admin-only endpoint to create a new normalized `Skill` tag in the master taxonomy.

- **Auth:** Required (`role == "admin"`)
- **Request Body:** `{ "name": "FastAPI", "category": "Backend" }`
- **Response `201 Created`:** `SkillResponse` (`{ "id": 53, "name": "FastAPI", "category": "Backend" }`)
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`, `409 CONFLICT` (case-insensitive duplicate)

---

### EP-35 — GET /api/v1/admin/scraper-schedule

Admin-only endpoint returning live Auto Scraper schedule configuration, countdown timestamps (`last_run_at`, `next_run_at`), selectable job sources, Render Cloud cron status, and recent automated/manual run history.

- **Auth:** Required (`role == "admin"`)
- **Response `200 OK`:** `{ "enabled": true, "interval_minutes": 120, "cron_expression": "0 */2 * * *", "status": "scheduled", "process_immediately": true, "selected_sources": [...], "available_sources": [...], "last_run_at": "...", "next_run_at": "...", "total_runs": 3, "run_history": [...] }`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`

---

### EP-36 — PUT /api/v1/admin/scraper-schedule

Admin-only endpoint to enable/pause the live Auto Scraper, change cadence (`interval_minutes` between `5` and `1440`), choose active sources, and toggle immediate Stage 2–4 ETL processing. Persists configuration and immediately reschedules the background timer.

- **Auth:** Required (`role == "admin"`)
- **Request Body:** `{ "enabled": true, "interval_minutes": 60, "selected_sources": ["telegram", "bongthom", "camhr"], "process_immediately": true }`
- **Response `200 OK`:** Updated `ScraperScheduleResponse`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`, `422 UNPROCESSABLE_ENTITY`

---

### EP-37 — DELETE /api/v1/admin/skills/{skill_id}

Admin-only endpoint to permanently remove a normalized `Skill` tag from the master taxonomy after cleanly unlinking `job_skills` and `profile_skills`.

- **Auth:** Required (`role == "admin"`)
- **Response `200 OK`:** `{ "id": 53, "deleted": true, "message": "Skill 'FastAPI' deleted" }`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`, `404 NOT_FOUND`

---

### EP-38 — PATCH /api/v1/admin/jobs/{job_id}

Admin-only partial update of a `JobListing` (title, company, location, category, subcategory, job level, job type, work arrangement, salary min/max, negotiability, deadline, description) so admins can correct scraped fields directly.

- **Auth:** Required (`role == "admin"`)
- **Request Body:** Partial JSON fields (`title`, `company`, `location`, `job_category`, `job_subcategory`, `job_level`, `job_type`, `work_arrangement`, `salary_min`, `salary_max`, `is_negotiable`, `deadline`, `description`)
- **Response `200 OK`:** Updated `JobDetailResponse`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`, `404 NOT_FOUND`

---

### EP-39 — PATCH /api/v1/admin/users/{user_id}/role

Admin-only endpoint to switch a user account's role between `"user"` and `"admin"` (strictly preserving the 2-role scope). Admins cannot demote themselves (`400`).

- **Auth:** Required (`role == "admin"`)
- **Request Body:** `{ "role": "admin" }` (`"user"` | `"admin"`)
- **Response `200 OK`:** Updated `AdminUserSummary`
- **Errors:** `400 BAD_REQUEST` (self-demotion), `401 UNAUTHORIZED`, `403 FORBIDDEN`, `404 NOT_FOUND`

---

### EP-40 — DELETE /api/v1/admin/users/{user_id}

Admin-only permanent deletion of a user account along with its linked `Profile`, `ProfileSkill`, and `SavedJob` rows. Admins cannot delete their own active account (`400`).

- **Auth:** Required (`role == "admin"`)
- **Response `200 OK`:** `{ "id": 12, "deleted": true, "message": "User account deleted" }`
- **Errors:** `400 BAD_REQUEST` (self-deletion), `401 UNAUTHORIZED`, `403 FORBIDDEN`, `404 NOT_FOUND`

---

### EP-41 — POST /api/v1/admin/raw-jobs/{raw_id}/retry

Admin-only endpoint to reset a `failed`, `rejected`, or `pending` `RawScrapedJob` back to `pending` and immediately run Stage 2–4 ETL processing on it.

- **Auth:** Required (`role == "admin"`)
- **Response `200 OK`:** `{ "id": 307, "processing_status": "processed"|"duplicate"|"rejected"|"failed", "processed_job_id": 7901, "rejection_reason": null, "message": "..." }`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`, `404 NOT_FOUND`

---

### EP-42 — DELETE /api/v1/admin/scraper-schedule/sources

Admin-only endpoint to permanently remove a custom-added Telegram channel or website URL from the Auto-Scraper schedule.

- **Auth:** Required (`role == "admin"`)
- **Query Param:** `key` (exact custom source key)
- **Response `200 OK`:** Updated `ScraperScheduleResponse`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`, `404 NOT_FOUND`

---

### EP-43 — GET /api/v1/admin/jobs

Admin-only directory of `JobListing` rows across all lifecycle states (`active`, `hidden`/`closed`, and `deleted`/Trash) so admins can inspect, restore, or permanently delete hidden and trashed jobs.

- **Auth:** Required (`role == "admin"`)
- **Query Params:** optional `status` (`"active"` | `"hidden"` | `"trash"` | `"all"`, default `"all"`), `skip`, `limit` (`1..500`)
- **Response `200 OK`:** `{ "total": 310, "active_count": 308, "hidden_count": 1, "trash_count": 1, "jobs": [...] }`
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`

---

### EP-44 — GET /api/v1/admin/events

Real-time Server-Sent Events (`text/event-stream`) push stream for the Admin Web Dashboard. Broadcasts sub-second JSON events whenever jobs, raw queue rows, users/profiles, normalized skills, or auto-scraper schedules change anywhere in the backend (including Flutter mobile app signups/updates and scheduled background scrape cycles).

- **Auth:** Required (`role == "admin"`) via `Authorization: Bearer <token>` header (recommended) or `?token=<jwt>` query param
- **Query Params:** optional `once=true` (returns the initial `connected` handshake frame immediately for smoke tests)
- **Response `200 OK` (`text/event-stream`):**
  - Initial event: `event: connected\ndata: {"type":"connected","timestamp":"..."}\n\n`
  - Live events: `event: admin_event\ndata: {"topic":"jobs|users|skills|pipeline|schedule","action":"...","summary":"...","timestamp":"...","data":{...}}\n\n`
  - Heartbeat keepalive: `: ping\n\n` every 20s
- **Errors:** `401 UNAUTHORIZED`, `403 FORBIDDEN`

---

### EP-45 — POST /api/v1/admin/raw-jobs/retry-batch

Admin-only endpoint to reset multiple `RawScrapedJob` rows (selected by explicit `raw_ids` or by `status_filter`: `"rejected"` | `"failed"` | `"pending"` | `"all_retryable"`) back to `pending` and immediately re-run Stage 2–4 ETL processing on them in one request.

- **Auth:** Required (`role == "admin"`)
- **Request Body:** `{ "raw_ids": [1094, 1102], "status_filter": null, "limit": 100 }`
- **Response `200 OK`:** `{ "retried": 2, "processed": 1, "duplicates": 0, "rejected": 1, "failed": 0, "message": "...", "results": [...] }`
- **Errors:** `400 BAD_REQUEST`, `401 UNAUTHORIZED`, `403 FORBIDDEN`

---

### EP-46 — GET /api/v1/themes

Returns the catalog of built-in and on-demand downloadable Cambodian cultural & lifestyle Theme Packs (with wallpaper URLs served under `/static/themes/*`, color tokens, dark-mode preference, and asset size in KB) for the mobile Appearance Studio.

- **Auth:** Public (no token required so previews render seamlessly)
- **Response `200 OK`:** `{ "themes": [ { "id": "khmer_heritage", "name": "Khmer Heritage", "name_kh": "មរតកខ្មែរ", "category": "cultural", "built_in": false, "is_dark_theme": false, "accent_hex": "#B45309", "accent_deep_hex": "#78350F", "accent_light_hex": "#D97706", "surface_tint_hex": "#FDF8F0", "gradient_hexes": ["#3E2723", "#B45309", "#F5E6C8"], "wallpaper_url": "/static/themes/khmer_heritage.jpg", "size_kb": 180 } ] }`

---

## 4. Test Collection

The API test collection is exported as a standard Postman/Bruno collection located at:
`api-specs/jobmatch_api_collection.json`

| ID    | Request name in collection     | Assertions                                                             |
| ----- | ------------------------------ | ---------------------------------------------------------------------- |
| EP-01 | EP-01 Health Check             | status 200; `status` equals `"ok"`                                     |
| EP-02 | EP-02 Register User            | status 201; `user_id` is present; `token` is string                    |
| EP-03 | EP-03 Login User               | status 200; `access_token` is present; `token_type` is `"bearer"`      |
| EP-04 | EP-04 Get User Profile         | status 200; `user_id` matches token; `skills` is array                 |
| EP-05 | EP-05 Update User Profile      | status 200; `status` equals `"success"`                                |
| EP-06 | EP-06 Get Skills Master List   | status 200; response is array; array length > 0                        |
| EP-07 | EP-07 Search Job Listings      | status 200; `items` is array; `total` is number                        |
| EP-08 | EP-08 Get Job Detail           | status 200; `title` is string; `source_url` starts with `"http"`       |
| EP-09 | EP-09 Get AI Recommendations   | status 200; response is array; `match_score` is number >= 0 and <= 100 |
| EP-10 | EP-10 Get Saved Jobs           | status 200; response is array                                          |
| EP-11 | EP-11 Bookmark Job             | status 201; `status` equals `"success"`                                |
| EP-12 | EP-12 Remove Bookmark          | status 200; `status` equals `"success"`                                |
| EP-13 | EP-13 Admin Trigger Scrape     | status 200; `new_jobs_added` is number                                 |
| EP-14 | EP-14 Send Email OTP           | status 200; `message` is string; `email` matches                       |
| EP-15 | EP-15 Verify Email OTP         | status 200; `access_token` is present; `token_type` is `"bearer"`      |
| EP-16 | EP-16 List Recruitment Sources | status 200; response is array; length >= 10                            |
| EP-17 | EP-17 Get Source Detail        | status 200; `code` is string; `platform_type` is string                |
| EP-21 | EP-21 AI Career Chat           | status 200; `reply` is non-empty string; `source` in `["gemini", "fallback"]` |
| EP-22 | EP-22 Google Social Login      | status 200 on valid `id_token`; status 401 on invalid token            |
| EP-23 | EP-23 Facebook Social Login    | status 200 on valid `access_token`; status 401 on invalid token        |
| EP-24 | EP-24 Telegram Start Session   | status 200; `state` and `bot_url` present                              |
| EP-25 | EP-25 Telegram Poll Status     | status 200; `status` in `["pending", "verified", "expired"]`           |
| EP-26 | EP-26 Forgot Password Request  | status 200; `message` and `expires_in_seconds` present; no `dev_code`  |
| EP-27 | EP-27 Reset Password           | status 200 on valid OTP + >=8 char password; status 400 on invalid/reused OTP |
| EP-28 | EP-28 Verify Reset OTP         | status 200 with `valid: true` on valid OTP; status 400 on invalid/expired OTP |
| EP-29 | EP-29 List Raw Scraped Jobs    | status 200 for admin with `counts_by_status` and `items`; status 403 for candidate |
| EP-30 | EP-30 Process Pending Raw Jobs | status 200 for admin with `scanned`/`processed`/`duplicates`/`rejected`/`failed`; status 403 for candidate |
| EP-31 | EP-31 Toggle Job Active Status | status 200 for admin updating `is_active`/`status`; status 404 on missing job; status 403 for candidate |
| EP-32 | EP-32 Delete Job Listing       | status 200 for admin with `deleted: true`; unlinks raw rows cleanly; status 403 for candidate |
| EP-33 | EP-33 List Admin Users         | status 200 for admin with `total`/`candidates`/`admins`/`items` and no `password_hash`; status 403 for candidate |
| EP-34 | EP-34 Create Normalized Skill  | status 201 for admin; status 409 on duplicate skill; status 403 for candidate |
| EP-35 | EP-35 Get Auto Scraper Schedule | status 200 for admin with `enabled`/`interval_minutes`/`selected_sources`/`run_history`; status 403 for candidate |
| EP-36 | EP-36 Update Auto Scraper Schedule | status 200 for admin updating `enabled`/`interval_minutes`/`selected_sources`; status 422 on invalid interval; status 403 for candidate |
| EP-37 | EP-37 Delete Normalized Skill | status 200 for admin with `deleted: true`; status 404 on missing skill; status 403 for candidate |
| EP-38 | EP-38 Edit Job Listing | status 200 for admin updating title/company/salary; status 404 on missing job; status 403 for candidate |
| EP-39 | EP-39 Update User Role | status 200 for admin toggling `user`/`admin`; status 400 on self-demotion; status 403 for candidate |
| EP-46 | EP-46 List Downloadable Themes | status 200; `themes` array length >= 7; each downloadable pack has valid `/static/themes/` wallpaper URL |
| EP-40 | EP-40 Delete User Account | status 200 for admin with `deleted: true`; status 400 on self-delete; status 403 for candidate |
| EP-41 | EP-41 Retry Failed Raw Job | status 200 for admin re-running Stage 2–4 ETL; status 404 on missing raw row; status 403 for candidate |
| EP-42 | EP-42 Remove Custom Schedule Source | status 200 for admin removing custom URL/channel; status 404 on unknown custom key; status 403 for candidate |
| EP-43 | EP-43 List All Admin Jobs (Active/Hidden/Trash) | status 200 for admin with `active_count`/`hidden_count`/`trash_count`/`jobs`; status 403 for candidate |
| EP-44 | EP-44 Admin Real-Time SSE Event Stream | status 200 `text/event-stream` for admin delivering `connected` and live `admin_event` payloads; status 401/403 for non-admin |
| EP-45 | EP-45 Batch Retry Raw Scraped Jobs | status 200 for admin resetting explicit `raw_ids` or `status_filter` (`rejected`/`failed`/`pending`/`all_retryable`) and re-running Stage 2–4 ETL; status 400 when neither provided; status 403 for candidate |
| EP-46 | EP-46 Candidate Real-Time SSE Event Stream | status 200 `text/event-stream` for any authenticated user delivering `connected`, `heartbeat`, and public `jobs_updated` events (filtering out admin-only topics); status 401 without valid JWT |
