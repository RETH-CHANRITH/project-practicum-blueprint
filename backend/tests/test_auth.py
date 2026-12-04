import hashlib
import hmac
import time
import uuid
from types import SimpleNamespace
import pytest
from fastapi.testclient import TestClient
from main import app
from app.core.config import settings
from app.services import email_service, social_auth_service

client = TestClient(app)

def test_auth_and_profile_flow():
    # 1. Register a new user (EP-02)
    unique_email = f"user_{uuid.uuid4().hex[:8]}@example.com"
    password = "SecurePassword123!"

    reg_res = client.post("/api/v1/auth/register", json={
        "email": unique_email,
        "password": password
    })
    assert reg_res.status_code == 201, reg_res.text
    reg_data = reg_res.json()
    assert reg_data["email"] == unique_email
    assert "token" in reg_data

    # 2. Login (EP-03)
    login_res = client.post("/api/v1/auth/login", json={
        "email": unique_email,
        "password": password
    })
    assert login_res.status_code == 200, login_res.text
    login_data = login_res.json()
    assert "access_token" in login_data
    token = login_data["access_token"]

    headers = {"Authorization": f"Bearer {token}"}

    # 3. Get Candidate Profile (EP-04)
    profile_res = client.get("/api/v1/profile", headers=headers)
    assert profile_res.status_code == 200, profile_res.text
    profile_data = profile_res.json()
    assert profile_data["user_id"] == reg_data["user_id"]

    # 4. Update Candidate Profile and Skills (EP-05)
    update_res = client.put("/api/v1/profile", headers=headers, json={
        "full_name": "Sreymom Mean",
        "education": "Computer Science, Year 4",
        "experience_level": "entry",
        "preferred_role": "Junior Flutter Developer",
        "preferred_location": "Phnom Penh",
        "expected_salary": 350.00,
        "skills": ["Flutter", "Dart", "Firebase", "Git"]
    })
    assert update_res.status_code == 200, update_res.text
    updated_data = update_res.json()
    assert updated_data["full_name"] == "Sreymom Mean"
    assert "Flutter" in updated_data["skills"]
    assert "Dart" in updated_data["skills"]

def test_phone_register_and_login_flow():
    """Verify phone_number registration, normalization, duplicate guard, and email/phone login."""
    unique_suffix = str(uuid.uuid4().int % 9000000 + 1000000)
    local_phone = f"012 {unique_suffix[:3]} {unique_suffix[3:7]}"
    expected_e164 = f"+85512{unique_suffix}"
    unique_email = f"phone_{uuid.uuid4().hex[:8]}@example.com"
    password = "SecurePassword123!"

    # 1. Register with email + Cambodian local phone format (EP-02)
    reg_res = client.post("/api/v1/auth/register", json={
        "email": unique_email,
        "phone_number": local_phone,
        "password": password,
    })
    assert reg_res.status_code == 201, reg_res.text
    reg_data = reg_res.json()
    assert reg_data["phone_number"] == expected_e164

    # 2. Duplicate normalized phone number in international format -> 409 CONFLICT
    dup_res = client.post("/api/v1/auth/register", json={
        "email": f"other_{uuid.uuid4().hex[:8]}@example.com",
        "phone_number": f"+855 12 {unique_suffix[:3]} {unique_suffix[3:7]}",
        "password": password,
    })
    assert dup_res.status_code == 409

    # 3. Login using canonical or local phone number via identifier (EP-03)
    phone_login = client.post("/api/v1/auth/login", json={
        "identifier": local_phone,
        "password": password,
    })
    assert phone_login.status_code == 200, phone_login.text
    login_data = phone_login.json()
    assert login_data["user"]["email"] == unique_email
    assert login_data["user"]["phone_number"] == expected_e164

    # 4. Login using international phone format (including +855 0xx trunk zero) via identifier
    intl_login = client.post("/api/v1/auth/login", json={
        "identifier": expected_e164,
        "password": password,
    })
    assert intl_login.status_code == 200, intl_login.text

    trunk_zero_login = client.post("/api/v1/auth/login", json={
        "identifier": f"+855 012 {unique_suffix[:3]} {unique_suffix[3:7]}",
        "password": password,
    })
    assert trunk_zero_login.status_code == 200, trunk_zero_login.text

    # 5. Login using email via identifier also works
    email_login = client.post("/api/v1/auth/login", json={
        "identifier": unique_email,
        "password": password,
    })
    assert email_login.status_code == 200, email_login.text


