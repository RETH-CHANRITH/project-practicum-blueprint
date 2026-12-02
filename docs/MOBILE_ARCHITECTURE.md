# JobMatch Mobile Application — Architecture & Technical Documentation

**Platform:** Flutter (Dart)  
**Backend:** FastAPI (Python) on port 8000  
**Database:** PostgreSQL (Docker)  
**Authentication:** JWT Bearer (Stored in FlutterSecureStorage)  
**State Management:** Provider / ChangeNotifier  
**Design System:** Figma Phase 4 Tokens (Primary: `#0072FF`, Success/Match: `#00D26A`)  

---

## 1. Architectural Pattern

JobMatch Mobile follows a **Feature-Based Architecture with Shared Core**.

This architecture separates global infrastructure, data contracts, and reusable components from domain features, ensuring:
- **High Cohesion:** Every feature owns its screens, state management providers, and feature-specific widgets.
- **Clean Separation of Concerns:** UI widgets never make raw HTTP calls; they interact solely with `Providers`, which delegate to `Repositories`.
- **Maintainability:** Clear file boundaries make it effortless to debug, test, and defend during thesis presentations.

```mermaid
graph TD
    UI[Screens & Feature Widgets] -->|Consumes & Listens| Prov[ChangeNotifier Providers]
    Prov -->|Calls Operations| Repo[Data Repositories]
    Repo -->|Executes Network Calls| ApiClient[ApiClient HTTP Client]
    Repo -->|Reads/Writes JWT| SecureStorage[SecureStorageService]
    ApiClient -->|REST JSON + Bearer JWT| Backend[FastAPI Backend /api/v1]
```

---

## 2. Complete Annotated Directory Structure

