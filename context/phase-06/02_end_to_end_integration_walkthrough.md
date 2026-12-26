# Phase 6.2 — End-to-End Integration Walkthrough

**Objective:** Connect every designed Flutter screen to the live FastAPI backend on Render Cloud (`https://jobmatchcambodia.app/api/v1`) and verify full end-to-end user journeys on both Android Emulator and physical iOS device.

**Status:** In Progress · **Last updated:** 2026-12-26

## Done When

- [x] Every Must-Have screen has Status "Done" in the integration checklist
- [x] Each screen only uses endpoints verified in Phase 5 (`5,428/5,428` backend tests + `47/47` Flutter widget tests passing)
- [x] The alpha demo script runs end-to-end against the live Render Cloud backend (`https://jobmatchcambodia.app`)
- [ ] Record and attach the 2–4 minute alpha demo video link

## 1. Integration Checklist

| Screen ID | Figma frame / Feature | Client component (file) | Endpoint(s) | Loading / empty / error handled | Matches Figma | Status |
|---|---|---|---|---|---|---|
| SCR-00 | Splash & Onboarding | `mobile/lib/features/splash/screens/splash_screen.dart`, `mobile/lib/features/onboarding/screens/onboarding_screen.dart` | Session restore via `EP-03` (`GET /auth/me`) | Yes | Yes | Done |
| SCR-01 | Login, Register & Password Recovery | `mobile/lib/features/auth/screens/login_screen.dart`, `register_screen.dart`, `forgot_password_screen.dart`, `verify_reset_otp_screen.dart`, `reset_password_screen.dart` | `EP-01` (`POST /auth/register` with `full_name`), `EP-02` (`POST /auth/login`), `EP-26`–`EP-28` (OTP reset), Google & Facebook OAuth | Yes | Yes | Done |
| SCR-02 | Profile Setup Wizard (4 steps) | `mobile/lib/features/profile/screens/profile_setup_screen.dart` | `EP-04` (`GET /profile`), `EP-05` (`PUT /profile`), `EP-06` (`GET /skills`) | Yes | Yes | Done |
| SCR-03 | Home Job Feed & Multi-Source Filter | `mobile/lib/features/home/screens/home_screen.dart` | `EP-07` (`GET /jobs` with `source=Telegram` matching `@channel` & `t.me/`), `EP-10` (`GET /recommendations`) | Yes | Yes | Done |
| SCR-04 | Job Detail, Map, Apply & Company | `mobile/lib/features/jobs/screens/job_detail_screen.dart`, `mobile/lib/features/companies/screens/company_profile_screen.dart` | `EP-08` (`GET /jobs/{id}`), `GET /companies/{id}` | Yes | Yes | Done |
| SCR-05 | Explore / Bilingual Search | `mobile/lib/features/search/screens/search_screen.dart` | `EP-07` (`GET /jobs?search=...&location=...&job_category=...&experience_level=...`) | Yes | Yes | Done |
| SCR-06 | AI Recommendations & Career Chat | `mobile/lib/features/matching/screens/matching_screen.dart`, `widgets/ai_career_chat_sheet.dart` | `EP-10` (`GET /recommendations`), `EP-21` (`POST /chat`) | Yes | Yes | Done |
| SCR-07 | Profile, Appearance, Language & Logout | `mobile/lib/features/profile/screens/profile_screen.dart`, `widgets/logout_confirm_dialog.dart`, `widgets/profile_season_sheet.dart`, `widgets/profile_banner_sheet.dart` | `EP-04`, `EP-05`, `EP-06`, per-`userId` encrypted preferences (`Light/Dark/Auto`, 10 accents, `EN/KM`, Font Scale, `Snow/Rainy/Dry/Auto/Off`, 12 cover templates incl. Angkor Sunrise & Angkor Twilight + custom photo) | Yes | Yes | Done |
| SCR-08 | Saved Jobs (Bookmarks) | `mobile/lib/features/bookmarks/screens/bookmarks_screen.dart` | `GET /saved-jobs`, `POST /saved-jobs/{id}`, `DELETE /saved-jobs/{id}` | Yes | Yes | Done |
| SCR-09 | Real-Time Notifications & Native Alerts | `mobile/lib/features/notifications/screens/notifications_screen.dart`, `widgets/realtime_notification_banner.dart`, `data/services/local_notification_service.dart` | `EP-10` (`GET /recommendations` live polling + app resume) + instant Apply triggers + iOS Notification Center / Android OS alerts | Yes | Yes | Done |

