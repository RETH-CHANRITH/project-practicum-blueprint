from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import func
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.api.deps import get_current_user
from app.core.phone_utils import normalize_phone_number
from app.core.security import hash_password, verify_password, create_access_token
from app.models.models import User, Profile
from app.schemas.schemas import (
    UserRegisterRequest,
    RegisterResponse,
    UserLoginRequest,
    LoginResponse,
    UserResponse,
    OTPSendRequest,
    OTPSendResponse,
    OTPVerifyRequest,
    OTPVerifyResponse,
    ForgotPasswordRequest,
    ForgotPasswordResponse,
    VerifyResetOtpRequest,
    VerifyResetOtpResponse,
    ResetPasswordRequest,
    ResetPasswordResponse,
    ChangePasswordRequest,
    UpdateContactRequest,
    GoogleSocialLoginRequest,
    FacebookSocialLoginRequest,
    TelegramWidgetLoginRequest,
    TelegramStartResponse,
    TelegramPollResponse,
)
from app.services.email_service import (
    check_password_reset_otp,
    mask_email_address,
    send_email_otp,
    verify_email_otp,
    verify_password_reset_otp,
)
from app.services.realtime_events import publish_admin_event
from app.services.social_auth_service import (
    create_telegram_login_session,
    poll_telegram_login_session,
    upsert_social_user_and_issue_token,
    verify_facebook_access_token,
    verify_google_tokens,
    verify_telegram_widget_payload,
)

router = APIRouter(prefix="/auth", tags=["Authentication"])

@router.post("/register", response_model=RegisterResponse, status_code=status.HTTP_201_CREATED)
def register(
    data: UserRegisterRequest,
    db: Session = Depends(get_db)
):
    """EP-02: Register a new candidate user with email and optional unique phone number"""
    normalized_email = str(data.email).strip().lower()
    existing_user = db.query(User).filter(func.lower(User.email) == normalized_email).first()
    if existing_user:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={
                "error": {
                    "code": "CONFLICT",
                    "message": "Email is already registered in the system",
                    "details": []
                }
            }
        )

    if data.phone_number:
        existing_phone = db.query(User).filter(User.phone_number == data.phone_number).first()
        if existing_phone:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail={
                    "error": {
                        "code": "CONFLICT",
                        "message": "Phone number is already registered in the system",
                        "details": []
                    }
                }
            )

    # Create new user
    new_user = User(
        email=normalized_email,
        phone_number=data.phone_number,
        password_hash=hash_password(data.password),
        role="user"
    )
    db.add(new_user)
    db.flush()

    # Automatically initialize a blank profile with the submitted full name (or email prefix fallback)
    resolved_full_name = (data.full_name or "").strip() or normalized_email.split("@")[0].capitalize()
    default_profile = Profile(
        user_id=new_user.id,
        full_name=resolved_full_name[:150],
        experience_level="entry",
        preferred_role="Candidate",
        preferred_location="Phnom Penh"
    )
    db.add(default_profile)
    db.commit()
    db.refresh(new_user)

    publish_admin_event(
        topic="users",
        action="user_registered",
        summary=f"New candidate registered: {resolved_full_name}",
        data={"user_id": new_user.id, "email": new_user.email, "full_name": resolved_full_name},
    )

    token = create_access_token(subject=str(new_user.id))

    return {
        "user_id": new_user.id,
        "email": new_user.email or "",
        "phone_number": new_user.phone_number,
        "role": new_user.role,
        "auth_provider": new_user.auth_provider,
        "token": token
    }

def _find_user_by_identifier(db: Session, identifier: str) -> Optional[User]:
    """Look up a User by case-insensitive email or normalized phone number."""
    cleaned = (identifier or "").strip()
    if not cleaned:
        return None
    if "@" in cleaned:
        return db.query(User).filter(func.lower(User.email) == cleaned.lower()).first()
    try:
        normalized_phone = normalize_phone_number(cleaned)
    except ValueError:
        normalized_phone = None
    if not normalized_phone:
        return None
    return db.query(User).filter(User.phone_number == normalized_phone).first()