```text
mobile/
├── pubspec.yaml                             # Flutter dependencies (provider, http, flutter_secure_storage, google_fonts, intl, url_launcher) & assets/images/
├── assets/
│   ├── icons/                               # Official Facebook, Google & Telegram vector SVG icons
│   └── images/                              # Splash Earth (splash_earth.png), Auth Welcome (auth_welcome.png) & onboarding illustrations
├── test/
│   └── widget_test.dart                     # Smoke test verifying JobMatchApp renders
└── lib/
    ├── main.dart                            # Application bootstrap (WidgetsFlutterBinding & runApp)
    │
    ├── app/
    │   ├── app.dart                         # Root JobMatchApp MaterialApp with MultiProvider injection & AppTheme
    │   ├── app_page_routes.dart             # Native iPhone Cupertino right-to-left parallax & swipe-back transitions
    │   └── app_router.dart                  # Centralized named route generator (/, /onboarding, /login, /register, /main, /job-detail)
    │
    ├── core/
    │   ├── config/
    │   │   └── app_config.dart              # Dynamic base URL resolution (Android 10.0.2.2, iOS 127.0.0.1, Web localhost)
    │   ├── constants/
    │   │   └── app_constants.dart           # Storage keys, pagination limits, and layout dimensions
    │   ├── network/
    │   │   ├── api_client.dart              # Centralized HTTP client with automatic JWT token injection
    │   │   └── api_exceptions.dart          # Typed exceptions (Network, Unauthorized, Validation, Server)
    │   ├── theme/
    │   │   ├── app_colors.dart              # #0072FF (Primary), #00D26A (Match Green), neutral surfaces
    │   │   ├── app_text_styles.dart         # Inter typography scale via google_fonts (H1-H3, Body, Caption, Badge, Button)
    │   │   └── app_theme.dart               # Global Material 3 ThemeData definition
    │   └── utils/
    │       └── validators.dart              # Form validators (Email, password min 8 chars, confirm password, required fields)
    │
    ├── data/
    │   ├── models/
    │   │   ├── job_model.dart               # JobModel mapping FastAPI JobItemResponse and JobDetailResponse
    │   │   ├── match_recommendation.dart    # MatchRecommendation & MatchTier mapping FastAPI recommendation items
    │   │   └── user_model.dart              # UserModel and ProfileModel mapping FastAPI auth/profile schemas
    │   ├── repositories/
    │   │   ├── auth_repository.dart         # Sign In, Sign Up, profile GET/PUT, taxonomy skills
    │   │   ├── bookmarks_repository.dart    # Saved jobs GET, POST (save), DELETE (remove)
    │   │   ├── jobs_repository.dart         # Paginated jobs GET, search queries, vacancy detail GET
    │   │   └── matching_repository.dart     # Recommendation ranking GET with w_skill & w_semantic
    │   └── services/
    │       ├── secure_storage_service.dart  # Hardware keystore/keychain encrypted JWT token & role/email storage
    │       └── social_oauth_service.dart    # Native Google Sign-In & Facebook SDK token acquisition wrapper
    │
    ├── features/
    │   ├── auth/
    │   │   ├── models/
    │   │   │   ├── password_recovery_args.dart # Typed route arguments across Forgot -> Verify OTP -> Reset Password
    │   │   │   └── password_strength.dart   # 4-tier password strength evaluator (Weak/Fair/Good/Strong)
    │   │   ├── providers/
    │   │   │   └── auth_provider.dart       # Session state, login, register, profile update
    │   │   ├── screens/
    │   │   │   ├── auth_welcome_screen.dart # SCR-02 Entry: Wave gradient Welcome hub (Create Account / Log In)
    │   │   │   ├── forgot_password_screen.dart # SCR-02A: Step 1 Forgot Password (email/phone lookup)
    │   │   │   ├── login_screen.dart        # SCR-02: Wave-header rounded sheet Login screen
    │   │   │   ├── register_screen.dart     # SCR-02: Wave-header rounded sheet Register screen
    │   │   │   ├── reset_password_screen.dart # SCR-02C: Step 3 Create New Password & Success view
    │   │   │   └── verify_reset_otp_screen.dart # SCR-02B: Step 2 Dedicated 6-box Email OTP verification
    │   │   └── widgets/
    │   │       ├── auth_card_scaffold.dart  # Shared wave header + overlapping white form card shell
    │   │       ├── auth_gradient_button.dart # Brand blue-to-mint pill CTA button with loading state
    │   │       ├── auth_pill_field.dart     # Sleek rounded auth text field with error/focus border
    │   │       ├── auth_wave_header.dart    # Brand gradient top banner with concentric arcs & Back CTA
    │   │       ├── otp_pin_input.dart       # Interactive 6-digit animated OTP pin box input
    │   │       ├── password_strength_meter.dart # Animated 4-segment strength bar & criteria chips
    │   │       ├── recovery_feedback.dart   # Consistent floating SnackBar helper for recovery flow
    │   │       ├── recovery_success_view.dart # Animated confirmation card after password reset
    │   │       ├── social_auth_section.dart # "Sign in with" divider & Facebook/Google/Telegram OAuth triggers
    │   │       ├── social_brand_icons.dart  # Official SVG brand icons (Facebook, Google, Telegram)
    │   │       └── telegram_auth_sheet.dart # Bottom sheet orchestrating Telegram Bot deep-link verification
    │   ├── bookmarks/
    │   │   ├── providers/
    │   │   │   └── bookmarks_provider.dart  # Saved jobs state with instant O(1) bookmark lookup
    │   │   └── screens/
    │   │       └── bookmarks_screen.dart    # SCR-06: Saved vacancies list
    │   ├── home/
    │   │   ├── providers/
    │   │   │   └── jobs_provider.dart       # Job feed, search, client-side source chips, pagination
    │   │   ├── screens/
    │   │   │   └── home_screen.dart         # SCR-03: Feed with search bar & source chips
    │   │   └── widgets/
    │   │       └── filter_bottom_sheet.dart # SCR-08: Slide-up modal for location, category, level filters
    │   ├── jobs/
    │   │   ├── screens/
    │   │   │   └── job_detail_screen.dart   # SCR-04: Full job specification & external apply button
    │   │   └── widgets/
    │   │       └── job_meta_card.dart       # Salary, experience, and source platform badge container
    │   ├── matching/
    │   │   ├── providers/
    │   │   │   └── matching_provider.dart   # AI recommendation rankings state
    │   │   ├── screens/
    │   │   │   └── matching_screen.dart     # SCR-05: AI recommendations & matched/missing skills
    │   │   └── widgets/
    │   │       └── match_breakdown_card.dart # Gauge + job info + explainability skill chips
    │   ├── navigation/
    │   │   └── screens/
    │   │       └── main_navigation_screen.dart # 4-tab bottom navigation shell (Jobs, Matches, Saved, Profile)
    │   ├── onboarding/
    │   │   ├── models/
    │   │   │   └── onboarding_slide.dart    # Immutable 3-slide onboarding data model & visual types
    │   │   ├── widgets/
    │   │   │   ├── onboarding_animated_text.dart # Smooth letter-by-letter headline reveal & subtitle fade
    │   │   │   ├── onboarding_bottom_bar.dart   # Curved wave-dome tray + Mint Get Started / Next pill
    │   │   │   ├── onboarding_illustration.dart # Editorial black-ink & mint vector illustrations per slide
    │   │   │   ├── onboarding_indicator.dart    # Animated 3-dot page indicator
    │   │   │   └── onboarding_skip_button.dart  # Top-right jade-mint Skip pill button
    │   │   └── screens/
    │   │       └── onboarding_screen.dart   # SCR-01 (Welcome): 3-slide PageView coordinator
    │   ├── profile/
    │   │   ├── models/
    │   │   │   └── profile_setup_options.dart # Presets for roles, experience, education, locations & salaries
    │   │   ├── widgets/
    │   │   │   ├── setup_action_button.dart # Brand-gradient full-width pill action CTA
    │   │   │   ├── setup_add_custom_sheet.dart # Reusable + Add pill & custom input bottom sheet
    │   │   │   ├── setup_experience_step.dart # Step 2: Experience level & education chips
    │   │   │   ├── setup_preferences_step.dart # Step 3: Preferred location & expected salary tiles
    │   │   │   ├── setup_role_step.dart     # Step 1: Full name & career role chips/input
    │   │   │   ├── setup_selectable_chip.dart # Reusable animated selectable pill/card chip
    │   │   │   ├── setup_skills_step.dart   # Step 4: Searchable multi-select AI matching skill chips
    │   │   │   └── setup_step_header.dart   # Top step indicator, skip action & animated progress bar
    │   │   └── screens/
    │   │       ├── profile_screen.dart      # SCR-07: Candidate info & interactive skill chips
    │   │       └── profile_setup_screen.dart # SCR-07 Wizard: 4-step first-login onboarding coordinator
    │   └── splash/
    │       ├── models/
    │       │   ├── cambodia_geo_data.dart     # Simplified OSM Cambodia mainland & 25-province polygons
    │       │   ├── cambodia_map_data.dart     # Geographic projection, Tonle Sap/Mekong & 10 province pins
    │       │   └── splash_expression.dart     # 16 mascot eye poses morphing smoothly during load
    │       ├── widgets/
    │       │   ├── cambodia_map_painter.dart  # Real 25-province Cambodia map, waterways, arcs & pins
    │       │   ├── cosmic_backdrop.dart       # Deep ocean-emerald cosmic sky, stardust & orbit arcs
    │       │   ├── earth_to_cambodia_hero.dart # Spinning Earth -> ripples -> Cambodia map hero
    │       │   ├── splash_brand_title.dart    # Letter-by-letter "JobMatch Cambodia" + subtitle reveal
    │       │   └── splash_expression_loader.dart # Jade-mint expressive mascot loader icon
    │       └── screens/
    │           └── splash_screen.dart         # Cosmic splash screen & JWT session check (/main or /onboarding)
    │
    ├── shared/
    │   └── widgets/
    │       ├── custom_button.dart           # Primary and outlined action buttons with loading spinner
    │       ├── custom_text_field.dart       # Form text field with error borders and toggle icons
    │       ├── empty_state_view.dart        # SCR-09 (Figma): Empty / zero-result / error fallback view with retry CTA
    │       ├── job_card.dart                # Reusable card with logo, title, salary, source, gauge
    │       └── match_gauge.dart             # Active circular percentage AI match gauge widget
    │
    └── widgets/
        └── match_gauge.dart                 # Legacy empty placeholder (0 bytes, unused; use shared/widgets/match_gauge.dart)
```

