"""Server-side social OAuth verification and unified account provisioning."""

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
import hashlib
import hmac
from pathlib import Path
import secrets
import threading
from typing import Dict, Optional

import httpx
from fastapi import HTTPException, status
from jose import JWTError, jwt as jose_jwt
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.security import create_access_token
from app.models.models import Profile, User
from app.schemas.schemas import TelegramWidgetLoginRequest

_HTTP_TIMEOUT = 8.0
_TELEGRAM_SESSION_TTL_SECONDS = 300
_TELEGRAM_START_PREFIX = "auth_"

_telegram_lock = threading.Lock()
_telegram_sessions: Dict[str, dict] = {}
_telegram_update_offset: Optional[int] = None


@dataclass(frozen=True)
class SocialIdentity:
    provider: str
    provider_id: str
    email: Optional[str] = None
    full_name: Optional[str] = None
    telegram_username: Optional[str] = None
    avatar_url: Optional[str] = None


_TG_AVATAR_DIR = Path(__file__).resolve().parents[2] / "uploads" / "avatars"


def _fetch_telegram_avatar_url(bot_token: str, tg_id: int) -> Optional[str]:
    """Fetch user's Telegram profile photo via Bot API and cache locally so
    the bot token is never exposed to clients."""
    try:
        photos_resp = httpx.get(
            f"https://api.telegram.org/bot{bot_token}/getUserProfilePhotos",
            params={"user_id": tg_id, "limit": 1},
            timeout=5.0,
        )
        if photos_resp.status_code != 200:
            return None
        photos = (photos_resp.json().get("result") or {}).get("photos") or []
        if not photos or not photos[0]:
            return None
        # Pick the highest-resolution variant of the first photo
        file_id = photos[0][-1].get("file_id")
        if not file_id:
            return None

        file_resp = httpx.get(
            f"https://api.telegram.org/bot{bot_token}/getFile",
            params={"file_id": file_id},
            timeout=5.0,
        )
        if file_resp.status_code != 200:
            return None
        file_path = (file_resp.json().get("result") or {}).get("file_path")
        if not file_path:
            return None

        img_resp = httpx.get(
            f"https://api.telegram.org/file/bot{bot_token}/{file_path}",
            timeout=8.0,
        )
        if img_resp.status_code != 200 or not img_resp.content:
            return None

        ext = Path(file_path).suffix.lower()
        if ext not in {".jpg", ".jpeg", ".png", ".webp"}:
            ext = ".jpg"
        _TG_AVATAR_DIR.mkdir(parents=True, exist_ok=True)
        filename = f"tg_{tg_id}{ext}"
        (_TG_AVATAR_DIR / filename).write_bytes(img_resp.content)
        return f"/uploads/avatars/{filename}"
    except Exception:
        return None


def _unauthorized(message: str) -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail={
            "error": {
                "code": "UNAUTHORIZED",
                "message": message,
                "details": [],
            }
        },
    )


def _service_unavailable(message: str) -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        detail={
            "error": {
                "code": "SERVICE_UNAVAILABLE",
                "message": message,
                "details": [],
            }
        },
    )


def _allowed_google_client_ids() -> set[str]:
    return {
        cid.strip()
        for cid in (
            settings.GOOGLE_WEB_CLIENT_ID,
            settings.GOOGLE_IOS_CLIENT_ID,
            settings.GOOGLE_ANDROID_CLIENT_ID,
        )
        if cid and cid.strip()
    }