def test_unauthorized_profile_access():
    """Verify endpoint protection without valid token"""
    res = client.get("/api/v1/profile")
    assert res.status_code == 401


def test_email_otp_flow():
    """Verify EP-14 (Send OTP) and EP-15 (Verify OTP) end-to-end"""
    target_email = f"candidate_{uuid.uuid4().hex[:8]}@example.com"

    # 1. Send OTP (EP-14)
    send_res = client.post("/api/v1/auth/otp/send", json={
        "email": target_email,
        "purpose": "login_or_verify"
    })
    assert send_res.status_code == 200, send_res.text
    send_data = send_res.json()
    assert send_data["email"] == target_email
    assert send_data["expires_in_seconds"] == 600
    assert "dev_code" in send_data
    otp_code = send_data["dev_code"]
    assert len(otp_code) == 6

    # 2. Verify with wrong code should fail (400)
    bad_res = client.post("/api/v1/auth/otp/verify", json={
        "email": target_email,
        "code": "000000",
        "purpose": "login_or_verify"
    })
    assert bad_res.status_code == 400
    assert bad_res.json()["detail"]["error"]["code"] == "BAD_REQUEST"

    # 3. Verify with correct code (EP-15)
    verify_res = client.post("/api/v1/auth/otp/verify", json={
        "email": target_email,
        "code": otp_code,
        "purpose": "login_or_verify"
    })
    assert verify_res.status_code == 200, verify_res.text
    verify_data = verify_res.json()
    assert "access_token" in verify_data
    assert verify_data["token_type"] == "bearer"
    assert verify_data["user"]["email"] == target_email

    # 4. Reusing the same code should fail (already used)
    reuse_res = client.post("/api/v1/auth/otp/verify", json={
        "email": target_email,
        "code": otp_code,
        "purpose": "login_or_verify"
    })
    assert reuse_res.status_code == 400


def test_email_otp_invalid_input():
    """Test validation errors on bad inputs"""
    # Bad email format -> 422
    res = client.post("/api/v1/auth/otp/send", json={
        "email": "not-an-email"
    })
    assert res.status_code == 422

    # Code not 6 digits -> 422
    res = client.post("/api/v1/auth/otp/verify", json={
        "email": "test@example.com",
        "code": "123"
    })
    assert res.status_code == 422