def _bad_request(message: str) -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail={
            "error": {
                "code": "BAD_REQUEST",
                "message": message,
                "details": [],
            }
        },
    )


@router.post("/login", response_model=LoginResponse)
def login(
    data: UserLoginRequest,
    db: Session = Depends(get_db)
):
    """EP-03: Authenticate user by email or phone number and receive Bearer JWT token"""
    user = _find_user_by_identifier(db, data.identifier or "")

    if user and not user.password_hash:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "error": {
                    "code": "UNAUTHORIZED",
                    "message": "This account uses social sign-in. Continue with Google, Facebook, or Telegram.",
                    "details": []
                }
            }
        )

    if not user or not verify_password(data.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "error": {
                    "code": "UNAUTHORIZED",
                    "message": "Invalid email, phone number, or password",
                    "details": []
                }
            }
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
        }
    }


@router.post("/otp/send", response_model=OTPSendResponse)
def send_otp(
    data: OTPSendRequest,
    db: Session = Depends(get_db)
):
    """EP-14: Generate and send 6-digit verification code to email"""
    otp_record, code = send_email_otp(db=db, email=data.email, purpose=data.purpose)

    return {
        "message": "OTP verification code sent to your email",
        "email": data.email,
        "expires_in_seconds": 600,
        "dev_code": code  # Available for local development / testing demo
    }


@router.post("/otp/verify", response_model=OTPVerifyResponse)
def verify_otp(
    data: OTPVerifyRequest,
    db: Session = Depends(get_db)
):
    """EP-15: Verify 6-digit OTP code and issue JWT session"""
    is_valid, user, token, message = verify_email_otp(
        db=db,
        email=data.email,
        code=data.code,
        purpose=data.purpose
    )

    if not is_valid:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "error": {
                    "code": "BAD_REQUEST",
                    "message": message,
                    "details": []
                }
            }
        )

    return {
        "message": message,
        "access_token": token,
        "token_type": "bearer",
        "user": {
            "id": user.id,
            "email": user.email or "",
            "phone_number": user.phone_number,
            "role": user.role,
            "auth_provider": user.auth_provider,
            "telegram_username": user.telegram_username,
        } if user else None
    }


@router.post("/social/google", response_model=LoginResponse)
def social_google_login(
    data: GoogleSocialLoginRequest,
    db: Session = Depends(get_db),
):
    """EP-22: Authenticate user with Google ID token or access token."""
    identity = verify_google_tokens(id_token=data.id_token, access_token=data.access_token)
    return upsert_social_user_and_issue_token(db=db, identity=identity)


@router.post("/social/facebook", response_model=LoginResponse)
def social_facebook_login(
    data: FacebookSocialLoginRequest,
    db: Session = Depends(get_db),
):
    """EP-23: Authenticate user with Facebook user access token."""
    identity = verify_facebook_access_token(data.access_token)
    return upsert_social_user_and_issue_token(db=db, identity=identity)


@router.post("/social/telegram/start", response_model=TelegramStartResponse)
def social_telegram_start():
    """EP-24: Start a time-limited Telegram Bot deep-link sign-in session."""
    return create_telegram_login_session()


@router.get("/social/telegram/status/{state}", response_model=TelegramPollResponse)
def social_telegram_status(
    state: str,
    db: Session = Depends(get_db),
):
    """EP-25: Poll Telegram Bot deep-link verification status for `state`."""
    return poll_telegram_login_session(state=state, db=db)


@router.post("/social/telegram", response_model=LoginResponse)
def social_telegram_widget_login(
    data: TelegramWidgetLoginRequest,
    db: Session = Depends(get_db),
):
    """EP-24: Verify Telegram Login Widget payload via HMAC-SHA256."""
    identity = verify_telegram_widget_payload(data)
    return upsert_social_user_and_issue_token(db=db, identity=identity)


