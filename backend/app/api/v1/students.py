import base64
import io
from typing import Dict, List, Optional
from fastapi import APIRouter, Body, Depends, File, HTTPException, Query, UploadFile, status
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.schemas.student import (
    StudentOut,
    StudentCreate,
    StudentUpdate,
    StudentBulkImportRequest,
    StudentBulkImportResponse,
    AccommodationUpdateRequest,
    StudentAccommodationOut,
    AccommodationHistoryOut,
)
from app.services.student_service import (
    get_student_by_register_number,
    search_students,
    create_student,
    update_student_record,
    delete_student_by_register_number,
    bulk_import_students_with_training,
    get_student_accommodation,
    update_student_accommodation,
)
from app.models.manager_request import ManagerRequest
from app.api.deps import get_current_user, get_current_user_optional
from app.api.v1.admin_settings import (
    DEFAULT_MANAGER_EDIT_PERMISSIONS,
    KEY_MANAGER_PERMISSIONS,
    get_permission_config,
)
from app.models.user import User

router = APIRouter(prefix="/students", tags=["Students"])


def _forbid_cso(current_user: Optional[User]) -> None:
    if current_user and current_user.role == "cso":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="CSO cannot access student data.",
        )


@router.get("/", response_model=List[StudentOut])
def list_students_endpoint(
    query: Optional[str] = Query(None),
    department: Optional[str] = Query(None),
    residence_type: Optional[str] = Query(None),
    institution_id: Optional[int] = Query(None),
    skip: int = Query(0, ge=0),
    limit: int = Query(100, ge=1, le=500),
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    return search_students(
        db,
        query=query,
        department=department,
        residence_type=residence_type,
        institution_id=institution_id,
        skip=skip,
        limit=limit,
    )


@router.get("/accommodation/{register_number}", response_model=StudentAccommodationOut)
def get_accommodation_endpoint(
    register_number: str,
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    _forbid_cso(current_user)
    res = get_student_accommodation(db, register_number)
    if not res:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Student with register number '{register_number}' not found.",
        )
    return res


@router.put("/accommodation/{register_number}", response_model=StudentAccommodationOut)
@router.post("/accommodation/{register_number}", response_model=StudentAccommodationOut)
def update_accommodation_endpoint(
    register_number: str,
    payload: AccommodationUpdateRequest,
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    _forbid_cso(current_user)
    try:
        updated_by = payload.updated_by
        if current_user and current_user.full_name:
            updated_by = current_user.full_name
        elif not updated_by:
            updated_by = "Student Welfare"
        payload.updated_by = updated_by

        return update_student_accommodation(db, register_number, payload)
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve))
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(e))