def test_social_google_and_facebook_linking_and_password_guard(monkeypatch):
    """Verify EP-22 Google, EP-23 Facebook account provisioning, email linking, and error handling."""
    shared_email = f"social_{uuid.uuid4().hex[:8]}@gmail.com"
    google_sub = f"google-sub-{uuid.uuid4().hex[:10]}"
    facebook_id = f"fb-id-{uuid.uuid4().hex[:10]}"

    def fake_google_get(url, **kwargs):
        params = kwargs.get("params") or {}
        if params.get("id_token") == "valid-google-id-token":
            return SimpleNamespace(
                status_code=200,
                json=lambda: {
                    "iss": "https://accounts.google.com",
                    "aud": settings.GOOGLE_WEB_CLIENT_ID,
                    "sub": google_sub,
                    "email": shared_email,
                    "email_verified": "true",
                    "name": "Sokha Google",
                },
            )
        return SimpleNamespace(status_code=400, json=lambda: {"error": "invalid_token"})

    monkeypatch.setattr(social_auth_service.httpx, "get", fake_google_get)

    bad_google = client.post("/api/v1/auth/social/google", json={"id_token": "bad-token"})
    assert bad_google.status_code == 401

    google_res = client.post("/api/v1/auth/social/google", json={"id_token": "valid-google-id-token"})
    assert google_res.status_code == 200, google_res.text
    g_data = google_res.json()
    assert g_data["user"]["email"] == shared_email
    assert g_data["user"]["auth_provider"] == "google"

    # Social-only user trying password login returns clean 401, not 500
    pwd_guard = client.post("/api/v1/auth/login", json={
        "identifier": shared_email,
        "password": "SomePassword123!",
    })
    assert pwd_guard.status_code == 401

    # Facebook sign-in with matching email links onto the same user ID
    def fake_fb_get(url, **kwargs):
        params = kwargs.get("params") or {}
        token = params.get("input_token") or params.get("access_token")
        if "debug_token" in url:
            if params.get("input_token") == "valid-facebook-access-token":
                return SimpleNamespace(
                    status_code=200,
                    json=lambda: {"data": {"is_valid": True, "app_id": settings.FACEBOOK_APP_ID}},
                )
            return SimpleNamespace(status_code=200, json=lambda: {"data": {"is_valid": False}})
        if "/me" in url and token == "valid-facebook-access-token":
            return SimpleNamespace(
                status_code=200,
                json=lambda: {"id": facebook_id, "name": "Sokha FB", "email": shared_email},
            )
        return SimpleNamespace(status_code=401, json=lambda: {})

    monkeypatch.setattr(social_auth_service.httpx, "get", fake_fb_get)

    bad_fb = client.post("/api/v1/auth/social/facebook", json={"access_token": "invalid-fb-token-000"})
    assert bad_fb.status_code == 401

    fb_res = client.post("/api/v1/auth/social/facebook", json={"access_token": "valid-facebook-access-token"})
    assert fb_res.status_code == 200, fb_res.text
    fb_data = fb_res.json()
    assert fb_data["user"]["id"] == g_data["user"]["id"]


def test_social_telegram_widget_and_bot_polling_flow(monkeypatch):
    """Verify EP-24 Telegram Bot deep-link / widget HMAC verification and EP-25 polling."""
    # 1. Start Bot deep-link session (EP-24)
    start_res = client.post("/api/v1/auth/social/telegram/start")
    assert start_res.status_code == 200, start_res.text
    start_data = start_res.json()
    state = start_data["state"]
    assert f"t.me/{settings.TELEGRAM_BOT_USERNAME}?start=auth_{state}" in start_data["bot_url"]

    tg_uid = int(uuid.uuid4().int % 900000000 + 100000000)
    tg_username = f"khmer_{uuid.uuid4().hex[:6]}"
    poll_count = {"n": 0}

    def fake_tg_get(url, **kwargs):
        poll_count["n"] += 1
        if poll_count["n"] == 1:
            return SimpleNamespace(status_code=200, json=lambda: {"ok": True, "result": []})
        return SimpleNamespace(
            status_code=200,
            json=lambda: {
                "ok": True,
                "result": [
                    {
                        "update_id": 990001,
                        "message": {
                            "text": f"/start auth_{state}",
                            "chat": {"id": tg_uid},
                            "from": {
                                "id": tg_uid,
                                "is_bot": False,
                                "first_name": "Dara",
                                "last_name": "Sok",
                                "username": tg_username,
                            },
                        },
                    }
                ],
            },
        )

    monkeypatch.setattr(social_auth_service.httpx, "get", fake_tg_get)
    monkeypatch.setattr(social_auth_service.httpx, "post", lambda *a, **kw: SimpleNamespace(status_code=200))

    pending_res = client.get(f"/api/v1/auth/social/telegram/status/{state}")
    assert pending_res.status_code == 200
    assert pending_res.json()["status"] == "pending"

    verified_res = client.get(f"/api/v1/auth/social/telegram/status/{state}")
    assert verified_res.status_code == 200, verified_res.text
    v_data = verified_res.json()
    assert v_data["status"] == "verified"
    assert v_data["auth"]["user"]["auth_provider"] == "telegram"
    assert v_data["auth"]["user"]["telegram_username"] == tg_username

    # Verified profile can access protected routes without having an email
    prof_res = client.get(
        "/api/v1/profile",
        headers={"Authorization": f"Bearer {v_data['auth']['access_token']}"},
    )
    assert prof_res.status_code == 200
    assert prof_res.json()["full_name"] == "Dara Sok"

    # 2. Direct Telegram Widget HMAC-SHA256 verification + bad hash rejection
    auth_date = int(time.time())
    payload = {
        "id": tg_uid,
        "first_name": "Dara",
        "last_name": "Sok",
        "username": tg_username,
        "auth_date": auth_date,
    }
    data_check = "\n".join(f"{k}={payload[k]}" for k in sorted(payload.keys()))
    secret_key = hashlib.sha256(settings.TELEGRAM_BOT_TOKEN.encode("utf-8")).digest()
    payload["hash"] = hmac.new(secret_key, data_check.encode("utf-8"), hashlib.sha256).hexdigest()

    widget_ok = client.post("/api/v1/auth/social/telegram", json=payload)
    assert widget_ok.status_code == 200, widget_ok.text
    assert widget_ok.json()["user"]["id"] == v_data["auth"]["user"]["id"]

    payload["hash"] = "0" * 64
    widget_bad = client.post("/api/v1/auth/social/telegram", json=payload)
    assert widget_bad.status_code == 401


