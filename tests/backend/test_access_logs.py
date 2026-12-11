import sys
import os
import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "../../backend")))
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "../..")))

from app.main import app

client = TestClient(app)


@pytest.fixture(autouse=True, scope="module")
def _cleanup_access_log_sessions():
    yield
    from app.core.database import SessionLocal
    from app.models.user_device import UserDeviceSession
    with SessionLocal() as db:
        db.query(UserDeviceSession).delete()
        db.commit()


@pytest.fixture
def supervisor_token():
    res = client.post("/api/v1/auth/login", json={"username": "supervisor", "password": "12345"})
    return res.json()["access_token"]


@pytest.fixture
def security_token():
    res = client.post("/api/v1/auth/login", json={"username": "security", "password": "12345"})
    return res.json()["access_token"]


@pytest.fixture
def cso_token():
    res = client.post("/api/v1/auth/login", json={"username": "cso", "password": "12345"})
    return res.json()["access_token"]


@pytest.fixture
def manager_token():
    res = client.post("/api/v1/auth/login", json={"username": "manager", "password": "12345"})
    return res.json()["access_token"]


def test_log_access_and_cso_only_unauthorized_alerts_and_revoke(security_token, supervisor_token, cso_token, manager_token):
    # 1. Guard logs an unauthorized attempt
    log_payload = {
        "person_type": "Unauthorized",
        "name": "Unidentified Individual",
        "identifier_value": "NO-ID",
        "location_block": "Gate 2 Hospital Entrance",
        "event_type": "ENTRY",
        "verification_method": "Face Recognition",
        "verification_status": "Flagged",
        "review_status": "Pending Verification",
        "flag_reason": "Person attempted entry without valid student ID or visitor pass",
    }
    sec_headers = {"Authorization": f"Bearer {security_token}"}
    create_res = client.post("/api/v1/access-logs/", json=log_payload, headers=sec_headers)
    assert create_res.status_code == 201
    log_entry = create_res.json()
    log_id = log_entry["id"]
    assert log_entry["review_status"] == "Pending Verification"

    # 2. Supervisor & Manager CANNOT view unauthorized alerts; CSO CAN
    sup_headers = {"Authorization": f"Bearer {supervisor_token}"}
    cso_headers = {"Authorization": f"Bearer {cso_token}"}
    mgr_headers = {"Authorization": f"Bearer {manager_token}"}
    assert client.get("/api/v1/access-logs/alerts", headers=sup_headers).status_code == 403
    assert client.get("/api/v1/access-logs/alerts", headers=mgr_headers).status_code == 403
    alerts_res = client.get("/api/v1/access-logs/alerts", headers=cso_headers)
    assert alerts_res.status_code == 200
    alerts = alerts_res.json()
    assert any(a["id"] == log_id for a in alerts)

    # 3. Supervisor CANNOT revoke; only CSO can revoke
    sup_revoke = client.post(
        f"/api/v1/access-logs/{log_id}/review",
        json={"action_type": "Revoked", "reason": "Supervisor should not revoke"},
        headers=sup_headers,
    )
    assert sup_revoke.status_code == 403

    # 4. CSO reviews and marks as Revoked
    review_res = client.post(
        f"/api/v1/access-logs/{log_id}/review",
        json={"action_type": "Revoked", "reason": "Verified and cleared by CSO"},
        headers=cso_headers,
    )
    assert review_res.status_code == 200
    reviewed_entry = review_res.json()
    assert reviewed_entry["review_status"] == "Revoked"
    assert len(reviewed_entry["review_actions"]) >= 1
    assert reviewed_entry["review_actions"][-1]["type"] == "Revoked"


def test_unauthorized_count_endpoint():
    res = client.get("/api/v1/access-logs/unauthorized-count")
    assert res.status_code == 200
    data = res.json()
    assert "count" in data
    assert isinstance(data["count"], int)
    assert data["review_status"] == "Pending Verification"



def test_supervisor_assigned_guards():
    res = client.get("/api/v1/guards/assigned")
    assert res.status_code == 200
    guards = res.json()
    assert isinstance(guards, list)
    assert len(guards) >= 2
    codes = [g["guard_code"] for g in guards]
    assert "SG-101" in codes
    assert any(g["name"] == "G. Selvam" for g in guards)


