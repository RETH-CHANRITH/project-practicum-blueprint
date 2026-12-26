# Phase 6.1 — Client Architecture & State

**Objective:** Plan and document how the Flutter mobile client (`mobile/`) is organised, how UI and server state are separated, and how all requests communicate with the FastAPI backend through a single API service layer.

**Status:** In Progress · **Last updated:** 2026-12-27

## Done When

- [x] The folder tree matches the code in `mobile/lib/`, and the component hierarchy is documented
- [x] The state management choice (`Provider`) has a clear rationale
- [x] The JWT authentication token is stored in encrypted `FlutterSecureStorage`
- [x] All six API service layer responsibilities are implemented and mapped to code

## 1. Client Folder Architecture

Strict feature-first modular layout inside `mobile/lib/` (enforced by `.cursor/rules/modular-structure.mdc`):

```text
mobile/lib/
├── main.dart
├── app/
│   ├── app.dart
│   ├── app_page_routes.dart
│   ├── app_router.dart
│   └── swipe_back_route.dart
├── core/
│   ├── config/app_config.dart
│   ├── constants/app_constants.dart
│   ├── localization/app_strings.dart
│   ├── network/
│   │   ├── api_client.dart
│   │   └── api_exceptions.dart
│   ├── theme/
│   │   ├── app_colors.dart
│   │   ├── app_text_styles.dart
│   │   ├── app_theme.dart
│   │   └── app_theme_colors.dart
│   └── utils/
│       ├── cambodia_province_locator.dart
│       ├── job_formatters.dart
│       ├── time_ago.dart
│       └── validators.dart
├── data/
│   ├── models/          (app_notification, apply_history_item, chat_message_model, company_model, job_model, match_recommendation, user_model)
│   ├── repositories/    (auth, bookmarks, chat, companies, jobs, matching)
│   └── services/        (apply_history_storage, background_job_alert_service, local_notification_service, location_service, notification_storage, realtime_events_service, secure_storage_service, social_oauth_service)
├── features/
│   ├── auth/            (models, providers, screens, widgets)
│   ├── bookmarks/       (providers, screens, widgets)
│   ├── companies/       (screens)
│   ├── home/            (providers, screens, widgets)
│   ├── jobs/            (screens, services, utils, widgets)
│   ├── matching/        (providers, screens, widgets)
│   ├── navigation/      (screens, widgets)
│   ├── notifications/   (providers, screens, widgets)
│   ├── onboarding/      (models, screens, widgets)
│   ├── profile/         (models, providers, screens, widgets)
│   ├── search/          (screens, widgets)
│   └── splash/          (models, screens, widgets)
└── shared/
    ├── models/          (season_atmosphere_mode)
    └── widgets/         (company_avatar, custom_button, empty_state_view, floating_glass_top_bar, job_card, match_gauge, notched_card_surface, press_scale, scroll_to_top_button, season_atmosphere_overlay, season_atmosphere_painter, snow_cap_overlay, source_badge_pill, staggered_entrance, theme_reveal_overlay)
```

## 2. Component Hierarchy

| Screen (SCR-xx) | Main components | Shared components used |
|---|---|---|
| SCR-00 Splash & Onboarding | `SplashScreen` (`EarthToCambodiaHero`, `SplashBrandTitle`), `OnboardingScreen` | `CustomButton`, `PressScale` |
| SCR-01 Auth & Registration | `AuthWelcomeScreen`, `LoginScreen`, `RegisterScreen`, `ForgotPasswordScreen`, `VerifyResetOtpScreen`, `ResetPasswordScreen` | `CustomButton`, `PressScale` |
| SCR-02 Profile Setup Wizard | `ProfileSetupScreen` (4-step wizard: Identity, Role/Location, Skills, Experience/Salary) | `CustomButton`, `StaggeredEntrance` |
| SCR-03 Home Job Feed | `HomeScreen`, `HomeHeader` (`LiveLocationPill`, `NotificationBellButton`), `HomeSearchBar`, `HomeSourceChips`, `SuggestedJobsDeck`, `FilterBottomSheet` | `JobCard`, `SourceBadgePill`, `CompanyAvatar`, `EmptyStateView`, `ScrollToTopButton`, `StaggeredEntrance`, `SnowCapOverlay`, `SeasonAtmosphereBackdrop` |
| SCR-04 Job Detail & Company | `JobDetailScreen`, `JobMetaCard`, `JobMissingSkillsCard`, `JobDescriptionCard`, `JobLocationMapCard`, `JobContactCard`, `JobCompanyCard`, `FloatingApplyBar`, `CompanyProfileScreen` | `CompanyAvatar`, `SourceBadgePill`, `PressScale`, `StaggeredEntrance`, `SnowCapOverlay`, `SeasonAtmosphereBackdrop` |
| SCR-05 Explore / Search Jobs | `SearchScreen`, `SearchExploreSection`, `FilterBottomSheet`, `AllJobsScreen`, `AllJobsSearchBar` | `JobCard`, `EmptyStateView`, `StaggeredEntrance`, `SnowCapOverlay`, `SeasonAtmosphereBackdrop` |
| SCR-06 AI Recommendations & Chat | `MatchingScreen`, `MatchFilterChips`, `AiCareerChatSheet` | `JobCard`, `MatchGauge`, `EmptyStateView`, `StaggeredEntrance`, `SnowCapOverlay`, `SeasonAtmosphereBackdrop` |
| SCR-07 Candidate Profile & Settings | `ProfileScreen`, `ProfileHeroHeader`, `ProfileStatsBar`, `ProfileMenuTile`, `ProfileAccountSheet`, `ProfileSkillsSheet`, `ProfileThemeSheet`, `ProfileSeasonSheet`, `ProfileAccentColorSheet`, `ProfileFontSizeSheet`, `ProfileLanguageSheet`, `ProfileSecuritySheet`, `ProfileApplyHistorySheet`, `LogoutConfirmDialog` | `PressScale`, `StaggeredEntrance`, `ThemeRevealOverlay`, `SnowCapOverlay` |
| SCR-08 Saved Jobs (Bookmarks) | `BookmarksScreen`, `SavedJobsHeader` | `JobCard`, `EmptyStateView`, `StaggeredEntrance`, `SnowCapOverlay` |
| SCR-09 Real-Time Notifications | `NotificationsScreen`, `NotificationSegmentedTabs`, `NotificationFeedItem`, `NotificationLogoBadge`, `RealtimeNotificationBanner`, `NotificationBellButton` | `PressScale`, `StaggeredEntrance`, `SnowCapOverlay`, `SeasonAtmosphereBackdrop` |

