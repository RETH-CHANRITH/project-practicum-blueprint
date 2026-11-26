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
mobile/lib/
│
├── main.dart                                # Application bootstrap (WidgetsFlutterBinding & runApp)
│
├── app/
│   ├── app.dart                             # Root MaterialApp with MultiProvider injection & AppTheme
│   └── app_router.dart                      # Centralized named route generator and navigation guards
│
├── core/
│   ├── config/
│   │   └── app_config.dart                  # Dynamic base URL resolution (Android 10.0.2.2, iOS 127.0.0.1, Web)
│   ├── theme/
│   │   ├── app_theme.dart                   # Global Material 3 ThemeData definition
│   │   ├── app_colors.dart                  # #0072FF (Primary), #00D26A (Match Green), neutral surfaces
│   │   └── app_text_styles.dart             # Inter typography scale (H1, H2, H3, Body, Caption)
│   ├── constants/
│   │   └── app_constants.dart               # Storage keys, pagination limits, and layout dimensions
│   ├── network/
│   │   ├── api_client.dart                  # Centralized HTTP client with automatic JWT token injection
│   │   └── api_exceptions.dart              # Typed exceptions (Network, Unauthorized, Validation, Server)
│   └── utils/
│       └── validators.dart                  # Form validators (Email, password min 8 chars, required fields)
│
├── data/
│   ├── models/
│   │   ├── user_model.dart                  # UserModel and ProfileModel mapping FastAPI schemas
│   │   ├── job_model.dart                   # JobItemResponse and JobDetailResponse
│   │   └── match_recommendation.dart        # RecommendationItemResponse with match percentage tiers
│   ├── services/
│   │   └── secure_storage_service.dart      # Hardware keystore/keychain encrypted JWT token storage
│   └── repositories/
│       ├── auth_repository.dart             # Sign In, Sign Up, profile GET/PUT, taxonomy skills
│       ├── jobs_repository.dart             # Paginated jobs GET, search queries, vacancy detail GET
│       ├── matching_repository.dart         # Recommendation ranking GET with w_skill & w_semantic
│       └── bookmarks_repository.dart        # Saved jobs GET, POST (save), DELETE (remove)
│
├── features/
│   ├── splash/
│   │   └── splash_screen.dart               # SCR-01: Splash branding and automatic session check
│   ├── auth/
│   │   ├── providers/
│   │   │   └── auth_provider.dart           # Session state, login, register, profile update
│   │   ├── screens/
│   │   │   ├── login_screen.dart            # SCR-02: Sign In screen with validation
│   │   │   └── register_screen.dart         # SCR-02: Sign Up screen
│   │   └── widgets/
│   │       └── auth_header.dart             # Reusable auth logo, title, and subtitle header
│   ├── home/
│   │   ├── providers/
│   │   │   └── jobs_provider.dart           # Job feed, search, multi-source filters, pagination
│   │   ├── screens/
│   │   │   └── home_screen.dart             # SCR-03: Feed with search bar & source chips
│   │   └── widgets/
│   │       └── filter_bottom_sheet.dart     # SCR-08: Slide-up modal for location, category, level filters
│   ├── jobs/
│   │   ├── screens/
│   │   │   └── job_detail_screen.dart       # SCR-04: Full job specification & external apply button
│   │   └── widgets/
│   │       └── job_meta_card.dart           # Salary, experience, and source platform badge container
│   ├── matching/
│   │   ├── providers/
│   │   │   └── matching_provider.dart       # AI recommendation rankings state
│   │   ├── screens/
│   │   │   └── matching_screen.dart         # SCR-05: AI recommendations & matched/missing skills
│   │   └── widgets/
│   │       └── match_breakdown_card.dart    # Gauge + job info + explainability skill chips
│   ├── bookmarks/
│   │   ├── providers/
│   │   │   └── bookmarks_provider.dart      # Saved jobs state with instant O(1) bookmark lookup
│   │   └── screens/
│   │       └── bookmarks_screen.dart        # SCR-06: Saved vacancies list
│   ├── profile/
│   │   └── screens/
│   │       └── profile_screen.dart          # SCR-07: Candidate info & interactive skill chips
│   └── navigation/
│       └── screens/
│           └── main_navigation_screen.dart  # SCR-09: 4-tab bottom navigation shell
│
└── shared/
    └── widgets/
        ├── job_card.dart                    # Reusable card with logo, title, salary, source, gauge
        ├── match_gauge.dart                 # Circular percentage AI match gauge
        ├── custom_button.dart               # Primary and outlined action buttons with loading spinner
        ├── custom_text_field.dart           # Form text field with error borders and toggle icons
        └── empty_state_view.dart            # Empty / zero-result / error fallback view with retry CTA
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
| **SCR-01** | Splash Screen | `/` | Checks `SecureStorageService` for stored JWT. Routes to `/main` if logged in, otherwise `/login`. |
| **SCR-02** | Login Screen | `/login` | Email/password sign-in with client-side validation and backend authentication. |
| **SCR-02** | Register Screen | `/register` | Account registration with minimum 8-character password constraint. |
| **SCR-03** | Home Job Feed | `/main` (Tab 0) | Aggregated job listings with search, source filter chips, and pull-to-refresh. |
| **SCR-04** | Job Detail View | `/job-detail` | Detailed requirements, metadata card, and *"Apply on Original Website"* CTA. |
| **SCR-05** | AI Recommendations | `/main` (Tab 1) | Personalized jobs sorted by match score with matched skills and missing skills breakdown. |
| **SCR-06** | Bookmarks | `/main` (Tab 2) | Saved jobs list with instant un-save toggle and direct detail navigation. |
| **SCR-07** | Candidate Profile | `/main` (Tab 3) | Edit candidate role, experience level, interactive skill chips, and Sign Out. |
| **SCR-08** | Filter Bottom Sheet | Modal Sheet | Slide-up modal for location, job category, and experience level filtering. |
| **SCR-09** | Main Navigation | `/main` | 4-tab bottom navigation shell (`Jobs`, `Matches`, `Saved`, `Profile`). |

---

## 6. Backend API Endpoint Mappings

All mobile repositories integrate directly with existing FastAPI routes:

| Feature | HTTP Method | Endpoint | Mobile Repository Method |
|---|---|---|---|
| **Register** | `POST` | `/api/v1/auth/register` | `AuthRepository.register()` |
| **Login** | `POST` | `/api/v1/auth/login` | `AuthRepository.login()` |
| **Profile** | `GET` | `/api/v1/profile` | `AuthRepository.getProfile()` |
| **Update Profile** | `PUT` | `/api/v1/profile` | `AuthRepository.updateProfile()` |
| **Skills Taxonomy** | `GET` | `/api/v1/skills` | `AuthRepository.getAvailableSkills()` |
| **Job Feed** | `GET` | `/api/v1/jobs` | `JobsRepository.getJobs()` |
| **Job Details** | `GET` | `/api/v1/jobs/{id}` | `JobsRepository.getJobDetail()` |
| **AI Matching** | `GET` | `/api/v1/matching/recommendations` | `MatchingRepository.getRecommendations()` |
| **Get Bookmarks** | `GET` | `/api/v1/saved-jobs` | `BookmarksRepository.getBookmarks()` |
| **Save Bookmark** | `POST` | `/api/v1/saved-jobs/{job_id}` | `BookmarksRepository.saveJob()` |
| **Remove Bookmark**| `DELETE` | `/api/v1/saved-jobs/{job_id}` | `BookmarksRepository.removeJob()` |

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