def test_forgot_and_reset_password_flow(monkeypatch):
    """Verify EP-26 Forgot Password and EP-27 Reset Password via email and phone identifiers."""
    dispatched = []
    monkeypatch.setattr(
        email_service,
        "_dispatch_email",
        lambda email, code, purpose: dispatched.append((email, code, purpose)),
    )

    unique_suffix = str(uuid.uuid4().int % 9000000 + 1000000)
    local_phone = f"015 {unique_suffix[:3]} {unique_suffix[3:7]}"
    email = f"Reset_{uuid.uuid4().hex[:8]}@Example.com"
    old_password = "OldPassword123!"
    new_password = "NewPassword456!"

    # 1. Register account with email + phone
    reg_res = client.post("/api/v1/auth/register", json={
        "email": email,
        "phone_number": local_phone,
        "password": old_password,
    })
    assert reg_res.status_code == 201, reg_res.text

    # 2. Unknown identifier returns generic 200 without leaking existence or dev_code
    unknown_res = client.post("/api/v1/auth/password/forgot", json={
        "identifier": f"nobody_{uuid.uuid4().hex[:6]}@example.com",
    })
    assert unknown_res.status_code == 200
    unknown_data = unknown_res.json()
    assert unknown_data["masked_email"] is None
    assert "dev_code" not in unknown_data
    assert len(dispatched) == 0

    # 3. Request reset using phone number identifier (EP-26)
    forgot_res = client.post("/api/v1/auth/password/forgot", json={
        "identifier": local_phone,
    })
    assert forgot_res.status_code == 200, forgot_res.text
    forgot_data = forgot_res.json()
    assert forgot_data["masked_email"] is not None
    assert forgot_data["masked_email"].endswith("@example.com")
    assert "dev_code" not in forgot_data
    assert len(dispatched) == 1
    sent_email, reset_code, sent_purpose = dispatched[0]
    assert sent_email == email.lower()
    assert sent_purpose == "reset"
    assert len(reset_code) == 6

    # 3b. Pre-verify reset OTP (EP-28): invalid code fails, valid code confirms without consuming
    precheck_bad = client.post("/api/v1/auth/password/verify-otp", json={
        "identifier": local_phone,
        "code": "000000",
    })
    assert precheck_bad.status_code == 400

    precheck_ok = client.post("/api/v1/auth/password/verify-otp", json={
        "identifier": local_phone,
        "code": reset_code,
    })
    assert precheck_ok.status_code == 200, precheck_ok.text
    assert precheck_ok.json()["valid"] is True

    # 4. Wrong code or too-short password is rejected
    bad_code_res = client.post("/api/v1/auth/password/reset", json={
        "identifier": local_phone,
        "code": "000000",
        "new_password": new_password,
    })
    assert bad_code_res.status_code == 400

    short_pw_res = client.post("/api/v1/auth/password/reset", json={
        "identifier": local_phone,
        "code": reset_code,
        "new_password": "short",
    })
    assert short_pw_res.status_code == 422

    # 5. Valid reset updates password (EP-27)
    reset_res = client.post("/api/v1/auth/password/reset", json={
        "identifier": email.lower(),
        "code": reset_code,
        "new_password": new_password,
    })
    assert reset_res.status_code == 200, reset_res.text

    # 6. Reusing same OTP is blocked (400)
    reuse_res = client.post("/api/v1/auth/password/reset", json={
        "identifier": email.lower(),
        "code": reset_code,
        "new_password": "AnotherPassword789!",
    })
    assert reuse_res.status_code == 400

    # 7. Old password no longer works; new password succeeds via phone & email
    old_login = client.post("/api/v1/auth/login", json={
        "identifier": email.lower(),
        "password": old_password,
    })
    assert old_login.status_code == 401

    new_login = client.post("/api/v1/auth/login", json={
        "identifier": local_phone,
        "password": new_password,
    })
    assert new_login.status_code == 200, new_login.text