def test_cso_unauthorized_records_filtering_and_supervisor_blocked(cso_token, supervisor_token, manager_token):
    # Supervisor and Manager are blocked from unauthorized records
    assert client.get("/api/v1/access-logs/supervisor-unauthorized", headers={"Authorization": f"Bearer {supervisor_token}"}).status_code == 403
    assert client.get("/api/v1/access-logs/supervisor-unauthorized", headers={"Authorization": f"Bearer {manager_token}"}).status_code == 403
    assert all(
        r["verification_status"] != "Unauthorized"
        for r in client.get("/api/v1/access-logs/", headers={"Authorization": f"Bearer {manager_token}"}).json()
    )

    headers = {"Authorization": f"Bearer {cso_token}"}
    
    # 1. Option 1: All unauthorized records
    res_all = client.get("/api/v1/access-logs/supervisor-unauthorized", headers=headers)
    assert res_all.status_code == 200
    data_all = res_all.json()
    assert "count" in data_all
    assert "records" in data_all
    assert data_all["count"] > 0
    
    # 2. Option 2: Filter by guard name (G. Selvam)
    res_selvam = client.get("/api/v1/access-logs/supervisor-unauthorized?guard_name=G.%20Selvam", headers=headers)
    assert res_selvam.status_code == 200
    data_selvam = res_selvam.json()
    assert all(r["guard_name"] == "G. Selvam" for r in data_selvam["records"])
    assert data_selvam["count"] <= data_all["count"]
    
    # 3. Filter by date range
    res_date = client.get(
        "/api/v1/access-logs/supervisor-unauthorized?from_date=2025-06-16&to_date=2025-06-16",
        headers=headers
    )
    assert res_date.status_code == 200
    data_date = res_date.json()
    assert all("2025-06-16" in r["timestamp"] for r in data_date["records"])
    
    # 4. Scope restriction: out-of-scope guard returns 403 Forbidden
    res_forbidden = client.get(
        "/api/v1/access-logs/supervisor-unauthorized?guard_id=9999",
        headers=headers
    )
    assert res_forbidden.status_code == 403
    assert "Access denied" in res_forbidden.json()["detail"]


def test_supervisor_review_authorised_action(supervisor_token, security_token):
    # 1. Guard logs an unauthorized event with photo
    log_payload = {
        "person_type": "Unauthorized",
        "name": "Unidentified Visitor",
        "identifier_value": "UNREC-99",
        "location_block": "Gate 1 Main Entrance",
        "event_type": "ENTRY",
        "verification_method": "Face Recognition",
        "verification_status": "Unauthorized",
        "review_status": "Pending Verification",
        "snapshot_url": "/faces/captured/intruder_test_sample.jpg",
        "guard_name": "G. Selvam",
        "flag_reason": "No matched facial biometric in database",
    }
    sec_res = client.post("/api/v1/access-logs/", json=log_payload, headers={"Authorization": f"Bearer {security_token}"})
    assert sec_res.status_code == 201
    log_id = sec_res.json()["id"]

    # 2. Supervisor marks as Authorised
    sup_headers = {"Authorization": f"Bearer {supervisor_token}"}
    res = client.post(
        f"/api/v1/access-logs/{log_id}/review",
        json={"action_type": "Authorised", "reason": "Host approval verified by supervisor"},
        headers=sup_headers,
    )
    assert res.status_code == 200
    data = res.json()
    assert data["review_status"] == "Authorised"
    assert data["verification_status"] == "Authorized"
    assert data["snapshot_url"] == "/faces/captured/intruder_test_sample.jpg"
    assert data["guard_name"] == "G. Selvam"
    assert len(data["review_actions"]) >= 1

    last_action = data["review_actions"][-1]
    assert last_action["type"] == "Authorised"
    assert last_action["actor"] in ("M. Rajesh", "Meera Nair")
    assert "SUP" in last_action["actorNumber"]
    assert last_action["previous_status"] == "Pending Verification"
    assert last_action["updated_status"] == "Authorised"

    # 3. Repeated request prevents duplicate actions
    repeat_res = client.post(
        f"/api/v1/access-logs/{log_id}/review",
        json={"action_type": "Authorised"},
        headers=sup_headers,
    )
    assert repeat_res.status_code == 200
    assert len(repeat_res.json()["review_actions"]) == len(data["review_actions"])


