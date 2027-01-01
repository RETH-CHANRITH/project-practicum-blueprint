from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.database import get_db
from app.models.models import User
from app.schemas.schemas import ChatRequest, ChatResponse
from app.services.chat_service import generate_career_chat_reply

router = APIRouter(prefix="/chat", tags=["AI Career Chat"])


@router.post("", response_model=ChatResponse, status_code=status.HTTP_200_OK)
def chat_with_career_assistant(
    payload: ChatRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    EP-21: Bilingual (Khmer + English) career Q&A grounded in candidate profile & MiniLM matches.
    Uses Gemini when configured & online; degrades smoothly to local skill-gap summary offline.
    """
    try:
        result = generate_career_chat_reply(
            db=db,
            user=current_user,
            message=payload.message,
            job_id=payload.job_id,
            history=[t.model_dump() for t in payload.history],
            preferred_model=payload.model,
            applied_jobs=[a.model_dump() for a in payload.applied_jobs],
            bio=payload.bio,
            past_sessions=[s.model_dump() for s in payload.past_sessions],
        )
        return ChatResponse(**result)
    except LookupError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error": {
                    "code": "JOB_NOT_FOUND",
                    "message": str(exc),
                    "details": [],
                }
            },
        )
