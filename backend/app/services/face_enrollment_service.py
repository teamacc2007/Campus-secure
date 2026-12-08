import base64
import json
import os
import re
import sys
from datetime import datetime, timezone
from typing import Any, List, Optional, Tuple

import cv2
import numpy as np
from sqlalchemy.orm import Session

# Ensure repository root is importable for ai/ modules
_REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
if _REPO_ROOT not in sys.path:
    sys.path.insert(0, _REPO_ROOT)

from ai.detector import FaceDetector
from ai.embedder import FaceEmbedder
from app.core.config import settings
from app.models.biometric import BiometricTemplate
from app.models.student import Student

_detector: Optional[FaceDetector] = None
_embedder: Optional[FaceEmbedder] = None


def _get_models() -> Tuple[FaceDetector, FaceEmbedder]:
    """Lazily initialize singleton YuNet detector and SFace embedder."""
    global _detector, _embedder
    if _detector is None:
        _detector = FaceDetector(model_path=settings.FACE_DETECTION_MODEL_PATH)
    if _embedder is None:
        _embedder = FaceEmbedder(model_path=settings.FACE_RECOGNITION_MODEL_PATH)
    return _detector, _embedder


def _resolve_repo_path(*parts: str) -> str:
    return os.path.abspath(os.path.join(_REPO_ROOT, *parts))


def decode_student_photo(photo_str: Optional[str]) -> Optional[np.ndarray]:
    """
    Decode a student's photo from a base64 data URI, raw base64 string,
    or local /faces/... / /media/... static path into a BGR OpenCV image.
    """
    if not photo_str or not isinstance(photo_str, str):
        return None
    raw = photo_str.strip()
    if not raw:
        return None

    # Local public/faces/... or /media/... relative asset paths
    if raw.startswith("/faces/"):
        rel = raw.lstrip("/")
        local_path = _resolve_repo_path("public", rel)
        if os.path.exists(local_path):
            return cv2.imread(local_path)
        return None

    if raw.startswith("/media/"):
        rel = raw[len("/media/"):].lstrip("/")
        local_path = os.path.join(settings.LOCAL_STORAGE_DIR, rel)
        if os.path.exists(local_path):
            return cv2.imread(local_path)
        return None

    # Data URL or raw base64 image
    if raw.startswith("data:") or "," in raw[:64]:
        if "," not in raw:
            return None
        raw = raw.split(",", 1)[1]

    try:
        img_bytes = base64.b64decode(raw)
        nparr = np.frombuffer(img_bytes, np.uint8)
        img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        return img
    except Exception:
        return None


def _extract_primary_face_embedding(
    img: np.ndarray,
    detector: FaceDetector,
    embedder: FaceEmbedder,
) -> Optional[List[float]]:
    if img is None or img.size == 0:
        return None
    faces = detector.detect_faces(img)
    if not faces:
        return None
    sig_faces = [f for f in faces if f["box"][2] >= 30 and f["box"][3] >= 30]
    candidates = sig_faces if sig_faces else faces
    candidates.sort(key=lambda f: f["box"][2] * f["box"][3], reverse=True)
    primary = candidates[0]
    if len(primary.get("landmarks", [])) < 2:
        return None
    vec = embedder.extract_embedding(img, primary)
    return vec.tolist() if hasattr(vec, "tolist") else list(vec)


def extract_enrollment_embeddings(
    image_bgr: np.ndarray,
    strict: bool = True,
) -> List[List[float]]:
    """
    Extract SFace 128-d face embeddings for both the original orientation
    and horizontally flipped orientation so camera mirroring matches accurately.
    """
    if image_bgr is None or image_bgr.size == 0:
        if strict:
            raise ValueError("Uploaded student photo could not be read as a valid image.")
        return []

    detector, embedder = _get_models()

    # Downscale ultra-high-res phone photos slightly if huge so YuNet detects reliably
    h, w = image_bgr.shape[:2]
    work_img = image_bgr
    if max(h, w) > 1280:
        scale = 1280.0 / max(h, w)
        work_img = cv2.resize(image_bgr, (int(w * scale), int(h * scale)))

    primary_emb = _extract_primary_face_embedding(work_img, detector, embedder)
    if primary_emb is None:
        if strict:
            raise ValueError(
                "No clear face detected in the student photo. Please upload or capture a clear front-facing photo."
            )
        return []

    embeddings: List[List[float]] = [primary_emb]

    flipped_img = cv2.flip(work_img, 1)
    flipped_emb = _extract_primary_face_embedding(flipped_img, detector, embedder)
    if flipped_emb is not None:
        embeddings.append(flipped_emb)

    return embeddings


