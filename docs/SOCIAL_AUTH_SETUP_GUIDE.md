# Social Authentication Setup Guide (Google, Facebook & Telegram)

**Scope:** Step-by-step guide to configuring **Google**, **Facebook**, and **Telegram** OAuth sign-in for JobMatch Cambodia across **FastAPI (Backend)**, **PostgreSQL**, **iOS**, and **Android**.

> [!IMPORTANT]
> **Security First — No Real Secrets in Documentation or Git:**
> This guide intentionally uses placeholders (e.g., `<YOUR_GOOGLE_WEB_CLIENT_ID>`, `<YOUR_FACEBOOK_APP_SECRET>`, `<YOUR_TELEGRAM_BOT_TOKEN>`). Never paste real client secrets, app secrets, or bot tokens into Markdown docs or committed source files. Keep real values strictly inside your local, git-ignored `backend/.env` file.

---

## Architecture Overview

All three providers follow a **client acquires token -> backend verifies server-side -> PostgreSQL issues JobMatch JWT** pattern:

1. **Flutter Client (`mobile/`):** Uses native SDKs (`google_sign_in`, `flutter_facebook_auth`) or deep-linking (`url_launcher` for Telegram) via `SocialOAuthService` and `AuthRepository`.
2. **FastAPI Verification (`backend/app/services/social_auth_service.py`):**
   - **Google (`EP-22`):** Verifies the Google `id_token` (or `access_token`) against Google OAuth2 `tokeninfo` and checks `iss`, `aud`, and `email_verified`.
   - **Facebook (`EP-23`):** Verifies classic Graph API access tokens via `graph.facebook.com/debug_token` + `/me` using your App Secret, and also supports iOS Limited Login OIDC JWTs via Meta's JWKS endpoint.
   - **Telegram (`EP-24`, `EP-25`):** Uses a 5-minute deep-link bot challenge (`https://t.me/<bot>?start=auth_<state>`) verified via Telegram Bot API `getUpdates`, plus HMAC-SHA256 verification for Telegram Login Widget payloads.
3. **Unified User & Profile Provisioning:** `upsert_social_user_and_issue_token` looks up the user by provider ID (`google_id`, `facebook_id`, `telegram_id`) or links automatically to an existing `User` if the verified email already exists, initializes a default `Profile` if needed, and returns a standard Bearer JWT (`LoginResponse`).

---

## Cost Summary

| Provider | Cost to Develop & Test | Card Required? |
|---|---|---|
| **Google OAuth** | Free | No |
| **Facebook Login** | Free | No *(free SMS verification via Accounts Center)* |
| **Telegram Bot Auth** | Free | No |

---

## Part 1 — Google OAuth Setup