def test_supervisor_review_unauthorised_with_action_taken(supervisor_token, security_token):
    # 1. Guard logs an unauthorized event
    log_payload = {
        "person_type": "Unauthorized",
        "name": "Unidentified Individual",
        "identifier_value": "UNREC-100",
        "location_block": "Gate 1 Main Entrance",
        "event_type": "ENTRY",
        "verification_method": "Face Recognition",
        "verification_status": "Unauthorized",
        "review_status": "Pending Verification",
        "snapshot_url": "/faces/captured/intruder_sample_2.jpg",
        "guard_name": "G. Selvam",
    }
    sec_res = client.post("/api/v1/access-logs/", json=log_payload, headers={"Authorization": f"Bearer {security_token}"})
    assert sec_res.status_code == 201
    log_id = sec_res.json()["id"]

    # 2. Supervisor marks as Unauthorised with mandatory action taken
    sup_headers = {"Authorization": f"Bearer {supervisor_token}"}
    action_description = "Person escorted out of the premises"
    res = client.post(
        f"/api/v1/access-logs/{log_id}/review",
        json={"action_type": "Unauthorised", "reason": action_description},
        headers=sup_headers,
    )
    assert res.status_code == 200
    data = res.json()
    assert data["review_status"] == "Unauthorised"
    assert data["verification_status"] == "Unauthorized"
    assert data["snapshot_url"] == "/faces/captured/intruder_sample_2.jpg"

    last_action = data["review_actions"][-1]
    assert last_action["type"] == "Unauthorised"
    assert last_action["action_taken"] == action_description
    assert last_action["reason"] == action_description
    assert last_action["actor"] in ("M. Rajesh", "Meera Nair")

    # 3. Repeated submission does not create duplicate entries
    repeat_res = client.post(
        f"/api/v1/access-logs/{log_id}/review",
        json={"action_type": "Unauthorised", "reason": action_description},
        headers=sup_headers,
    )
    assert repeat_res.status_code == 200
    assert len(repeat_res.json()["review_actions"]) == len(data["review_actions"])


def test_get_campus_locations():
    res = client.get("/api/v1/access-logs/locations")
    assert res.status_code == 200
    locations = res.json()
    assert isinstance(locations, list)
    assert "Main Gate" in locations
    assert "Hospital" in locations
    assert "Gate 1 Main Entrance" in locations


def test_unauthorised_with_full_incident_details(supervisor_token, security_token):
    # 1. Guard logs an unauthorized event with original security data
    log_payload = {
        "person_type": "Unauthorized",
        "name": "Unidentified Person",
        "identifier_value": "UNREC-202",
        "location_block": "Gate 1 Main Entrance",
        "event_type": "ENTRY",
        "verification_method": "Face Recognition",
        "verification_status": "Unauthorized",
        "review_status": "Pending Verification",
        "snapshot_url": "/faces/captured/intruder_incident_photo.jpg",
        "guard_name": "G. Selvam",
    }
    sec_res = client.post("/api/v1/access-logs/", json=log_payload, headers={"Authorization": f"Bearer {security_token}"})
    assert sec_res.status_code == 201
    log_id = sec_res.json()["id"]

    # 2. Supervisor confirms Unauthorised with all incident details
    sup_headers = {"Authorization": f"Bearer {supervisor_token}"}
    incident_payload = {
        "action_type": "Unauthorised",
        "full_name": "Karthik Subramanian",
        "address": "12, College Road, Trichy, Tamil Nadu 620001",
        "contact_number": "+91 98450 12345",
        "vehicle_number": "TN 45 AX 1234",
        "location": "Main Gate",
        "incident_datetime": "2026-11-02T11:45",
        "action_taken": "Person referred to Campus Security after failed verification",
    }
    res = client.post(f"/api/v1/access-logs/{log_id}/review", json=incident_payload, headers=sup_headers)
    assert res.status_code == 200
    data = res.json()
    assert data["review_status"] == "Unauthorised"
    assert data["verification_status"] == "Unauthorized"
    # Verify original security data and photo are preserved
    assert data["snapshot_url"] == "/faces/captured/intruder_incident_photo.jpg"
    assert data["location_block"] == "Gate 1 Main Entrance"
    assert data["guard_name"] == "G. Selvam"

    # Verify incident details in Action History
    last_action = data["review_actions"][-1]
    assert last_action["type"] == "Unauthorised"
    assert last_action["full_name"] == "Karthik Subramanian"
    assert last_action["address"] == "12, College Road, Trichy, Tamil Nadu 620001"
    assert last_action["contact_number"] == "+91 98450 12345"
    assert last_action["vehicle_number"] == "TN 45 AX 1234"
    assert last_action["location"] == "Main Gate"
    assert last_action["incident_date"] == "2026-11-02"
    assert last_action["incident_time"] == "11:45"
    assert "Campus Security" in last_action["action_taken"]
    assert last_action["actor"] in ("M. Rajesh", "Meera Nair")
    assert "decision_timestamp" in last_action


