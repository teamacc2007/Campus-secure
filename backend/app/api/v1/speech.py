import io
import logging
from typing import Optional
import speech_recognition as sr
from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status

from app.api.deps import get_current_user_optional
from app.models.user import User

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/speech", tags=["Speech Recognition"])

MAX_AUDIO_BYTES = 15 * 1024 * 1024  # 15 MB WAV cap


def _normalize_locale(raw: str) -> str:
    cleaned = (raw or "").strip()
    if cleaned in ("ta-IN", "en-IN"):
        return cleaned
    lowered = cleaned.lower()
    if lowered.startswith("ta"):
        return "ta-IN"
    return "en-IN"


def recognize_wav_bytes(
    wav_bytes: bytes,
    language: str = "en-IN",
    allow_fallback: bool = False,
) -> dict:
    primary_lang = _normalize_locale(language)
    recognizer = sr.Recognizer()

    try:
        with sr.AudioFile(io.BytesIO(wav_bytes)) as source:
            audio = recognizer.record(source)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid WAV audio payload: {exc}",
        ) from exc

    try:
        text = recognizer.recognize_google(audio, language=primary_lang)
        return {
            "text": text.strip(),
            "language": primary_lang,
            "fallback_used": False,
            "no_speech": False,
        }
    except sr.UnknownValueError:
        if allow_fallback:
            secondary_lang = "en-IN" if primary_lang == "ta-IN" else "ta-IN"
            try:
                text = recognizer.recognize_google(audio, language=secondary_lang)
                return {
                    "text": text.strip(),
                    "language": secondary_lang,
                    "fallback_used": True,
                    "no_speech": False,
                }
            except sr.UnknownValueError:
                pass
            except sr.RequestError as exc:
                logger.warning("Speech fallback request error: %s", exc)
                raise HTTPException(
                    status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                    detail=f"Speech recognition service unavailable: {exc}",
                ) from exc

        return {
            "text": "",
            "language": primary_lang,
            "fallback_used": False,
            "no_speech": True,
        }
    except sr.RequestError as exc:
        logger.warning("Speech primary request error: %s", exc)
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Speech recognition service unavailable: {exc}",
        ) from exc


@router.post("/transcribe")
async def transcribe_speech(
    file: UploadFile = File(...),
    language: str = Form(default="en-IN"),
    allow_fallback: bool = Form(default=False),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    raw_bytes = await file.read()
    if not raw_bytes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Audio file is empty.",
        )
    if len(raw_bytes) > MAX_AUDIO_BYTES:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="Audio recording exceeds 15 MB limit.",
        )

    return recognize_wav_bytes(
        raw_bytes,
        language=language,
        allow_fallback=allow_fallback,
    )