### Step 1: Configure Google Auth Platform
1. Open [Google Cloud Console](https://console.cloud.google.com/).
2. Create or select a project (e.g., `JobMatch-App`).
3. In the left navigation, open **Google Auth Platform → Branding** (or **OAuth consent screen**):
   - Set **App name** (e.g., `JobMatch Cambodia`) and **User support email**.
   - Select **External** audience and save.

### Step 2: Add Test Users
While your app is in **Testing** mode, Google only permits emails listed as testers:
1. Open **Google Auth Platform → Audience**.
2. Under **Test users**, click **+ Add users**.
3. Add every Gmail address you plan to test on the iOS Simulator, Android Emulator, or your phone.

### Step 3: Create the Web Client *(Required for Backend & Android `serverClientId`)*
1. Go to **Google Auth Platform → Clients → Create client**.
2. **Application type:** `Web application`.
3. Click **Create** and copy:
   - **Client ID:** `<YOUR_GOOGLE_WEB_CLIENT_ID>` (ends in `.apps.googleusercontent.com`)
   - **Client Secret:** `<YOUR_GOOGLE_WEB_CLIENT_SECRET>` *(shown once — save into local `backend/.env` only)*

### Step 4: Create the iOS Client
1. Click **Create client** → **Application type:** `iOS`.
2. **Bundle ID:** enter `<YOUR_IOS_BUNDLE_ID>` *(matches `PRODUCT_BUNDLE_IDENTIFIER` in `mobile/ios/Runner.xcodeproj/project.pbxproj`)*.
3. Click **Create** and copy **Client ID**: `<YOUR_GOOGLE_IOS_CLIENT_ID>`.
4. Note the **Reversed Client ID URL Scheme**: reverse the prefix of `<YOUR_GOOGLE_IOS_CLIENT_ID>` into `com.googleusercontent.apps.<CLIENT_PREFIX>`.

### Step 5: Create the Android Client
1. Find your Mac/PC Android debug SHA-1 fingerprint:
   ```bash
   keytool -list -v -keystore ~/.android/debug.keystore \
     -alias androiddebugkey -storepass android -keypass android | grep SHA1
   ```
2. Click **Create client** → **Application type:** `Android`.
3. Enter your **Package name** (`<YOUR_ANDROID_PACKAGE_NAME>`, matching `applicationId` in `mobile/android/app/build.gradle.kts`) and paste your `SHA1` fingerprint (`<YOUR_ANDROID_DEBUG_SHA1>`).
4. Click **Create**.

### Step 6: Wire Google into Backend & Mobile
- In **`backend/.env`**:
  ```env
  GOOGLE_WEB_CLIENT_ID=<YOUR_GOOGLE_WEB_CLIENT_ID>
  GOOGLE_WEB_CLIENT_SECRET=<YOUR_GOOGLE_WEB_CLIENT_SECRET>
  GOOGLE_IOS_CLIENT_ID=<YOUR_GOOGLE_IOS_CLIENT_ID>
  GOOGLE_ANDROID_CLIENT_ID=<YOUR_GOOGLE_ANDROID_CLIENT_ID_OPTIONAL>
  ```
- In **`mobile/ios/Runner/Info.plist`**:
  - Set `GIDClientID` → `<YOUR_GOOGLE_IOS_CLIENT_ID>`
  - Set `GIDServerClientID` → `<YOUR_GOOGLE_WEB_CLIENT_ID>`
  - Add `com.googleusercontent.apps.<CLIENT_PREFIX>` under `CFBundleURLTypes` → `CFBundleURLSchemes`.
- In **`mobile/lib/core/config/app_config.dart`** (or `--dart-define`):
  - Pass `GOOGLE_WEB_CLIENT_ID` and `GOOGLE_IOS_CLIENT_ID`.

---

## Part 2 — Facebook Login Setup

### Step 1: Register as a Meta Developer
1. Open [Meta for Developers](https://developers.facebook.com/).
2. Sign in with your real personal Facebook account *(Meta blocks burner accounts)* and click **Get Started** in the top-right.
3. Complete the **Verify account** SMS check:
   - Meta requires your phone number to be saved as a standard **Contact information** number (not marked *"Limited use: two-factor authentication and login"*) inside [`accountscenter.facebook.com`](https://accountscenter.facebook.com/) → **Personal details → Contact info**.
4. Enter your **Contact email** and select **Student** or **Developer** on **About you** → **Complete Registration**.

### Step 2: Create the Facebook App
1. Click **My Apps → Create App**.
2. **Use case:** choose **Authenticate and request data from users with Facebook Login** (or **Consumer**).
3. Name the app (e.g., `JobMatch Cambodia`), skip connecting a Business Portfolio if not needed, and open the App Dashboard.

### Step 3: Collect Public & Secret Credentials
From the left sidebar:
- **App Settings → Basic:**
  - Copy **App ID:** `<YOUR_FACEBOOK_APP_ID>`
  - Click **Show** on **App Secret** and copy: `<YOUR_FACEBOOK_APP_SECRET>` *(local `backend/.env` only)*
- **App Settings → Advanced → Security:**
  - Copy **Client Token:** `<YOUR_FACEBOOK_CLIENT_TOKEN>`

### Step 4: Register iOS & Android Platforms
At the bottom of **App Settings → Basic**:
- **For iOS:** If the Basic Settings iOS card complains about an empty Store ID while your app is unpublished, click **Quick Start** on the iOS card (or **Facebook Login → Quickstart → iOS**), enter `<YOUR_IOS_BUNDLE_ID>` so it registers as a confirmed chip, and click **Next**.
- **For Android:**
  1. Generate your Base64 Facebook Key Hash from your debug keystore:
     ```bash
     keytool -exportcert -alias androiddebugkey -keystore ~/.android/debug.keystore \
       -storepass android -keypass android | openssl sha1 -binary | openssl base64
     ```
  2. Click **+ Add platform → Android → Google Play**, enter:
     - **Package Names:** `<YOUR_ANDROID_PACKAGE_NAME>`
     - **Class Name:** `<YOUR_ANDROID_PACKAGE_NAME>.MainActivity`
     - **Key Hashes:** `<YOUR_FACEBOOK_KEY_HASH>`
  3. Click **Save changes**.

> [!NOTE]
> While your Meta app is in **Development Mode**, Facebook Login works with your developer Facebook account and users added under **App Roles → Roles / Testers**. Switching to **Live Mode** later requires a Privacy Policy URL and Data Deletion URL.

### Step 5: Wire Facebook into Backend & Mobile
- In **`backend/.env`**:
  ```env
  FACEBOOK_APP_ID=<YOUR_FACEBOOK_APP_ID>
  FACEBOOK_APP_SECRET=<YOUR_FACEBOOK_APP_SECRET>
  ```
- In **`mobile/ios/Runner/Info.plist`**:
  - Set `FacebookAppID` → `<YOUR_FACEBOOK_APP_ID>`
  - Set `FacebookClientToken` → `<YOUR_FACEBOOK_CLIENT_TOKEN>`
  - Set `FacebookDisplayName` → `JobMatch Cambodia`
  - Add `fb<YOUR_FACEBOOK_APP_ID>` to `CFBundleURLSchemes`, and add `fbapi`, `fb-messenger-share-api`, `fbauth2`, `fbshareextension` to `LSApplicationQueriesSchemes`.
- In **`mobile/android/app/src/main/res/values/strings.xml`**:
  - Set `facebook_app_id`, `fb_login_protocol_scheme` (`fb<YOUR_FACEBOOK_APP_ID>`), and `facebook_client_token`.

---

## Part 3 — Telegram Bot Auth Setup

Using Telegram Bot deep-linking works out of the box on `localhost`, emulators, and real phones **without** needing a paid domain or HTTPS tunnel (`/setdomain`).

### Step 1: Create Your Bot via `@BotFather`
1. Open Telegram and search for **`@BotFather`** *(verify the official blue checkmark)*.
2. Tap **Start** and send `/newbot`.
3. Reply to its two prompts one at a time:
   - **Bot Display Name:** e.g., `JobMatch Cambodia`
   - **Bot Username** *(must end in `bot`)*: e.g., `<your_bot_username>_bot`
4. Copy the **HTTP API Token** (`<YOUR_TELEGRAM_BOT_TOKEN>`) and **Bot Username** (`<your_bot_username>_bot`).

### Step 2: Wire Telegram into Backend & Mobile
- In **`backend/.env`**:
  ```env
  TELEGRAM_BOT_USERNAME=<your_bot_username>_bot
  TELEGRAM_BOT_TOKEN=<YOUR_TELEGRAM_BOT_TOKEN>
  ```
- In **`mobile/ios/Runner/Info.plist`**:
  - Ensure `tg` is included under `LSApplicationQueriesSchemes`.
- In **`mobile/android/app/src/main/AndroidManifest.xml`**:
  - Ensure `<package android:name="org.telegram.messenger" />` is included under `<queries>`.

### How the Flow Works at Runtime
1. The mobile app calls `POST /api/v1/auth/social/telegram/start` and dynamically receives `bot_url` (`https://t.me/<your_bot_username>_bot?start=auth_<state>`).
2. `TelegramAuthSheet` opens Telegram cleanly and polls `GET /api/v1/auth/social/telegram/status/{state}` every 1.5 seconds.
3. When the candidate taps **Start** inside Telegram, the backend verifies the `/start auth_<state>` message via Telegram's Bot API, sends a confirmation reply in Telegram, provisions/links the user, and returns the JobMatch JWT.

---

## Part 4 — Backend Migration & Verification

1. **Apply the social auth database migration:**
   ```bash
   cd backend
   tests/venv/bin/alembic upgrade head
   ```
2. **Verify your Telegram bot token live** *(reads strictly from `.env`)*:
   ```bash
   cd backend
   tests/venv/bin/python -c "import httpx; from app.core.config import settings; r = httpx.get(f'https://api.telegram.org/bot{settings.TELEGRAM_BOT_TOKEN}/getMe'); print(r.status_code, r.json().get('ok'), r.json().get('result', {}).get('username'))"
   ```
3. **Run the full automated backend test suite:**
   ```bash
   cd backend
   PYTHONPATH=. tests/venv/bin/pytest tests/ -v
   ```

---

## Part 5 — Running & Testing the Mobile App

Because Google Sign-In and Facebook Login add native **iOS `Info.plist`**, **Swift Package**, and **Android Manifest** settings, **hot reload is not enough** after setup — stop any old session and run a clean build:

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
flutter run
```

**Testing on a physical phone over Wi-Fi:** pass your computer's local LAN IP dynamically with `--dart-define`:

```bash
flutter run --dart-define=API_BASE_URL=http://<YOUR_MAC_LAN_IP>:8000/api/v1
```

---

## Part 6 — Troubleshooting Quick Reference

| Issue | Cause & Fix |
|---|---|
| Google Sign-In gives developer error / cancelled immediately | Confirm your test Gmail is listed under **Google Auth Platform → Audience → Test users**, and double-check Android SHA-1 + iOS Bundle ID match exactly. |
| Meta says *"Your phone number has been added, please try another"* or *"Limited use"* | Use another confirmed contact phone number in `accountscenter.facebook.com`, or verify via a non-2FA contact number rather than a 2FA-only Limited-use number. |
| Meta Basic Settings iOS form rejects empty Store ID | Use **Quick Start** inside Meta's iOS setup to register your Bundle ID chip instead of the Basic Settings Save button. |
| macOS pops up *"xcodebuild wants to use confidential information stored in github.com"* | Normal during Swift Package Manager download of Google/Facebook iOS SDKs; enter your Mac login password → **Allow**, or click **Deny** (public SDK repos). |
| Facebook returns a JWT instead of an `EAA...` token on iOS | iOS SDK Limited Login returns an RS256 OIDC JWT when tracking is disabled; our backend automatically detects and verifies both Graph tokens and Meta OIDC JWTs. |