## 3. State Management Strategy

| Decision | Choice | Why |
|---|---|---|
| State management library | `Provider` (`ChangeNotifierProvider` + `MultiProvider` in `app/app.dart`) | Official Flutter-recommended lightweight architecture; cleanly separates 9 feature providers (`AuthProvider`, `JobsProvider`, `LocationProvider`, `MatchingProvider`, `AiChatProvider`, `BookmarksProvider`, `ApplyHistoryProvider`, `NotificationsProvider`, `PreferencesProvider`) without heavy boilerplate. |
| How server data is fetched and cached | Repository pattern (`data/repositories/*`) called by feature `ChangeNotifier` providers; keeps loaded lists in memory during background refreshes so screens never flash blank, with pull-to-refresh and pagination (`JobsProvider`). | Clean separation of HTTP serialization from UI widgets, easy unit/widget testing, and smooth zero-flicker refresh UX. |
| Where the login token is stored | `FlutterSecureStorage` via `SecureStorageService` (`mobile/lib/data/services/secure_storage_service.dart` — iOS Keychain / Android EncryptedSharedPreferences). | Never stores JWT tokens in plain `SharedPreferences` or unencrypted files. |

## 4. API Service Layer

All backend API traffic flows through `ApiClient` (`mobile/lib/core/network/api_client.dart`).

| # | Responsibility | File / function | Done (Yes/No) |
|---|---|---|---|
| 1 | Reads the base URL from environment config (never hard-coded in screens) | `mobile/lib/core/config/app_config.dart` (`AppConfig.apiBaseUrl` via `--dart-define=API_BASE_URL`, defaulting to live Render Cloud URL) | Yes |
| 2 | Attaches `Authorization: Bearer <token>` to protected requests | `mobile/lib/core/network/api_client.dart` (`_buildHeaders(requiresAuth: true)` reading token from `SecureStorageService`) | Yes |
| 3 | Applies a request timeout | `mobile/lib/core/network/api_client.dart` (`AppConfig.connectTimeout` / `.timeout(...)` on all HTTP methods) | Yes |
| 4 | Converts backend error responses into one typed exception class | `mobile/lib/core/network/api_exceptions.dart` (`ApiException`, `UnauthorizedException`, `NetworkException`, `ValidationException`) | Yes |
| 5 | Handles 401 unauthorized responses safely on protected calls | `ApiClient` throws `UnauthorizedException`; providers clear session state (`AuthProvider.logout()`, `MatchingProvider.clear()`, `BookmarksProvider.clear()`, `NotificationsProvider.clearMemory()`) and prompt/redirect to `LoginScreen` | Yes |
| 6 | Contains no secrets (no DB passwords, SMTP keys, or Gemini API keys in client) | Verified across `mobile/lib/core/config/app_config.dart` — all AI, scraping, and email secrets remain exclusively on the Render FastAPI backend | Yes |

## 5. Error Handling UX

| Situation | What the user sees |
|---|---|
| No internet / timeout | Clean inline error state with retry CTA (`EmptyStateView`) or floating `SnackBar` explaining connection issue without crashing. |
| 400 / 422 validation error | Field-level red validation text directly under the invalid input (email, phone, full name, password, OTP) before and after submit. |
| 401 not logged in / expired session | Clear "Sign In Required" `EmptyStateView` with `Sign In` button or redirect to `LoginScreen`. |
| 403 / 404 | Graceful fallback message (e.g., job no longer available / action not permitted) without white-screen crashes. |
| 500 server error | Friendly generic retry message (`"Something went wrong. Please try again."`) while preserving already-loaded lists when refreshing. |