def test_forgot_password_social_without_email():
    """Social-only accounts without a linked email get an actionable 400 message."""
    from app.core.database import SessionLocal
    from app.models.models import User

    tg_uid = int(uuid.uuid4().int % 900000000 + 100000000)
    auth_date = int(time.time())
    payload = {
        "id": tg_uid,
        "first_name": "NoEmail",
        "auth_date": auth_date,
    }
    data_check = "\n".join(f"{k}={payload[k]}" for k in sorted(payload.keys()))
    secret_key = hashlib.sha256(settings.TELEGRAM_BOT_TOKEN.encode("utf-8")).digest()
    payload["hash"] = hmac.new(secret_key, data_check.encode("utf-8"), hashlib.sha256).hexdigest()

    tg_res = client.post("/api/v1/auth/social/telegram", json=payload)
    assert tg_res.status_code == 200
    user_id = tg_res.json()["user"]["id"]

    unique_suffix = str(uuid.uuid4().int % 9000000 + 1000000)
    db = SessionLocal()
    try:
        db_user = db.query(User).filter(User.id == user_id).first()
        db_user.phone_number = f"+85599{unique_suffix}"
        db.commit()
    finally:
        db.close()

    res = client.post("/api/v1/auth/password/forgot", json={
        "identifier": f"099 {unique_suffix[:3]} {unique_suffix[3:7]}",
    })
    assert res.status_code == 400
    assert "Telegram" in res.json()["detail"]["error"]["message"]


@pytest.mark.parametrize(
    "bad_payload",
    [
        {"email": "invalid-email", "password": "Password123!"},
        {"email": "shortpass@example.com", "password": "123"},
        {"email": "", "password": "Password123!"},
    ],
)
def test_register_validation_rejects_bad_inputs(bad_payload):
    """Verify EP-02 registration rejects invalid emails and weak/short passwords (422)."""
    res = client.post("/api/v1/auth/register", json=bad_payload)
    assert res.status_code == 422


@pytest.mark.parametrize(
    "login_payload",
    [
        {"email": "dara@example.com", "password": "WrongPassword999!"},
        {"email": "nobody_exists_999@example.com", "password": "Password123!"},
        {"identifier": "+85512000000", "password": "Password123!"},
    ],
)
def test_login_rejects_invalid_credentials_401(login_payload):
    """Verify EP-03 login returns 401 Unauthorized for wrong password or unknown account."""
    res = client.post("/api/v1/auth/login", json=login_payload)
    assert res.status_code == 401


