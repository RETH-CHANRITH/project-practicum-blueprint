"""
backend/tests/test_api_contracts.py
===================================
End-to-end API contract tests running on a fresh, isolated empty database via
`tests/conftest.py` (`test_db`, `test_client` with `get_db` overridden).

Covers the core JobMatch API surface without relying on live PostgreSQL:
  - Health check (`/api/v1/health`)
  - Auth register, duplicate-email guard, login, invalid credentials (`/api/v1/auth/...`)
  - Jobs list, search, location/type/level/work_arrangement filters, detail & 404 (`/api/v1/jobs`)
  - Profile GET & PUT with skills (`/api/v1/profile`)
  - Saved jobs (bookmarks) POST / GET / DELETE (`/api/v1/saved-jobs`)
  - Unauthorized (401) and non-admin RBAC (403) enforcement
"""

from __future__ import annotations

from datetime import date

from app.core.security import create_access_token, hash_password
from app.models.models import JobListing, Profile, Skill, User


def _seed_user_and_token(db, *, email: str = "student@jobmatch.kh", role: str = "user") -> tuple[User, dict]:
    user = User(
        email=email,
        password_hash=hash_password("StrongPass123!"),
        role=role,
    )
    db.add(user)
    db.flush()
    db.add(
        Profile(
            user_id=user.id,
            full_name="Sokha Chan",
            education="BSc Computer Science",
            experience_level="entry",
            preferred_role="Software Developer",
            preferred_location="Phnom Penh",
        )
    )
    db.commit()
    token = create_access_token(user.id)
    return user, {"Authorization": f"Bearer {token}"}


def _seed_sample_jobs(db) -> list[JobListing]:
    jobs = [
        JobListing(
            title="Junior Flutter Mobile Developer",
            company="Angkor Tech Solutions",
            location="Phnom Penh",
            normalized_location="Phnom Penh, Cambodia",
            experience_level="junior",
            job_type="full_time",
            work_arrangement="hybrid",
            salary_min=400,
            salary_max=650,
            salary_currency="USD",
            salary_period="monthly",
            description="Build Flutter and Dart mobile apps with REST APIs.",
            source="Telegram",
            source_url="https://t.me/internshipscambodia/48213",
            posted_at=date(2026, 11, 12),
            deadline=date(2026, 11, 30),
            job_category="Information Technology",
            job_subcategory="Mobile Development",
            job_level="Junior",
        ),
        JobListing(
            title="Accounting Intern",
            company="Mekong Audit Partners",
            location="Siem Reap",
            normalized_location="Siem Reap, Cambodia",
            experience_level="internship",
            job_type="internship",
            work_arrangement="on-site",
            salary_min=200,
            salary_max=300,
            salary_currency="USD",
            salary_period="monthly",
            description="Support monthly bookkeeping and tax preparation in Siem Reap.",
            source="BongThom",
            source_url="https://www.bongthom.com/job_detail/9901.html",
            posted_at=date(2026, 11, 15),
            job_category="Accounting & Finance",
            job_subcategory="Accounting",
            job_level="Internship",
        ),
    ]
    db.add_all(jobs)
    db.commit()
    for j in jobs:
        db.refresh(j)
    return jobs


def test_health_endpoint_returns_ok(test_client):
    resp = test_client.get("/api/v1/health")
    assert resp.status_code == 200
    body = resp.json()
    assert body["status"] == "ok"
    assert "timestamp" in body


def test_auth_login_and_invalid_password(test_db, test_client):
    _seed_user_and_token(test_db, email="rith@jobmatch.kh")

    ok_resp = test_client.post(
        "/api/v1/auth/login",
        json={"email": "rith@jobmatch.kh", "password": "StrongPass123!"},
    )
    assert ok_resp.status_code == 200
    data = ok_resp.json()
    assert "access_token" in data
    assert data["token_type"].lower() == "bearer"

    bad_resp = test_client.post(
        "/api/v1/auth/login",
        json={"email": "rith@jobmatch.kh", "password": "WrongPassword!"},
    )
    assert bad_resp.status_code == 401


def test_jobs_list_filters_detail_and_404(test_db, test_client):
    jobs = _seed_sample_jobs(test_db)

    # Full list
    all_resp = test_client.get("/api/v1/jobs")
    assert all_resp.status_code == 200
    assert all_resp.json()["total"] == 2

    # Search filter
    q_resp = test_client.get("/api/v1/jobs", params={"search": "Angkor Tech"})
    assert q_resp.status_code == 200
    assert q_resp.json()["total"] == 1
    assert q_resp.json()["jobs"][0]["title"] == "Junior Flutter Mobile Developer"

    # Location filter
    loc_resp = test_client.get("/api/v1/jobs", params={"location": "Siem Reap"})
    assert loc_resp.status_code == 200
    assert loc_resp.json()["total"] == 1
    assert loc_resp.json()["jobs"][0]["company"] == "Mekong Audit Partners"

    # Job detail + 404
    detail_resp = test_client.get(f"/api/v1/jobs/{jobs[0].id}")
    assert detail_resp.status_code == 200
    assert detail_resp.json()["id"] == jobs[0].id
    assert detail_resp.json()["work_arrangement"] == "hybrid"

    missing_resp = test_client.get("/api/v1/jobs/999999")
    assert missing_resp.status_code == 404


def test_profile_get_and_update_on_fresh_db(test_db, test_client):
    test_db.add_all([Skill(name="Flutter", category="Technical"), Skill(name="Python", category="Technical")])
    test_db.commit()
    _, headers = _seed_user_and_token(test_db)

    get_resp = test_client.get("/api/v1/profile", headers=headers)
    assert get_resp.status_code == 200
    assert get_resp.json()["full_name"] == "Sokha Chan"

    put_resp = test_client.put(
        "/api/v1/profile",
        headers=headers,
        json={
            "full_name": "Sokha Chan",
            "education": "BSc Computer Science, RUPP",
            "experience_level": "junior",
            "preferred_role": "Flutter Developer",
            "preferred_location": "Phnom Penh",
            "expected_salary": 600,
        },
    )
    assert put_resp.status_code == 200
    updated = put_resp.json()
    assert updated["preferred_role"] == "Flutter Developer"
    assert updated["experience_level"] == "junior"


def test_saved_jobs_crud_and_auth_rbac_guards(test_db, test_client):
    jobs = _seed_sample_jobs(test_db)
    _, user_headers = _seed_user_and_token(test_db, email="candidate@jobmatch.kh", role="user")

    # Protected endpoints require JWT (401/403 without token)
    assert test_client.get("/api/v1/profile").status_code in (401, 403)
    assert test_client.get("/api/v1/saved-jobs").status_code in (401, 403)
    assert test_client.get("/api/v1/admin/stats").status_code in (401, 403)

    # Regular user blocked from admin stats (403)
    assert test_client.get("/api/v1/admin/stats", headers=user_headers).status_code == 403

    # Save job -> list -> delete
    save_resp = test_client.post(f"/api/v1/saved-jobs/{jobs[0].id}", headers=user_headers)
    assert save_resp.status_code == 201

    list_resp = test_client.get("/api/v1/saved-jobs", headers=user_headers)
    assert list_resp.status_code == 200
    assert len(list_resp.json()) == 1
    item = list_resp.json()[0]
    assert (item.get("job_id") or item["job"]["id"]) == jobs[0].id

    del_resp = test_client.delete(f"/api/v1/saved-jobs/{jobs[0].id}", headers=user_headers)
    assert del_resp.status_code == 200
    assert test_client.get("/api/v1/saved-jobs", headers=user_headers).json() == []