## 2. Working Alpha Demo Script

**Journey demonstrated:** Complete Candidate Flow — Register/Login → Profile & Skills → Multi-Source Job Discovery (Telegram / BongThom / LinkedIn / JobNet) → AI Matching & Gemini Chat → Apply + Real-Time Native Notification → Save & Profile Settings.

Before the demo:

- [x] Live Render PostgreSQL 18 database (`jobmatch-db`) is actively updated every 2 hours by `jobmatch-scraper` (`968+` active Cambodian jobs: `353+` LinkedIn via Monid, `299+` Telegram across 10 channels, plus CamHR, BongThom, CamboJob, Jobify, JobNet, ReliefWeb)
- [x] Live Render FastAPI API (`https://jobmatchcambodia.app/health`) returns `"ok"`
- [x] Release iOS build verified on physical iPhone 11 Pro Max (`RITH`, iOS 27.0.1), iPhone 17 Pro Max Simulator (iOS 27.0), and Pixel 10 Pro XL Android Emulator (all default to `https://jobmatchcambodia.app/api/v1`)

| Step | Do | Expected on screen | Backend / System evidence |
|---|---|---|---|
| 1 | Open **JobMatch** and register a new account with **Full Name**, Email, Phone, and Password (or sign in as `dara@example.com` / `Password123!` on local DB) | Greeting on Home immediately displays the candidate's real name; new accounts start cleanly in Light Mode + Season Off with strict per-`userId` preference isolation | `POST /api/v1/auth/register` or `POST /api/v1/auth/login` → `200/201`, JWT stored in `FlutterSecureStorage`, `profiles.full_name` saved in PostgreSQL |
| 2 | Tap the **Telegram**, **LinkedIn**, and **BongThom** source chips on Home and pull down to refresh | Feed dynamically filters newly scraped Telegram (`@camhrjobs`, `@internshipscambodia`, etc.), Monid LinkedIn Cambodia, and BongThom jobs with branded source pills | `GET /api/v1/jobs?source=Telegram` → `200` (`299+` jobs); `GET /api/v1/jobs?source=LinkedIn` → `200` (`353+` jobs) |
| 3 | Open the **Matches** tab and tap **Ask AI** | Jobs ranked by per-user skill + profile alignment (`preferred_role`, `preferred_location`, `experience_level`) with match gauge and missing skills; Gemini career assistant answers in EN/KM | `GET /api/v1/recommendations` → `200`, `POST /api/v1/chat/career-assistant` → `200` |
| 4 | Tap any job → review salary, map, skills, and company info → tap **Apply Now** | Instant **Application Submitted** alert fires both as an in-app frosted banner (with JobMatch/company logo) and in **iOS Notification Center / Android Status Bar**; entry appears in **Apply History** & **Notifications** | External apply URL launched, local `NotificationsProvider` + `ApplyHistoryProvider` persisted, native OS notification delivered |
| 5 | Tap the notification from iOS Notification Center or **Notifications** screen | Navigates directly to that exact job on `JobDetailScreen` with smooth slide transition | `AppRouter.jobDetail` pushed with matched `JobModel` |
| 6 | Open **Profile** → toggle **Dark Mode** / **Khmer (`ភាសាខ្មែរ`)** → tap **Log Out** | Entire app switches theme & language live; redesigned **Log Out** modal shows account summary & cloud-sync reassurance, then signs out cleanly to `LoginScreen` | All in-memory providers cleared + JWT removed from `FlutterSecureStorage` |

Alpha demo recording (2–4 minutes, viewable by your advisor): *[Pending — record before Phase 6 submission]*