---

## 3. Core Layer Details

### 3.1 Network & Dynamic Base URL Resolution (`app_config.dart`)
Mobile devices, emulators, and browsers route network calls differently to a local development machine:
- **Android Emulator:** Maps to `http://10.0.2.2:8000/api/v1`
- **iOS Simulator / macOS Desktop:** Maps to `http://127.0.0.1:8000/api/v1`
- **Flutter Web:** Maps to `http://localhost:8000/api/v1`

`AppConfig.apiBaseUrl` automatically resolves the correct IP at runtime without modifying code.

### 3.2 Secure Token Storage (`secure_storage_service.dart`)
JWT authentication tokens are never stored in plain `SharedPreferences`. They are stored using `FlutterSecureStorage`:
- **Android:** Hardware-backed Keystore with AES-GCM encryption.
- **iOS:** Keychain with `first_unlock` accessibility.

---

## 4. State Management (Provider & ChangeNotifier)

State is managed reactively using Flutter's official `Provider` package (`provider: ^6.1.5+1`).

```mermaid
graph LR
    subgraph MultiProvider at App Root
        AP[AuthProvider]
        JP[JobsProvider]
        MP[MatchingProvider]
        BP[BookmarksProvider]
    end
    AP -->|Session State| UI[Flutter Screens]
    JP -->|Job Feed & Filters| UI
    MP -->|AI Match Rankings| UI
    BP -->|O 1 Bookmarks Set| UI
```