def verify_google_tokens(
    id_token: Optional[str] = None,
    access_token: Optional[str] = None,
) -> SocialIdentity:
    """Validate Google OAuth2 ID token or access token against Google endpoints."""
    allowed_audiences = _allowed_google_client_ids()
    if not allowed_audiences:
        raise _service_unavailable("Google OAuth client IDs are not configured on the server.")

    try:
        if id_token:
            resp = httpx.get(
                "https://oauth2.googleapis.com/tokeninfo",
                params={"id_token": id_token},
                timeout=_HTTP_TIMEOUT,
            )
            if resp.status_code != 200:
                raise _unauthorized("Invalid or expired Google ID token.")
            claims = resp.json()
            iss = claims.get("iss")
            if iss and iss not in {"accounts.google.com", "https://accounts.google.com"}:
                raise _unauthorized("Unexpected Google token issuer.")
            aud = str(claims.get("aud", "")).strip()
            azp = str(claims.get("azp", "")).strip()
            if aud not in allowed_audiences and azp not in allowed_audiences:
                raise _unauthorized("Google token audience does not match JobMatch app.")
            sub = str(claims.get("sub", "")).strip()
            if not sub:
                raise _unauthorized("Google token missing subject identifier.")
            email_verified = str(claims.get("email_verified", "true")).lower() == "true"
            email = (claims.get("email") or "").strip().lower() or None
            if email and not email_verified:
                email = None
            return SocialIdentity(
                provider="google",
                provider_id=sub,
                email=email,
                full_name=(claims.get("name") or "").strip() or None,
                avatar_url=(claims.get("picture") or "").strip() or None,
            )

        if access_token:
            info_resp = httpx.get(
                "https://oauth2.googleapis.com/tokeninfo",
                params={"access_token": access_token},
                timeout=_HTTP_TIMEOUT,
            )
            if info_resp.status_code != 200:
                raise _unauthorized("Invalid or expired Google access token.")
            info = info_resp.json()
            aud = str(info.get("aud") or info.get("azp") or "").strip()
            if aud and aud not in allowed_audiences:
                raise _unauthorized("Google access token does not belong to JobMatch app.")

            user_resp = httpx.get(
                "https://www.googleapis.com/oauth2/v3/userinfo",
                headers={"Authorization": f"Bearer {access_token}"},
                timeout=_HTTP_TIMEOUT,
            )
            if user_resp.status_code != 200:
                raise _unauthorized("Failed to fetch verified Google profile.")
            profile = user_resp.json()
            sub = str(profile.get("sub", "")).strip()
            if not sub:
                raise _unauthorized("Google profile missing user identifier.")
            email = (profile.get("email") or "").strip().lower() or None
            return SocialIdentity(
                provider="google",
                provider_id=sub,
                email=email,
                full_name=(profile.get("name") or "").strip() or None,
                avatar_url=(profile.get("picture") or "").strip() or None,
            )
    except HTTPException:
        raise
    except httpx.HTTPError as exc:
        raise _service_unavailable(f"Could not reach Google OAuth servers: {exc}") from exc

    raise _unauthorized("Google credentials are missing.")


def _verify_facebook_limited_oidc_token(id_token: str, app_id: str) -> SocialIdentity:
    """Verify Facebook iOS Limited Login OIDC JWT against Meta's public JWKS."""
    jwks_resp = httpx.get(
        "https://www.facebook.com/.well-known/oauth/openid/jwks/",
        timeout=_HTTP_TIMEOUT,
    )
    if jwks_resp.status_code != 200:
        raise _unauthorized("Unable to verify Facebook Limited Login token keys.")

    jwks = jwks_resp.json()
    try:
        header = jose_jwt.get_unverified_header(id_token)
        kid = header.get("kid")
        keys = jwks.get("keys") or []
        matching_key = next((k for k in keys if k.get("kid") == kid), None)
        if not matching_key:
            raise _unauthorized("Facebook OIDC signing key not found.")
        claims = jose_jwt.decode(
            id_token,
            matching_key,
            algorithms=["RS256"],
            audience=app_id,
            issuer="https://www.facebook.com",
        )
    except JWTError as exc:
        raise _unauthorized(f"Invalid Facebook OIDC token: {exc}") from exc

    fb_id = str(claims.get("sub", "")).strip()
    if not fb_id:
        raise _unauthorized("Facebook OIDC token missing subject ID.")
    email = (claims.get("email") or "").strip().lower() or None
    return SocialIdentity(
        provider="facebook",
        provider_id=fb_id,
        email=email,
        full_name=(claims.get("name") or "").strip() or None,
        avatar_url=(claims.get("picture") or "").strip() or None,
    )


