import sys
import os
import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "../../backend")))
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "../..")))

from app.main import app

client = TestClient(app)


def test_login_success():
    response = client.post(
        "/api/v1/auth/login",
        json={"username": "security", "password": "12345"},
    )
    assert response.status_code == 200
    data = response.json()
    assert "access_token" in data
    assert data["role"] == "security"
    assert data["username"] == "security"


def test_login_invalid_password():
    response = client.post(
        "/api/v1/auth/login",
        json={"username": "security", "password": "wrongpassword"},
    )
    assert response.status_code == 401
    assert "detail" in response.json()


def test_get_current_user_me():
    # 1. Login
    login_res = client.post(
        "/api/v1/auth/login",
        json={"username": "supervisor", "password": "12345"},
    )
    assert login_res.status_code == 200
    token = login_res.json()["access_token"]

    # 2. Call /auth/me
    me_res = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert me_res.status_code == 200
    user_data = me_res.json()
    assert user_data["username"] == "supervisor"
    assert user_data["role"] == "supervisor"


def test_protected_route_without_token():
    res = client.get("/api/v1/auth/me")
    assert res.status_code == 401


@pytest.mark.parametrize(
    "phone,expected_role",
    [
        ("1234567890", "security"),
        ("1234567891", "supervisor"),
        ("1234567892", "cso"),
        ("1234567893", "manager"),
        ("1234567894", "admin"),
        ("1234567895", "warden"),
        ("1234567896", "staff"),
        ("1234567897", "access-supervisor"),
        ("1234567807", "access-supervisor"),
        ("1234567898", "students"),
        ("1234567899", "welfare"),
    ],
)
def test_login_with_official_mobile_number(phone, expected_role):
    response = client.post(
        "/api/v1/auth/login",
        json={"username": phone, "password": "12345"},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["role"] == expected_role
    assert data["phone"] == phone


def test_multi_device_login_and_logout_counts():
    # Log in same account from two distinct devices, verify deduplication + logout decrement
    res1 = client.post(
        "/api/v1/auth/login",
        json={"username": "1234567890", "password": "12345", "device_id": "test-dev-1"},
    )
    assert res1.status_code == 200
    token1 = res1.json()["access_token"]

    res1_dup = client.post(
        "/api/v1/auth/login",
        json={"username": "1234567890", "password": "12345", "device_id": "test-dev-1"},
    )
    assert res1_dup.status_code == 200

    res2 = client.post(
        "/api/v1/auth/login",
        json={"username": "1234567890", "password": "12345", "device_id": "test-dev-2"},
    )
    assert res2.status_code == 200

    counts_res = client.get("/api/v1/auth/device-counts", headers={"Authorization": f"Bearer {token1}"})
    assert counts_res.status_code == 200
    sec_entry = next((row for row in counts_res.json() if row["username"] == "security"), None)
    assert sec_entry is not None
    assert sec_entry["device_count"] >= 2

    # Log out both test devices so count decrements accurately
    out1 = client.post(
        "/api/v1/auth/logout",
        json={"device_id": "test-dev-1"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert out1.status_code == 200
    out2 = client.post(
        "/api/v1/auth/logout",
        json={"device_id": "test-dev-2"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert out2.status_code == 200

    after_res = client.get("/api/v1/auth/device-counts", headers={"Authorization": f"Bearer {token1}"})
    assert after_res.status_code == 200
    sec_after = next((row for row in after_res.json() if row["username"] == "security"), None)
    after_count = sec_after["device_count"] if sec_after else 0
    assert after_count == sec_entry["device_count"] - 2
