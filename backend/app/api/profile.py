import base64
from datetime import date
import time
from pathlib import Path
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.api.deps import get_current_user
from app.models.models import User, Profile, Skill, ProfileSkill
from app.schemas.schemas import (
    ProfileAvatarUploadRequest,
    ProfileResponse,
    ProfileUpdateRequest,
)
from app.services.realtime_events import publish_admin_event

router = APIRouter(prefix="/profile", tags=["Candidate Profile"])

_AVATAR_DIR = Path(__file__).resolve().parents[2] / "uploads" / "avatars"
_BANNER_DIR = Path(__file__).resolve().parents[2] / "uploads" / "banners"
_ALLOWED_MIME_EXT = {
    "image/jpeg": "jpg",
    "image/jpg": "jpg",
    "image/png": "png",
    "image/webp": "webp",
}
_MAX_AVATAR_BYTES = 3 * 1024 * 1024  # 3 MB

def build_profile_response(profile: Profile, db: Session) -> ProfileResponse:
    # Query attached skills
    profile_skills = (
        db.query(Skill.name)
        .join(ProfileSkill, ProfileSkill.skill_id == Skill.id)
        .filter(ProfileSkill.profile_id == profile.id)
        .all()
    )
    skill_names = [s[0] for s in profile_skills]

    return ProfileResponse(
        id=profile.id,
        user_id=profile.user_id,
        full_name=profile.full_name,
        education=profile.education,
        experience_level=profile.experience_level,
        preferred_role=profile.preferred_role,
        preferred_location=profile.preferred_location,
        expected_salary=float(profile.expected_salary) if profile.expected_salary is not None else None,
        avatar_url=profile.avatar_url,
        date_of_birth=profile.date_of_birth.isoformat() if profile.date_of_birth else None,
        gender=profile.gender,
        bio=profile.bio,
        banner_template=profile.banner_template,
        banner_url=profile.banner_url,
        skills=skill_names,
        created_at=profile.created_at,
        updated_at=profile.updated_at
    )

@router.get("", response_model=ProfileResponse)
def get_profile(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """EP-04: Retrieve current logged-in user profile and skills"""
    profile = db.query(Profile).filter(Profile.user_id == current_user.id).first()
    if not profile:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error": {
                    "code": "NOT_FOUND",
                    "message": "Candidate profile not found",
                    "details": []
                }
            }
        )

    return build_profile_response(profile, db)

@router.put("", response_model=ProfileResponse)
def update_profile(
    data: ProfileUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """EP-05: Update candidate profile, experience, and skill tags"""
    profile = db.query(Profile).filter(Profile.user_id == current_user.id).first()
    if not profile:
        profile = Profile(user_id=current_user.id, full_name=data.full_name, preferred_role=data.preferred_role)
        db.add(profile)
        db.flush()

    # Update basic fields
    profile.full_name = data.full_name.strip()
    profile.education = data.education.strip() if data.education else None
    profile.experience_level = (data.experience_level or "entry").strip().lower()
    profile.preferred_role = data.preferred_role.strip()
    profile.preferred_location = (data.preferred_location or "Phnom Penh").strip()
    profile.expected_salary = data.expected_salary
    if data.avatar_url is not None:
        cleaned_avatar = data.avatar_url.strip()
        profile.avatar_url = cleaned_avatar or None
    if "date_of_birth" in data.model_fields_set:
        raw_dob = (data.date_of_birth or "").strip()
        if not raw_dob:
            profile.date_of_birth = None
        else:
            try:
                profile.date_of_birth = date.fromisoformat(raw_dob[:10])
            except ValueError:
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                    detail={
                        "error": {
                            "code": "INVALID_DATE_OF_BIRTH",
                            "message": "date_of_birth must be in YYYY-MM-DD format.",
                            "details": [],
                        }
                    },
                )
    if "gender" in data.model_fields_set:
        raw_gender = (data.gender or "").strip().lower()
        profile.gender = raw_gender if raw_gender in ("male", "female") else None
    if "bio" in data.model_fields_set:
        raw_bio = (data.bio or "").strip()
        profile.bio = raw_bio[:300] if raw_bio else None
    if "banner_template" in data.model_fields_set:
        raw_banner = (data.banner_template or "").strip()
        profile.banner_template = raw_banner[:50] if raw_banner else None
    if "banner_url" in data.model_fields_set:
        raw_banner_url = (data.banner_url or "").strip()
        profile.banner_url = raw_banner_url or None

    # Update skills safely (flush delete first + deduplicate skill IDs)
    db.query(ProfileSkill).filter(ProfileSkill.profile_id == profile.id).delete()
    db.flush()

    seen_skill_ids = set()
    for skill_name in data.skills:
        clean_name = skill_name.strip()
        if not clean_name:
            continue
        skill = db.query(Skill).filter(Skill.name.ilike(clean_name)).first()
        if not skill:
            skill = Skill(name=clean_name, category="General")
            db.add(skill)
            db.flush()

        if skill.id in seen_skill_ids:
            continue
        seen_skill_ids.add(skill.id)
        db.add(ProfileSkill(profile_id=profile.id, skill_id=skill.id))

    db.commit()
    db.refresh(profile)

    publish_admin_event(
        topic="users",
        action="profile_updated",
        summary=f"Profile updated: {profile.full_name}",
        data={"user_id": current_user.id, "full_name": profile.full_name},
    )

    return build_profile_response(profile, db)