def verify_facebook_access_token(access_token: str) -> SocialIdentity:
    """Validate Facebook Graph access token or iOS Limited Login OIDC JWT."""
    app_id = settings.FACEBOOK_APP_ID.strip()
    app_secret = settings.FACEBOOK_APP_SECRET.strip()
    if not app_id or not app_secret:
        raise _service_unavailable("Facebook App credentials are not configured on the server.")

    try:
        # iOS Facebook SDK Limited Login returns an RS256 OIDC JWT instead of an EAA... token.
        if access_token.count(".") == 2:
            return _verify_facebook_limited_oidc_token(access_token, app_id)

        app_access_token = f"{app_id}|{app_secret}"
        debug_resp = httpx.get(
            "https://graph.facebook.com/debug_token",
            params={
                "input_token": access_token,
                "access_token": app_access_token,
            },
            timeout=_HTTP_TIMEOUT,
        )
        if debug_resp.status_code != 200:
            raise _unauthorized("Invalid or expired Facebook access token.")
        debug_data = debug_resp.json().get("data") or {}
        if not debug_data.get("is_valid") or str(debug_data.get("app_id")) != app_id:
            raise _unauthorized("Facebook token could not be verified for JobMatch app.")

        me_resp = httpx.get(
            "https://graph.facebook.com/me",
            params={
                "fields": "id,name,email,picture.type(large)",
                "access_token": access_token,
            },
            timeout=_HTTP_TIMEOUT,
        )
        if me_resp.status_code != 200:
            raise _unauthorized("Unable to read Facebook user profile.")
        me_data = me_resp.json()
        fb_id = str(me_data.get("id", "")).strip()
        if not fb_id:
            raise _unauthorized("Facebook profile missing user ID.")
        email = (me_data.get("email") or "").strip().lower() or None
        fb_pic = ((me_data.get("picture") or {}).get("data") or {}).get("url")
        return SocialIdentity(
            provider="facebook",
            provider_id=fb_id,
            email=email,
            full_name=(me_data.get("name") or "").strip() or None,
            avatar_url=(fb_pic or "").strip() or None,
        )
    except HTTPException:
        raise
    except httpx.HTTPError as exc:
        raise _service_unavailable(f"Could not reach Facebook Graph API: {exc}") from exc