def test_unauthorised_without_optional_vehicle(supervisor_token, security_token):
    # Guard logs unauthorized event
    sec_res = client.post(
        "/api/v1/access-logs/",
        json={
            "person_type": "Unauthorized",
            "name": "Unknown Visitor",
            "identifier_value": "UNREC-203",
            "location_block": "Gate 2 Hospital Entrance",
            "event_type": "ENTRY",
            "verification_method": "Face Recognition",
            "verification_status": "Unauthorized",
            "review_status": "Pending Verification",
            "snapshot_url": "/faces/captured/pedestrian_intruder.jpg",
            "guard_name": "P. Murugan",
        },
        headers={"Authorization": f"Bearer {security_token}"},
    )
    assert sec_res.status_code == 201
    log_id = sec_res.json()["id"]

    # Supervisor confirms Unauthorised without vehicle number (pedestrian)
    sup_headers = {"Authorization": f"Bearer {supervisor_token}"}
    incident_payload = {
        "action_type": "Unauthorised",
        "full_name": "Suresh Raina",
        "address": "5, Temple View St, Trichy",
        "contact_number": "9876543210",
        "location": "Hospital",
        "incident_datetime": "2026-11-02T10:15",
        "action_taken": "Person escorted out of the premises",
    }
    res = client.post(f"/api/v1/access-logs/{log_id}/review", json=incident_payload, headers=sup_headers)
    assert res.status_code == 200
    data = res.json()
    assert data["review_status"] == "Unauthorised"
    last_action = data["review_actions"][-1]
    assert last_action["full_name"] == "Suresh Raina"
    assert last_action["vehicle_number"] is None
    assert last_action["location"] == "Hospital"


def test_tamil_unicode_notes_and_review_roundtrip(supervisor_token, security_token):
    tamil_security_note = "Phone: 9876543210. அடையாள அட்டை இல்லை - Main gate security observation"
    sec_res = client.post(
        "/api/v1/access-logs/",
        json={
            "person_type": "Unauthorized",
            "name": "Unknown Individual",
            "identifier_value": "9876543210",
            "phone_number": "9876543210",
            "location_block": "Gate 1 Main Entrance",
            "event_type": "ENTRY",
            "verification_method": "Manual Security Flag",
            "verification_status": "Unauthorized",
            "review_status": "Pending Verification",
            "flag_reason": tamil_security_note,
        },
        headers={"Authorization": f"Bearer {security_token}"},
    )
    assert sec_res.status_code == 201
    created = sec_res.json()
    log_id = created["id"]
    assert created["flag_reason"] == tamil_security_note

    tamil_supervisor_reason = "விடுதி காப்பாளருடன் தொலைபேசியில் சரிபார்க்கப்பட்டது - Verified"
    sup_res = client.post(
        f"/api/v1/access-logs/{log_id}/review",
        json={"action_type": "Verified", "reason": tamil_supervisor_reason},
        headers={"Authorization": f"Bearer {supervisor_token}"},
    )
    assert sup_res.status_code == 200
    reviewed = sup_res.json()
    assert reviewed["review_actions"][-1]["reason"] == tamil_supervisor_reason

    list_res = client.get(
        "/api/v1/access-logs/",
        params={"query": "9876543210"},
        headers={"Authorization": f"Bearer {supervisor_token}"},
    )
    assert list_res.status_code == 200
    matched = [r for r in list_res.json() if r["id"] == log_id]
    assert len(matched) == 1
    assert matched[0]["flag_reason"] == tamil_security_note
    assert matched[0]["review_actions"][-1]["reason"] == tamil_supervisor_reason