@router.post("/avatar", response_model=ProfileResponse)
def upload_profile_avatar(
    data: ProfileAvatarUploadRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Upload/replace candidate profile avatar image in real time."""
    mime = (data.content_type or "image/jpeg").strip().lower()
    ext = _ALLOWED_MIME_EXT.get(mime)
    if not ext:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "error": {
                    "code": "INVALID_IMAGE_TYPE",
                    "message": "Only JPEG, PNG, or WEBP images are supported.",
                    "details": [],
                }
            },
        )

    raw_b64 = data.image_base64.strip()
    if "," in raw_b64 and raw_b64.startswith("data:"):
        raw_b64 = raw_b64.split(",", 1)[1]

    try:
        image_bytes = base64.b64decode(raw_b64, validate=True)
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "error": {
                    "code": "INVALID_BASE64",
                    "message": "Invalid image payload.",
                    "details": [],
                }
            },
        )

    if len(image_bytes) == 0 or len(image_bytes) > _MAX_AVATAR_BYTES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "error": {
                    "code": "IMAGE_TOO_LARGE",
                    "message": "Avatar image must be under 3 MB.",
                    "details": [],
                }
            },
        )

    _AVATAR_DIR.mkdir(parents=True, exist_ok=True)
    filename = f"user_{current_user.id}_{int(time.time())}.{ext}"
    file_path = _AVATAR_DIR / filename
    file_path.write_bytes(image_bytes)

    profile = db.query(Profile).filter(Profile.user_id == current_user.id).first()
    if not profile:
        default_name = (
            (current_user.email.split("@")[0].capitalize() if current_user.email else None)
            or (f"@{current_user.telegram_username}" if current_user.telegram_username else None)
            or "Candidate"
        )
        profile = Profile(
            user_id=current_user.id,
            full_name=default_name[:150],
            preferred_role="Candidate",
        )
        db.add(profile)
        db.flush()

    profile.avatar_url = f"/uploads/avatars/{filename}"
    db.commit()
    db.refresh(profile)
    publish_admin_event(
        topic="users",
        action="profile_updated",
        summary=f"Avatar updated: {profile.full_name}",
        data={"user_id": current_user.id},
    )
    return build_profile_response(profile, db)


@router.delete("/avatar", response_model=ProfileResponse)
def delete_profile_avatar(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Remove candidate profile avatar and revert to initials."""
    profile = db.query(Profile).filter(Profile.user_id == current_user.id).first()
    if not profile:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error": {
                    "code": "NOT_FOUND",
                    "message": "Candidate profile not found",
                    "details": [],
                }
            },
        )

    profile.avatar_url = None
    db.commit()
    db.refresh(profile)
    return build_profile_response(profile, db)


@router.post("/banner", response_model=ProfileResponse)
def upload_profile_banner(
    data: ProfileAvatarUploadRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Upload/replace candidate custom profile background photo in real time."""
    mime = (data.content_type or "image/jpeg").strip().lower()
    ext = _ALLOWED_MIME_EXT.get(mime)
    if not ext:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "error": {
                    "code": "INVALID_IMAGE_TYPE",
                    "message": "Only JPEG, PNG, or WEBP images are supported.",
                    "details": [],
                }
            },
        )

    raw_b64 = data.image_base64.strip()
    if "," in raw_b64 and raw_b64.startswith("data:"):
        raw_b64 = raw_b64.split(",", 1)[1]

    try:
        image_bytes = base64.b64decode(raw_b64, validate=True)
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "error": {
                    "code": "INVALID_BASE64",
                    "message": "Invalid image payload.",
                    "details": [],
                }
            },
        )

    if len(image_bytes) == 0 or len(image_bytes) > _MAX_AVATAR_BYTES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "error": {
                    "code": "IMAGE_TOO_LARGE",
                    "message": "Banner image must be under 3 MB.",
                    "details": [],
                }
            },
        )

    _BANNER_DIR.mkdir(parents=True, exist_ok=True)
    filename = f"user_{current_user.id}_{int(time.time())}.{ext}"
    file_path = _BANNER_DIR / filename
    file_path.write_bytes(image_bytes)

    profile = db.query(Profile).filter(Profile.user_id == current_user.id).first()
    if not profile:
        default_name = (
            (current_user.email.split("@")[0].capitalize() if current_user.email else None)
            or (f"@{current_user.telegram_username}" if current_user.telegram_username else None)
            or "Candidate"
        )
        profile = Profile(
            user_id=current_user.id,
            full_name=default_name[:150],
            preferred_role="Candidate",
        )
        db.add(profile)
        db.flush()

    profile.banner_url = f"/uploads/banners/{filename}"
    profile.banner_template = "custom"
    db.commit()
    db.refresh(profile)
    return build_profile_response(profile, db)


@router.delete("/banner", response_model=ProfileResponse)
def delete_profile_banner(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Remove candidate custom profile background photo and revert to template."""
    profile = db.query(Profile).filter(Profile.user_id == current_user.id).first()
    if not profile:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error": {
                    "code": "NOT_FOUND",
                    "message": "Candidate profile not found",
                    "details": [],
                }
            },
        )

    profile.banner_url = None
    if profile.banner_template == "custom":
        profile.banner_template = "aurora"
    db.commit()
    db.refresh(profile)
    return build_profile_response(profile, db)
