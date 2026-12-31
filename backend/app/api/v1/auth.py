from datetime import datetime, timedelta, timezone
from email.message import EmailMessage
import os
import secrets
import smtplib
from typing import Dict, List, Optional, Tuple
from fastapi import APIRouter, Body, Depends, HTTPException, Request, status
from sqlalchemy import func
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.core.security import get_password_hash
from app.schemas.auth import (
    DeviceCountOut,
    ForgotPasswordEmailRequest,
    LoginRequest,
    LogoutRequest,
    ResetPasswordEmailRequest,
    Token,
)
from app.schemas.user import UserOut
from app.services.auth_service import (
    authenticate_user,
    generate_user_tokens,
    get_active_device_counts,
    record_device_login,
    record_device_logout,
    resolve_device_id,
)
from app.api.deps import get_current_user, get_current_user_optional
from app.models.user import User

router = APIRouter(prefix="/auth", tags=["Authentication"])


def _should_enforce_single_device(req: Request) -> bool:
    """Allow the same account/mobile number to log in across multiple devices simultaneously."""
    return False


@router.post("/login", response_model=Token)
def login(request: LoginRequest, req: Request, db: Session = Depends(get_db)):
    user = authenticate_user(db, request.username, request.password)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Incorrect username or password.",
        )
    device_id = resolve_device_id(
        request.device_id,
        req.client.host if req.client else None,
        req.headers.get("user-agent"),
    )
    record_device_login(
        db,
        user,
        device_id,
        req.headers.get("user-agent"),
        enforce_single_device=_should_enforce_single_device(req),
    )
    return generate_user_tokens(user, device_id=device_id)


@router.post("/logout")
def logout(
    req: Request,
    payload: Optional[LogoutRequest] = Body(default=None),
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    if not current_user:
        return {"logged_out_devices": 0}
    explicit_id = payload.device_id if payload else None
    device_id = (
        explicit_id.strip()[:128]
        if explicit_id and explicit_id.strip()
        else resolve_device_id(
            None,
            req.client.host if req.client else None,
            req.headers.get("user-agent"),
        )
    )
    count = record_device_logout(db, current_user.id, device_id=device_id)
    return {"logged_out_devices": count}


@router.get("/device-counts", response_model=List[DeviceCountOut])
def list_active_device_counts(
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    return get_active_device_counts(db)


@router.get("/me", response_model=UserOut)
def get_current_user_profile(current_user: User = Depends(get_current_user)):
    return current_user


# In-memory store for CSO & Manager email password reset OTPs:
# { normalized_email: (otp_code, expires_at_utc) }
_PASSWORD_RESET_OTPS: Dict[str, Tuple[str, datetime]] = {}
_RESET_ALLOWED_ROLES = {"cso", "manager"}
_RESET_OTP_TTL_MINUTES = 15


def _send_reset_otp_email(recipient: str, full_name: str, otp_code: str) -> None:
    smtp_host = (os.getenv("SMTP_HOST") or "").strip()
    smtp_user = (os.getenv("SMTP_USER") or "").strip()
    smtp_password = (os.getenv("SMTP_PASSWORD") or "").strip()
    smtp_port = int((os.getenv("SMTP_PORT") or "587").strip() or "587")
    smtp_from = (os.getenv("SMTP_FROM") or smtp_user or "noreply@campussecure.local").strip()

    if not smtp_host or not smtp_user or not smtp_password:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Email service (SMTP_HOST, SMTP_USER, SMTP_PASSWORD) is not configured on the server.",
        )

    msg = EmailMessage()
    msg["Subject"] = "Campus Secure - Password Reset Code"
    msg["From"] = smtp_from
    msg["To"] = recipient
    msg.set_content(
        f"Hello {full_name or 'User'},\n\n"
        f"Your Campus Secure password reset code is: {otp_code}\n\n"
        f"This code will expire in {_RESET_OTP_TTL_MINUTES} minutes.\n"
        f"If you did not request a password reset, please ignore this email.\n"
    )

    try:
        with smtplib.SMTP(smtp_host, smtp_port, timeout=15) as server:
            server.starttls()
            server.login(smtp_user, smtp_password)
            server.send_message(msg)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=f"Failed to send reset email: {exc}",
        )


@router.post("/forgot-password")
def forgot_password_email(
    payload: ForgotPasswordEmailRequest,
    db: Session = Depends(get_db),
):
    normalized_email = payload.email.strip().lower()
    if not normalized_email or "@" not in normalized_email:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Enter a valid registered email address.",
        )

    user = (
        db.query(User)
        .filter(func.lower(User.email) == normalized_email)
        .first()
    )
    if not user or (user.role or "").strip().lower() not in _RESET_ALLOWED_ROLES:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Email password reset is only available for registered CSO and Manager accounts.",
        )

    otp_code = f"{secrets.randbelow(1000000):06d}"
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=_RESET_OTP_TTL_MINUTES)
    _send_reset_otp_email(normalized_email, user.full_name, otp_code)
    _PASSWORD_RESET_OTPS[normalized_email] = (otp_code, expires_at)

    return {
        "message": f"A password reset code has been sent to {normalized_email}.",
        "expires_in_minutes": _RESET_OTP_TTL_MINUTES,
    }


@router.post("/reset-password")
def reset_password_email(
    payload: ResetPasswordEmailRequest,
    db: Session = Depends(get_db),
):
    normalized_email = payload.email.strip().lower()
    otp_input = payload.otp.strip()
    new_password = payload.new_password

    entry = _PASSWORD_RESET_OTPS.get(normalized_email)
    if not entry:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No active reset code found for this email. Request a new code.",
        )

    stored_otp, expires_at = entry
    if datetime.now(timezone.utc) > expires_at:
        _PASSWORD_RESET_OTPS.pop(normalized_email, None)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Reset code has expired. Please request a new code.",
        )

    if not secrets.compare_digest(stored_otp, otp_input):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid reset code. Please check your email and try again.",
        )

    user = (
        db.query(User)
        .filter(func.lower(User.email) == normalized_email)
        .first()
    )
    if not user or (user.role or "").strip().lower() not in _RESET_ALLOWED_ROLES:
        _PASSWORD_RESET_OTPS.pop(normalized_email, None)
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Account not eligible for email password reset.",
        )

    user.hashed_password = get_password_hash(new_password)
    db.commit()
    _PASSWORD_RESET_OTPS.pop(normalized_email, None)

    return {"message": "Password reset successfully. You can now sign in with your new password."}