def verify_telegram_widget_payload(payload: TelegramWidgetLoginRequest) -> SocialIdentity:
    """Verify official Telegram Login Widget HMAC-SHA256 signature."""
    bot_token = settings.TELEGRAM_BOT_TOKEN.strip()
    if not bot_token:
        raise _service_unavailable("Telegram Bot credentials are not configured on the server.")

    now_ts = int(datetime.now(timezone.utc).timestamp())
    if now_ts - payload.auth_date > 86400:
        raise _unauthorized("Telegram login payload has expired.")

    fields = payload.model_dump(exclude={"hash"}, exclude_none=True)
    data_check_string = "\n".join(f"{k}={fields[k]}" for k in sorted(fields.keys()))
    secret_key = hashlib.sha256(bot_token.encode("utf-8")).digest()
    expected_hash = hmac.new(
        secret_key,
        data_check_string.encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()

    if not hmac.compare_digest(expected_hash, payload.hash.lower()):
        raise _unauthorized("Invalid Telegram authentication signature.")

    full_name = " ".join(
        part for part in (payload.first_name.strip(), (payload.last_name or "").strip()) if part
    )
    return SocialIdentity(
        provider="telegram",
        provider_id=str(payload.id),
        full_name=full_name or payload.username or f"Telegram User {payload.id}",
        telegram_username=(payload.username or "").strip() or None,
        avatar_url=(payload.photo_url or "").strip() or None,
    )


def _prune_expired_telegram_sessions_locked(now: datetime) -> None:
    expired_keys = [
        key for key, item in _telegram_sessions.items() if item["expires_at"] <= now
    ]
    for key in expired_keys:
        _telegram_sessions.pop(key, None)


def create_telegram_login_session() -> dict:
    """Create a 5-minute Telegram Bot deep-link sign-in session."""
    bot_username = settings.TELEGRAM_BOT_USERNAME.strip().lstrip("@")
    bot_token = settings.TELEGRAM_BOT_TOKEN.strip()
    if not bot_username or not bot_token:
        raise _service_unavailable("Telegram Bot is not configured on the server.")

    state = secrets.token_urlsafe(18)
    now = datetime.now(timezone.utc)
    expires_at = now + timedelta(seconds=_TELEGRAM_SESSION_TTL_SECONDS)

    with _telegram_lock:
        _prune_expired_telegram_sessions_locked(now)
        _telegram_sessions[state] = {
            "status": "pending",
            "expires_at": expires_at,
            "identity": None,
            "auth": None,
        }

    return {
        "state": state,
        "bot_username": bot_username,
        "bot_url": f"https://t.me/{bot_username}?start={_TELEGRAM_START_PREFIX}{state}",
        "expires_in_seconds": _TELEGRAM_SESSION_TTL_SECONDS,
    }


def _send_telegram_confirmation(bot_token: str, chat_id: int, first_name: str) -> None:
    try:
        httpx.post(
            f"https://api.telegram.org/bot{bot_token}/sendMessage",
            json={
                "chat_id": chat_id,
                "text": (
                    f"Hi {first_name}! You are now signed in to JobMatch Cambodia.\n"
                    "Return to the JobMatch app to continue."
                ),
            },
            timeout=5.0,
        )
    except httpx.HTTPError:
        pass


def _consume_telegram_updates(bot_token: str) -> None:
    global _telegram_update_offset
    params: dict = {"timeout": 0, "allowed_updates": '["message"]'}
    if _telegram_update_offset is not None:
        params["offset"] = _telegram_update_offset

    resp = httpx.get(
        f"https://api.telegram.org/bot{bot_token}/getUpdates",
        params=params,
        timeout=_HTTP_TIMEOUT,
    )
    if resp.status_code != 200:
        return
    body = resp.json()
    if not body.get("ok"):
        return

    updates = body.get("result") or []
    now = datetime.now(timezone.utc)
    confirmations: list[tuple[int, str]] = []

    with _telegram_lock:
        _prune_expired_telegram_sessions_locked(now)
        for upd in updates:
            update_id = upd.get("update_id")
            if isinstance(update_id, int):
                _telegram_update_offset = update_id + 1

            msg = upd.get("message") or {}
            text = (msg.get("text") or "").strip()
            if not text.startswith("/start "):
                continue

            payload_arg = text.split(None, 1)[1].strip()
            if not payload_arg.startswith(_TELEGRAM_START_PREFIX):
                continue

            matched_state = payload_arg[len(_TELEGRAM_START_PREFIX) :]
            session = _telegram_sessions.get(matched_state)
            sender = msg.get("from") or {}
            tg_id = sender.get("id")
            if not session or tg_id is None or sender.get("is_bot"):
                continue

            first = (sender.get("first_name") or "").strip()
            last = (sender.get("last_name") or "").strip()
            username = (sender.get("username") or "").strip() or None
            full_name = " ".join(p for p in (first, last) if p) or username or f"Telegram User {tg_id}"

            tg_avatar = _fetch_telegram_avatar_url(bot_token, int(tg_id))
            session["identity"] = SocialIdentity(
                provider="telegram",
                provider_id=str(tg_id),
                full_name=full_name,
                telegram_username=username,
                avatar_url=tg_avatar,
            )
            session["status"] = "verified"

            chat_id = (msg.get("chat") or {}).get("id")
            if isinstance(chat_id, int):
                confirmations.append((chat_id, first or "there"))

    for chat_id, first_name in confirmations:
        _send_telegram_confirmation(bot_token, chat_id, first_name)


def poll_telegram_login_session(state: str, db: Session) -> dict:
    """Check whether the user completed Telegram deep-link verification for `state`."""
    bot_token = settings.TELEGRAM_BOT_TOKEN.strip()
    if not bot_token:
        raise _service_unavailable("Telegram Bot is not configured on the server.")

    now = datetime.now(timezone.utc)
    with _telegram_lock:
        _prune_expired_telegram_sessions_locked(now)
        session = _telegram_sessions.get(state)
        if not session:
            return {"status": "expired", "auth": None}
        if session["status"] == "verified" and session["auth"] is not None:
            return {"status": "verified", "auth": session["auth"]}

    try:
        _consume_telegram_updates(bot_token)
    except httpx.HTTPError:
        # Return pending cleanly on transient network blip during polling
        return {"status": "pending", "auth": None}

    with _telegram_lock:
        session = _telegram_sessions.get(state)
        if not session:
            return {"status": "expired", "auth": None}
        if session["status"] != "verified" or session["identity"] is None:
            return {"status": "pending", "auth": None}
        identity = session["identity"]

    auth_payload = upsert_social_user_and_issue_token(db, identity)
    with _telegram_lock:
        if state in _telegram_sessions:
            _telegram_sessions[state]["auth"] = auth_payload
    return {"status": "verified", "auth": auth_payload}


def upsert_social_user_and_issue_token(db: Session, identity: SocialIdentity) -> dict:
    """Find, link, or create User + Profile for a verified social identity and return JWT."""
    provider_column = {
        "google": User.google_id,
        "facebook": User.facebook_id,
        "telegram": User.telegram_id,
    }[identity.provider]

    user = db.query(User).filter(provider_column == identity.provider_id).first()

    if not user and identity.email:
        user = (
            db.query(User)
            .filter(func.lower(User.email) == identity.email.lower())
            .first()
        )
        if user:
            setattr(user, f"{identity.provider}_id", identity.provider_id)

    is_new_user = False
    if not user:
        is_new_user = True
        user = User(
            email=identity.email,
            password_hash=None,
            role="user",
            auth_provider=identity.provider,
        )
        setattr(user, f"{identity.provider}_id", identity.provider_id)
        if identity.provider == "telegram":
            user.telegram_username = identity.telegram_username
        db.add(user)
        db.flush()
    else:
        if identity.provider == "telegram" and identity.telegram_username:
            user.telegram_username = identity.telegram_username

    if not user.profile:
        default_name = (
            identity.full_name
            or (identity.email.split("@")[0].capitalize() if identity.email else None)
            or (f"@{identity.telegram_username}" if identity.telegram_username else None)
            or f"{identity.provider.capitalize()} Candidate"
        )
        db.add(
            Profile(
                user_id=user.id,
                full_name=default_name[:150],
                experience_level="entry",
                preferred_role="Candidate",
                preferred_location="Phnom Penh",
                avatar_url=identity.avatar_url,
            )
        )
    elif not user.profile.avatar_url and identity.avatar_url:
        user.profile.avatar_url = identity.avatar_url

    db.commit()
    db.refresh(user)

    if is_new_user:
        from app.services.realtime_events import publish_admin_event
        display_name = (user.profile.full_name if user.profile else None) or user.email or f"User #{user.id}"
        publish_admin_event(
            topic="users",
            action="user_registered",
            summary=f"New {identity.provider.capitalize()} candidate: {display_name}",
            data={"user_id": user.id, "provider": identity.provider, "full_name": display_name},
        )

    token = create_access_token(subject=str(user.id))
    return {
        "access_token": token,
        "token_type": "bearer",
        "user": {
            "id": user.id,
            "email": user.email or "",
            "phone_number": user.phone_number,
            "role": user.role,
            "auth_provider": user.auth_provider,
            "telegram_username": user.telegram_username,
        },
    }