def test_duplicate_email_registration_returns_409():
    """Verify EP-02 rejects registering an already-existing email address."""
    res = client.post("/api/v1/auth/register", json={
        "email": "dara@example.com",
        "password": "Password123!",
    })
    assert res.status_code in (400, 409)


def test_profile_update_rejects_negative_salary_and_unauthenticated():
    """Verify EP-05 enforces auth (401) and rejects negative expected_salary (422)."""
    assert client.put("/api/v1/profile", json={"full_name": "Anon"}).status_code == 401

    login = client.post("/api/v1/auth/login", json={
        "email": "dara@example.com",
        "password": "Password123!",
    })
    headers = {"Authorization": f"Bearer {login.json()['access_token']}"}
    bad = client.put("/api/v1/profile", headers=headers, json={"expected_salary": -500})
    assert bad.status_code == 422


@pytest.mark.parametrize(
    "bad_phone",
    [
        "123",
        "not-a-phone",
        "+1-555-000-1111-99999999999999999",
    ],
)
def test_register_rejects_malformed_phone_numbers(bad_phone):
    """Verify EP-02 rejects invalid phone numbers with 422/400 instead of storing garbage."""
    res = client.post("/api/v1/auth/register", json={
        "email": f"badphone_{uuid.uuid4().hex[:8]}@example.com",
        "phone_number": bad_phone,
        "password": "Password123!",
    })
    assert res.status_code in (400, 422)


@pytest.mark.parametrize(
    "endpoint,payload",
    [
        ("/api/v1/auth/social/google", {"id_token": "invalid-fake-google-token"}),
        ("/api/v1/auth/social/facebook", {"access_token": "invalid-fake-fb-token"}),
        ("/api/v1/auth/social/telegram", {"id": 12345, "auth_date": 1700000000, "hash": "deadbeef"}),
    ],
)
def test_social_oauth_rejects_invalid_or_forged_tokens(endpoint, payload):
    """Verify Google, Facebook, and Telegram OAuth endpoints reject invalid/forged tokens."""
    res = client.post(endpoint, json=payload)
    assert res.status_code in (400, 401, 422, 502, 503)


@pytest.mark.parametrize(
    "missing_payload",
    [
        {},
        {"email": "dara@example.com"},
        {"password": "Password123!"},
    ],
)
def test_login_missing_required_fields_returns_400_or_422(missing_payload):
    """Verify EP-03 rejects incomplete login payloads cleanly."""
    res = client.post("/api/v1/auth/login", json=missing_payload)
    assert res.status_code in (400, 422)


def test_forgot_password_unknown_account_handled_safely():
    """Verify password forgot endpoint handles unknown identifiers without 500 server error."""
    res = client.post("/api/v1/auth/password/forgot", json={
        "identifier": f"ghost_{uuid.uuid4().hex[:8]}@example.com",
    })
    assert res.status_code in (200, 400, 404)


def test_profile_invalid_experience_level_rejected_422():
    """Verify EP-05 rejects unsupported experience_level enum values."""
    login = client.post("/api/v1/auth/login", json={
        "email": "dara@example.com",
        "password": "Password123!",
    })
    headers = {"Authorization": f"Bearer {login.json()['access_token']}"}
    res = client.put("/api/v1/profile", headers=headers, json={"experience_level": "super_ceo_99"})
    assert res.status_code == 422


@pytest.mark.parametrize(
    "otp_payload",
    [
        {"email": "dara@example.com", "code": "abcdef", "purpose": "login_or_verify"},
        {"email": "dara@example.com", "code": "1234567", "purpose": "login_or_verify"},
    ],
)
def test_otp_verify_rejects_non_6digit_codes(otp_payload):
    """Verify EP-15 rejects non-numeric or wrong-length OTP codes."""
    res = client.post("/api/v1/auth/otp/verify", json=otp_payload)
    assert res.status_code in (400, 422)
