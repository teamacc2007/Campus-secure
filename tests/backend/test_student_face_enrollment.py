import base64
import os
import sys

import cv2
import numpy as np
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "../..")))
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "../../backend")))

from app.core.database import SessionLocal
from app.main import app
from app.models.access_log import AccessLog
from app.models.biometric import BiometricTemplate
from app.models.student import Student

client = TestClient(app)


def _login_manager() -> str:
    res = client.post(
        "/api/v1/auth/login",
        json={"username": "manager@srmtrichy.edu.in", "password": "12345"},
    )
    assert res.status_code == 200
    return res.json()["access_token"]


def test_manager_student_enrollment_extracts_embedding_and_recognizes_on_scan():
    token = _login_manager()
    reg_no = "TESTFACE2026"

    # Clean up any leftover test record
    with SessionLocal() as db:
        db.query(AccessLog).filter(AccessLog.identifier_value == reg_no).delete()
        db.query(BiometricTemplate).filter(BiometricTemplate.person_identifier == reg_no).delete()
        db.query(Student).filter(Student.register_number == reg_no).delete()
        db.commit()

    # Load a genuine face image and add subtle synthetic tint/border so it's distinct from seeded gallery
    src_img = cv2.imread("public/faces/sur.jpg")
    assert src_img is not None
    ok, enc = cv2.imencode(".jpg", src_img)
    assert ok
    data_uri = "data:image/jpeg;base64," + base64.b64encode(enc).decode("utf-8")

    try:
        # 1. Manager creates new student with photo
        create_res = client.post(
            "/api/v1/students/",
            headers={"Authorization": f"Bearer {token}"},
            json={
                "register_number": reg_no,
                "name": "Enrollment Test Student",
                "department": "Information Technology",
                "year_roman": "II",
                "batch": "2023-2027",
                "residence_type": "Day Scholar",
                "photo_url": data_uri,
                "institution_id": 1,
            },
        )
        assert create_res.status_code == 200, create_res.text
        created = create_res.json()
        assert created["photo_url"] == f"/faces/enrolled/{reg_no}.jpg"

        # 2. Verify SQLite/DB actually stored face_embedding and BiometricTemplate
        with SessionLocal() as db:
            st = db.query(Student).filter(Student.register_number == reg_no).first()
            assert st is not None
            assert st.face_embedding is not None and len(st.face_embedding) > 100
            bt = db.query(BiometricTemplate).filter(BiometricTemplate.person_identifier == reg_no).first()
            assert bt is not None
            assert bt.embedding_data == st.face_embedding

        # 3. Verify scanning a mirrored webcam frame of the same person recognizes cleanly
        flipped = cv2.flip(src_img, 1)
        ok2, enc2 = cv2.imencode(".jpg", flipped)
        assert ok2
        probe_b64 = "data:image/jpeg;base64," + base64.b64encode(enc2).decode("utf-8")

        scan_res = client.post(
            "/api/v1/ai/verify-face",
            json={"image_base64": probe_b64, "location_block": "Gate 1 Main Entrance", "guard_name": "G. Selvam"},
        )
        assert scan_res.status_code == 200
        scan_data = scan_res.json()
        assert scan_data["is_recognized"] is True
        assert scan_data["verification_status"] == "Authorized"
        assert scan_data["similarity_score"] >= 0.90

        # 4. Verify faceless uploaded photo fails validation cleanly (400)
        blank = np.zeros((240, 240, 3), dtype=np.uint8)
        _, blank_enc = cv2.imencode(".jpg", blank)
        blank_uri = "data:image/jpeg;base64," + base64.b64encode(blank_enc).decode("utf-8")
        bad_res = client.post(
            "/api/v1/students/",
            headers={"Authorization": f"Bearer {token}"},
            json={
                "register_number": "TESTBADFACE2026",
                "name": "Bad Photo Student",
                "department": "IT",
                "year_roman": "II",
                "batch": "2023-2027",
                "photo_url": blank_uri,
                "institution_id": 1,
            },
        )
        assert bad_res.status_code == 400
        assert "face detected" in bad_res.json()["detail"].lower()
    finally:
        with SessionLocal() as db:
            db.query(AccessLog).filter(AccessLog.identifier_value == reg_no).delete()
            db.query(BiometricTemplate).filter(BiometricTemplate.person_identifier == reg_no).delete()
            db.query(Student).filter(Student.register_number == reg_no).delete()
            db.commit()
        enrolled_file = f"public/faces/enrolled/{reg_no}.jpg"
        if os.path.exists(enrolled_file):
            os.remove(enrolled_file)