@router.post("/bulk-import", response_model=StudentBulkImportResponse)
def bulk_import_students_endpoint(
    payload: StudentBulkImportRequest,
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    _forbid_cso(current_user)
    if current_user and current_user.role in ("security", "staff"):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not permitted to bulk import students.")
    actor_name = (payload.updated_by or (current_user.full_name if current_user else None) or "A. Balaji").strip()
    return bulk_import_students_with_training(
        db,
        payload.records,
        upsert_existing=payload.upsert_existing,
        updated_by=actor_name,
    )


@router.post("/extract-excel-photos")
async def extract_excel_embedded_photos(
    file: UploadFile = File(...),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    """Extract embedded images anchored in Excel rows (0-based Excel row index -> data URI)."""
    _forbid_cso(current_user)
    content = await file.read()
    row_images: Dict[int, str] = {}
    try:
        import openpyxl
        wb = openpyxl.load_workbook(io.BytesIO(content), data_only=True)
        ws = wb.active
        for img in getattr(ws, "_images", []):
            try:
                anchor = getattr(img, "anchor", None)
                from_marker = getattr(anchor, "_from", None)
                if from_marker is None:
                    continue
                row_idx_zero_based = int(from_marker.row)
                raw_bytes = img._data()
                if not raw_bytes:
                    continue
                mime = "image/png"
                img_fmt = (getattr(img, "format", None) or "").lower()
                if img_fmt in ("jpg", "jpeg"):
                    mime = "image/jpeg"
                elif img_fmt == "webp":
                    mime = "image/webp"
                b64 = base64.b64encode(raw_bytes).decode("ascii")
                row_images[row_idx_zero_based] = f"data:{mime};base64,{b64}"
            except Exception:
                continue
    except Exception:
        pass
    return {"row_images": row_images}


@router.get("/by-register/{register_number}", response_model=StudentOut)
def get_student_by_register_endpoint(
    register_number: str,
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    _forbid_cso(current_user)
    student = get_student_by_register_number(db, register_number)
    if not student:
        raise HTTPException(status_code=404, detail="Student not found.")
    return student


def _find_approved_student_request(
    db: Session,
    request_type: str,
    register_number: str,
    approval_request_id: Optional[str] = None,
) -> Optional[ManagerRequest]:
    target_reg = register_number.strip().upper()
    q = db.query(ManagerRequest).filter(ManagerRequest.status == "Approved")
    if approval_request_id:
        q = q.filter(ManagerRequest.request_id == approval_request_id.strip())
    for req in q.order_by(ManagerRequest.id.desc()).all():
        meta = req.metadata_json or {}
        if str(meta.get("request_type") or "").strip().lower() != request_type:
            continue
        student_data = meta.get("student_data") or {}
        req_reg = str(student_data.get("registerNumber") or student_data.get("register_number") or meta.get("register_number") or "").strip().upper()
        if req_reg == target_reg:
            return req
    return None


@router.post("/", response_model=StudentOut)
def create_student_endpoint(
    student_in: StudentCreate,
    approval_request_id: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    _forbid_cso(current_user)
    if current_user and current_user.role in ("security", "staff"):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not permitted to enroll students.")
    approved_req: Optional[ManagerRequest] = None
    if current_user and current_user.role == "manager":
        approved_req = _find_approved_student_request(db, "add_student", student_in.register_number, approval_request_id)
        if not approved_req:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Admin approval is required before an Institute Manager can add a student.",
            )
    existing = get_student_by_register_number(db, student_in.register_number)
    if existing:
        raise HTTPException(status_code=400, detail="Student register number already exists.")
    try:
        created = create_student(db, student_in)
        if approved_req:
            approved_req.status = "Completed"
            db.commit()
        return created
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve))


@router.delete("/{register_number}")
def delete_student_endpoint(
    register_number: str,
    approval_request_id: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    _forbid_cso(current_user)
    if current_user and current_user.role in ("security", "staff"):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not permitted to remove students.")
    approved_req: Optional[ManagerRequest] = None
    if current_user and current_user.role == "manager":
        approved_req = _find_approved_student_request(db, "remove_student", register_number, approval_request_id)
        if not approved_req:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Admin approval is required before an Institute Manager can remove a student.",
            )
    deleted = delete_student_by_register_number(db, register_number)
    if not deleted:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Student not found.")
    if approved_req:
        approved_req.status = "Completed"
        db.commit()
    return {"success": True, "deleted": deleted}


@router.put("/{register_number}", response_model=StudentOut)
@router.patch("/{register_number}", response_model=StudentOut)
def update_student_endpoint(
    register_number: str,
    payload: StudentUpdate,
    db: Session = Depends(get_db),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    _forbid_cso(current_user)
    if current_user and current_user.role in ("security", "staff"):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not permitted to update student records.")
    if current_user and current_user.role == "manager":
        perm_cfg, _ = get_permission_config(db, KEY_MANAGER_PERMISSIONS, DEFAULT_MANAGER_EDIT_PERMISSIONS)
        existing_student = get_student_by_register_number(db, register_number)
        if not existing_student:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Student not found.")

        def _norm_cmp(key: str, val: Optional[str]) -> str:
            s = (val or "").strip()
            if key == "residence_type" and s.lower() in ("hostel", "hosteller", "hosteler"):
                return "Hosteller"
            if key == "residence_type" and s.lower() in ("day scholar", "dayscholar"):
                return "Day Scholar"
            return s

        perm_to_field = (
            ("name", "name", "Student Name"),
            ("department", "department", "Department"),
            ("year", "year_roman", "Year of Study"),
            ("batch", "batch", "Batch"),
            ("accommodationType", "residence_type", "Accommodation Type"),
            ("hostelName", "hostel_name", "Hostel Name"),
            ("roomNumber", "room_number", "Room Number"),
            ("transportationType", "transportation_type", "Mode of Transport"),
            ("residentialLocation", "residential_address", "Location"),
            ("boardingPoint", "bus_boarding_point", "Bus Boarding Point"),
            ("routeNumber", "bus_route", "Bus Route Number"),
        )
        sent = payload.model_dump(exclude_unset=True)
        accomm_switched = (
            perm_cfg.get("accommodationType", True)
            and "residence_type" in sent
            and _norm_cmp("residence_type", sent.get("residence_type"))
            != _norm_cmp("residence_type", existing_student.residence_type)
        )
        switch_cleared_fields = {
            "hostel_name",
            "room_number",
            "transportation_type",
            "residential_address",
            "vehicle_number",
            "bus_boarding_point",
            "bus_route",
        }
        for perm_key, col_name, label in perm_to_field:
            if not perm_cfg.get(perm_key, True) and col_name in sent:
                new_cmp = _norm_cmp(col_name, sent.get(col_name))
                old_cmp = _norm_cmp(col_name, getattr(existing_student, col_name, None))
                if accomm_switched and col_name in switch_cleared_fields and new_cmp == "":
                    continue
                if new_cmp != old_cmp:
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail=f"Field '{label}' is locked by Super admin.",
                    )
    if current_user and current_user.full_name and not payload.updated_by:
        payload.updated_by = current_user.full_name
    try:
        updated = update_student_record(db, register_number, payload)
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve))
    if not updated:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Student not found.")
    return updated


@router.post("/{register_number}/enroll-face", response_model=StudentOut)
def enroll_student_face_endpoint(
    register_number: str,
    photo_url: str = Body(..., embed=True),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    _forbid_cso(current_user)
    from app.services.face_enrollment_service import enroll_student_biometrics

    student = get_student_by_register_number(db, register_number)
    if not student:
        raise HTTPException(status_code=404, detail="Student not found.")
    try:
        enroll_student_biometrics(db, student, photo_input=photo_url, strict=True)
        db.commit()
        db.refresh(student)
        return student
    except ValueError as ve:
        db.rollback()
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve))