1. **`AuthProvider`:** Controls user session, authentication lifecycle, profile synchronization, and taxonomy skills.
2. **`JobsProvider`:** Manages the active job list, search queries, source chips (*All, JobNet, BongThom, Khmer24, Telegram*), category filters, and infinite-scroll pagination (`loadMoreJobs()`).
3. **`MatchingProvider`:** Coordinates with the backend AI hybrid matching engine. Supports dynamic ranking weights (`w_skill=0.7`, `w_semantic=0.3`) and stores explainable skill matches.
4. **`BookmarksProvider`:** Stores bookmarked vacancies. Uses an internal `Set<int>` for instant $O(1)$ bookmark checks on job cards and supports optimistic UI toggling.

---

## 5. Screen Inventory & Flow

| Screen ID | Screen Name | Route | Description |
|---|---|---|---|
| **Splash** | Splash Screen (`SplashScreen`) | `/` | Cosmic space-to-Earth zoom (`0.00s -> 2.70s`) into real 25-province Cambodia map & 10 province pins, letter-by-letter `"JobMatch Cambodia"`, and jade-mint 16-expression loader (`4.55s`) + iPhone right-to-left glide (`700ms`) -> `/onboarding` or `/main`. |
| **SCR-01** | Onboarding / Welcome (`OnboardingScreen`) | `/onboarding` | 3-slide PageView carousel with editorial illustrations, jade-mint `Skip` (`-> /login`), and wide wave dome cradling Mint `Get Started` → `Next` → `Next` (`-> /login`). |
| **SCR-02** | Login Screen | `/login` | Email/password sign-in with client-side validation and backend authentication. |
| **SCR-02** | Register Screen | `/register` | Account registration with minimum 8-character password constraint. |
| **SCR-03** | Home Job Feed | `/main` (Tab 0) | Aggregated job listings with search, source filter chips, and pull-to-refresh. |
| **SCR-04** | Job Detail View | `/job-detail` | Detailed requirements, metadata card, and *"Apply on Original Website"* CTA. |
| **SCR-05** | AI Recommendations | `/main` (Tab 1) | Personalized jobs sorted by match score with matched skills and missing skills breakdown. |
| **SCR-06** | Bookmarks | `/main` (Tab 2) | Saved jobs list with instant un-save toggle and direct detail navigation. |
| **SCR-07** | Candidate Profile | `/main` (Tab 3) | Edit candidate role, experience level, interactive skill chips, and Sign Out. |
| **SCR-08** | Filter Bottom Sheet | Modal Sheet | Slide-up modal for location, job category, and experience level filtering. |
| **SCR-09** | Empty & Error States (`EmptyStateView`) | Embedded Component | Graceful empty / zero-result / error fallback view with retry or clear-filters CTA (matches Figma `SCR-09`). |
| **Shell** | Main Navigation (`MainNavigationScreen`) | `/main` | 4-tab bottom navigation shell (`Jobs`, `Matches`, `Saved`, `Profile`). |

---

## 6. Backend API Endpoint Mappings

All mobile repositories connect to the FastAPI `/api/v1` surface below:

| Feature | HTTP Method | FastAPI Backend Endpoint | Mobile Repository Method | Status / Integration Note |
|---|---|---|---|---|
| **Register** | `POST` | `/api/v1/auth/register` | `AuthRepository.register()` | Aligned |
| **Login** | `POST` | `/api/v1/auth/login` | `AuthRepository.login()` | Aligned |
| **Profile** | `GET` | `/api/v1/profile` | `AuthRepository.getProfile()` | Aligned |
| **Update Profile** | `PUT` | `/api/v1/profile` | `AuthRepository.updateProfile()` | Aligned |
| **Skills Taxonomy** | `GET` | `/api/v1/skills` | `AuthRepository.getAvailableSkills()` | Aligned |
| **Job Feed** | `GET` | `/api/v1/jobs` | `JobsRepository.getJobs()` | Aligned (`search`, `job_category`, `experience_level`, `location`, `skip`, `limit`) |
| **Job Details** | `GET` | `/api/v1/jobs/{id}` | `JobsRepository.getJobDetail()` | Aligned |
| **AI Matching** | `GET` | `/api/v1/recommendations` | `MatchingRepository.getRecommendations()` | Aligned (`w_skill`, `w_semantic`) |
| **Get Bookmarks** | `GET` | `/api/v1/saved-jobs` | `BookmarksRepository.getBookmarks()` | Aligned |
| **Save Bookmark** | `POST` | `/api/v1/saved-jobs/{job_id}` | `BookmarksRepository.saveJob()` | Aligned |
| **Remove Bookmark**| `DELETE` | `/api/v1/saved-jobs/{job_id}` | `BookmarksRepository.removeJob()` | Aligned |

---

## 7. Developer Commands & Quality Checks

Run the following commands inside the `mobile/` directory:

```bash
# 1. Fetch dependencies
flutter pub get

# 2. Run static analysis (verifies types, null-safety, and linting)
flutter analyze

# 3. Run automated tests
flutter test

# 4. Start the app on connected device / emulator
flutter run
```