def save_enrolled_photo_file(register_number: str, image_bgr: np.ndarray) -> str:
    """Save an enrolled student's photo cleanly on disk and return its public /faces URL."""
    safe_reg = re.sub(r"[^A-Za-z0-9_-]+", "_", register_number.strip().upper()) or "student"
    filename = f"{safe_reg}.jpg"

    upload_path = os.path.join(settings.LOCAL_STORAGE_DIR, "student_photos", filename)
    public_path = _resolve_repo_path("public", "faces", "enrolled", filename)

    os.makedirs(os.path.dirname(upload_path), exist_ok=True)
    os.makedirs(os.path.dirname(public_path), exist_ok=True)

    cv2.imwrite(upload_path, image_bgr)
    cv2.imwrite(public_path, image_bgr)
    return f"/faces/enrolled/{filename}"


def _sync_enrolled_embeddings_json(
    register_number: str,
    name: str,
    embeddings: List[List[float]],
) -> None:
    emb_file = _resolve_repo_path("public", "faces", "enrolled_embeddings.json")
    try:
        all_embs: dict[str, Any] = {}
        if os.path.exists(emb_file):
            with open(emb_file, "r", encoding="utf-8") as f:
                loaded = json.load(f)
                if isinstance(loaded, dict):
                    all_embs = loaded
        all_embs[register_number.strip().upper()] = embeddings
        if name and name.strip():
            all_embs[name.strip()] = embeddings
        with open(emb_file, "w", encoding="utf-8") as f:
            json.dump(all_embs, f, indent=2)
    except Exception as exc:
        print(f"[FaceEnrollment] Could not sync enrolled_embeddings.json: {exc}")


def enroll_student_biometrics(
    db: Session,
    student: Student,
    photo_input: Optional[str] = None,
    strict: bool = True,
) -> bool:
    """
    Detect face, extract SFace 128-d embeddings, store photo file cleanly, and persist
    embeddings to Student, BiometricTemplate, and enrolled_embeddings.json.
    """
    source_photo = photo_input if photo_input is not None else student.photo_url
    if not source_photo:
        return False

    img = decode_student_photo(source_photo)
    if img is None:
        if strict:
            raise ValueError("Could not decode the uploaded student photo.")
        return False

    embeddings = extract_enrollment_embeddings(img, strict=strict)
    if not embeddings:
        return False

    # Replace oversized base64 data URIs with a short static file path on disk
    if source_photo.strip().startswith("data:") or (
        not source_photo.strip().startswith("/faces/")
        and not source_photo.strip().startswith("/media/")
    ):
        student.photo_url = save_enrolled_photo_file(student.register_number, img)

    serialized = json.dumps(embeddings)
    student.face_embedding = serialized

    reg_clean = student.register_number.strip().upper()
    bt = (
        db.query(BiometricTemplate)
        .filter(BiometricTemplate.person_identifier == reg_clean)
        .first()
    )
    if bt:
        bt.embedding_data = serialized
        bt.enrolled_at = datetime.now(timezone.utc)
        bt.is_active = True
    else:
        db.add(
            BiometricTemplate(
                person_type="student",
                person_identifier=reg_clean,
                embedding_data=serialized,
                model_version="sface-yunet-v1",
                is_active=True,
            )
        )

    _sync_enrolled_embeddings_json(reg_clean, student.name, embeddings)
    return True


def backfill_missing_student_embeddings(db: Session) -> int:
    """
    Enroll biometrics for any existing DB student record that has a photo_url
    but missing face_embedding (e.g. records created before backend enrollment).
    """
    candidates = (
        db.query(Student)
        .filter((Student.face_embedding.is_(None)) | (Student.face_embedding == ""))
        .all()
    )
    updated = 0
    for student in candidates:
        if not student.photo_url:
            continue
        try:
            if enroll_student_biometrics(db, student, photo_input=student.photo_url, strict=False):
                updated += 1
        except Exception as exc:
            print(f"[FaceEnrollment] Backfill failed for {student.register_number}: {exc}")
    if updated > 0:
        db.commit()
        print(f"[FaceEnrollment] Backfilled face embeddings for {updated} student(s).")
    return updated