@router.post("/password/forgot", response_model=ForgotPasswordResponse)
def forgot_password(
    data: ForgotPasswordRequest,
    db: Session = Depends(get_db),
):
    """EP-26: Request a 6-digit Email OTP to reset a forgotten password."""
    generic_message = (
        "If an account matches, a 6-digit password reset code has been sent to your email."
    )
    user = _find_user_by_identifier(db, data.identifier)
    if not user:
        return {
            "message": generic_message,
            "masked_email": None,
            "expires_in_seconds": 600,
        }

    if not user.email:
        provider_label = user.auth_provider.capitalize() if user.auth_provider else "social"
        raise _bad_request(
            f"No email address is linked to this account. Please sign in with {provider_label}."
        )

    send_email_otp(db=db, email=user.email, purpose="reset")
    return {
        "message": generic_message,
        "masked_email": mask_email_address(user.email),
        "expires_in_seconds": 600,
    }


@router.post("/password/verify-otp", response_model=VerifyResetOtpResponse)
def verify_reset_otp_endpoint(
    data: VerifyResetOtpRequest,
    db: Session = Depends(get_db),
):
    """EP-28: Pre-verify a 6-digit password reset OTP before password entry."""
    user = _find_user_by_identifier(db, data.identifier)
    if not user or not user.email:
        raise _bad_request("Invalid or expired password reset request")

    is_valid, message = check_password_reset_otp(
        db=db,
        email=user.email,
        code=data.code,
    )
    if not is_valid:
        raise _bad_request(message)

    return {
        "valid": True,
        "message": "Verification code confirmed.",
    }


@router.post("/password/reset", response_model=ResetPasswordResponse)
def reset_password(
    data: ResetPasswordRequest,
    db: Session = Depends(get_db),
):
    """EP-27: Verify a 6-digit password reset OTP and update the user's password."""
    user = _find_user_by_identifier(db, data.identifier)
    if not user or not user.email:
        raise _bad_request("Invalid or expired password reset request")

    is_valid, message = verify_password_reset_otp(
        db=db,
        email=user.email,
        code=data.code,
    )
    if not is_valid:
        raise _bad_request(message)

    user.password_hash = hash_password(data.new_password)
    db.commit()

    return {
        "message": "Password reset successfully. You can now log in with your new password."
    }


@router.get("/me", response_model=UserResponse)
def get_me(current_user: User = Depends(get_current_user)):
    """Return the authenticated user's live account info (email, phone, role)."""
    return current_user


@router.post("/password/change", response_model=ResetPasswordResponse)
def change_password(
    data: ChangePasswordRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Authenticated password change for signed-in users."""
    if current_user.password_hash:
        if not data.current_password or not verify_password(
            data.current_password, current_user.password_hash
        ):
            raise _bad_request("Current password is incorrect.")
        if verify_password(data.new_password, current_user.password_hash):
            raise _bad_request("New password must be different from your current password.")

    current_user.password_hash = hash_password(data.new_password)
    db.commit()
    return {"message": "Password updated successfully."}


@router.put("/contact", response_model=UserResponse)
def update_contact(
    data: UpdateContactRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Authenticated email and/or phone number update for signed-in users."""
    if current_user.password_hash:
        if not data.current_password or not verify_password(
            data.current_password, current_user.password_hash
        ):
            raise _bad_request("Current password is required to update email or phone.")

    new_email = data.email.strip().lower() if data.email else None
    new_phone = None
    if data.phone_number is not None and data.phone_number.strip():
        try:
            new_phone = normalize_phone_number(data.phone_number)
        except ValueError as exc:
            raise _bad_request(str(exc))

    if not new_email and not new_phone:
        raise _bad_request("Please provide a new email or phone number.")

    if new_email and new_email != (current_user.email or "").lower():
        conflict = (
            db.query(User)
            .filter(func.lower(User.email) == new_email, User.id != current_user.id)
            .first()
        )
        if conflict:
            raise _bad_request("This email address is already linked to another account.")
        current_user.email = new_email

    if new_phone and new_phone != (current_user.phone_number or ""):
        conflict = (
            db.query(User)
            .filter(User.phone_number == new_phone, User.id != current_user.id)
            .first()
        )
        if conflict:
            raise _bad_request("This phone number is already linked to another account.")
        current_user.phone_number = new_phone

    db.commit()
    db.refresh(current_user)
    return current_user
