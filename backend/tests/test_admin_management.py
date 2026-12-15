"""
API contract tests for Admin Management Endpoints (EP-31 – EP-34).
"""

from __future__ import annotations

from app.core.security import create_access_token
from app.models.models import JobListing, Profile, ProfileSkill, RawScrapedJob, Skill, User


def _headers(user: User) -> dict:
    token = create_access_token(user.id)
    return {"Authorization": f"Bearer {token}"}


def _seed_admin_and_candidate(test_db):
    admin = User(email="adm_mgmt@example.com", password_hash="hashed_pw", role="admin")
    cand = User(email="cand_mgmt@example.com", password_hash="secret_hash", role="user")
    skill = Skill(name="Flutter", category="Mobile")
    test_db.add_all([admin, cand, skill])
    test_db.flush()

    prof = Profile(
        user_id=cand.id,
        full_name="Dara Test",
        preferred_role="Mobile Developer",
        preferred_location="Phnom Penh",
        experience_level="entry",
    )
    test_db.add(prof)
    test_db.flush()
    test_db.add(ProfileSkill(profile_id=prof.id, skill_id=skill.id))
    test_db.commit()
    return admin, cand, skill


def test_ep31_toggle_job_status(test_client, test_db):
    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)
    job = JobListing(
        title="Backend Engineer",
        company="Tech KH",
        location="Phnom Penh",
        description="Build FastAPI services.",
        source="Jobify",
        source_url="https://jobify.works/jobs/adm-31",
        dedup_hash="adm-31-hash",
        is_active=True,
        status="active",
    )
    test_db.add(job)
    test_db.commit()

    # Non-admin blocked
    assert client.patch(f"/api/v1/admin/jobs/{job.id}/status", json={"is_active": False}, headers=_headers(cand)).status_code == 403
    # Missing job
    assert client.patch("/api/v1/admin/jobs/999999/status", json={"is_active": False}, headers=_headers(admin)).status_code == 404
    # Deactivate
    r1 = client.patch(f"/api/v1/admin/jobs/{job.id}/status", json={"is_active": False}, headers=_headers(admin))
    assert r1.status_code == 200
    assert r1.json()["is_active"] is False
    assert r1.json()["status"] == "closed"
    # Reactivate
    r2 = client.patch(f"/api/v1/admin/jobs/{job.id}/status", json={"is_active": True}, headers=_headers(admin))
    assert r2.status_code == 200
    assert r2.json()["is_active"] is True
    assert r2.json()["status"] == "active"


def test_ep32_delete_job_unlinks_raw_rows(test_client, test_db):
    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)
    job = JobListing(
        title="Temporary Role",
        company="Temp Co",
        location="Phnom Penh",
        description="Role to delete.",
        source="CamHR",
        source_url="https://www.camhr.com/a/job/adm-32",
        dedup_hash="adm-32-hash",
        is_active=True,
    )
    test_db.add(job)
    test_db.flush()
    raw = RawScrapedJob(
        source_platform="camhr",
        source_name="CamHR",
        external_id="adm-32-raw",
        source_url="https://www.camhr.com/a/job/adm-32",
        raw_text="Temporary Role",
        raw_payload={},
        content_hash="adm-32-raw-hash",
        processing_status="processed",
        processed_job_id=job.id,
    )
    test_db.add(raw)
    test_db.commit()

    assert client.delete(f"/api/v1/admin/jobs/{job.id}", headers=_headers(cand)).status_code == 403
    assert client.delete("/api/v1/admin/jobs/999999", headers=_headers(admin)).status_code == 404

    res = client.delete(f"/api/v1/admin/jobs/{job.id}", headers=_headers(admin))
    assert res.status_code == 200
    assert res.json()["deleted"] is True

    test_db.refresh(raw)
    assert raw.processed_job_id is None
    assert test_db.query(JobListing).filter(JobListing.id == job.id).first() is None


def test_ep33_list_admin_users_without_password_hash(test_client, test_db):
    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)
    assert client.get("/api/v1/admin/users", headers=_headers(cand)).status_code == 403

    res = client.get("/api/v1/admin/users", headers=_headers(admin))
    assert res.status_code == 200
    body = res.json()
    assert body["total"] == 2
    assert body["candidates"] == 1
    assert body["admins"] == 1
    assert "password_hash" not in res.text
    assert "secret_hash" not in res.text

    dara = next(u for u in body["items"] if u["email"] == "cand_mgmt@example.com")
    assert dara["full_name"] == "Dara Test"
    assert dara["skills"] == ["Flutter"]


def test_ep34_create_admin_skill_and_reject_duplicate(test_client, test_db):
    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)
    assert client.post("/api/v1/admin/skills", json={"name": "FastAPI", "category": "Backend"}, headers=_headers(cand)).status_code == 403

    r1 = client.post("/api/v1/admin/skills", json={"name": "FastAPI", "category": "Backend"}, headers=_headers(admin))
    assert r1.status_code == 201
    assert r1.json()["name"] == "FastAPI"
    assert r1.json()["category"] == "Backend"

    # Case-insensitive duplicate rejected
    r2 = client.post("/api/v1/admin/skills", json={"name": "fastapi", "category": "Backend"}, headers=_headers(admin))
    assert r2.status_code == 409

    # EP-37 DELETE skill: candidate forbidden, admin succeeds, second delete returns 404
    skill_id = r1.json()["id"]
    assert client.delete(f"/api/v1/admin/skills/{skill_id}", headers=_headers(cand)).status_code == 403
    r_del = client.delete(f"/api/v1/admin/skills/{skill_id}", headers=_headers(admin))
    assert r_del.status_code == 200
    assert r_del.json()["deleted"] is True
    assert client.delete(f"/api/v1/admin/skills/{skill_id}", headers=_headers(admin)).status_code == 404


def test_admin_chat_returns_real_live_pipeline_counts(test_client, test_db):
    client = test_client
    admin, _, job = _seed_admin_and_candidate(test_db)
    resp = client.post(
        "/api/v1/chat",
        json={"message": "can u count the job that scrap today ??", "model": "local-fallback", "history": []},
        headers=_headers(admin),
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["model"] == "local-live-stats"
    assert "no skills added yet" not in body["reply"].lower()
    assert "Scraped today" in body["reply"]
    assert "Total active jobs in database" in body["reply"]


def test_ep35_ep36_auto_scraper_schedule(test_client, test_db, tmp_path, monkeypatch):
    from app.services.auto_scraper_scheduler import auto_scraper_scheduler

    monkeypatch.setattr(auto_scraper_scheduler, "_state_file", tmp_path / "schedule.json")
    auto_scraper_scheduler.update_schedule(
        enabled=False,
        interval_minutes=120,
        selected_sources=["telegram", "bongthom"],
        process_immediately=True,
    )

    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)

    # Candidate is forbidden from reading or mutating schedule
    assert client.get("/api/v1/admin/scraper-schedule", headers=_headers(cand)).status_code == 403
    assert client.put("/api/v1/admin/scraper-schedule", json={"enabled": True}, headers=_headers(cand)).status_code == 403

    # EP-35 GET returns current schedule
    r_get = client.get("/api/v1/admin/scraper-schedule", headers=_headers(admin))
    assert r_get.status_code == 200
    body = r_get.json()
    assert body["enabled"] is False
    assert body["interval_minutes"] == 120
    assert body["cron_expression"] == "0 */2 * * *"
    assert body["status"] == "paused"
    assert len(body["available_sources"]) >= 6

    # EP-36 PUT updates schedule, computes cron + next_run_at, and persists
    r_put = client.put(
        "/api/v1/admin/scraper-schedule",
        json={
            "enabled": True,
            "interval_minutes": 60,
            "selected_sources": ["telegram", "bongthom", "camhr"],
            "process_immediately": True,
        },
        headers=_headers(admin),
    )
    assert r_put.status_code == 200
    updated = r_put.json()
    assert updated["enabled"] is True
    assert updated["interval_minutes"] == 60
    assert updated["cron_expression"] == "0 * * * *"
    assert updated["status"] == "scheduled"
    assert updated["next_run_at"] is not None
    assert updated["selected_sources"] == ["telegram", "bongthom", "camhr"]

    # Validation: invalid interval (<5) and empty sources rejected with 422
    assert client.put("/api/v1/admin/scraper-schedule", json={"interval_minutes": 1}, headers=_headers(admin)).status_code == 422
    assert client.put("/api/v1/admin/scraper-schedule", json={"selected_sources": []}, headers=_headers(admin)).status_code == 422

    # Custom Telegram channel & website auto-register with real logos and appear in EP-35
    tg_entry = auto_scraper_scheduler.register_custom_source("https://t.me/khmerdevjobs")
    web_entry = auto_scraper_scheduler.register_custom_source("https://careers.example.com/jobs")
    assert tg_entry["logo_url"] == "assets/telegram.svg"
    assert "google.com/s2/favicons?domain=careers.example.com" in web_entry["logo_url"]
    r_after = client.get("/api/v1/admin/scraper-schedule", headers=_headers(admin))
    assert r_after.status_code == 200
    avail_keys = {s["key"] for s in r_after.json()["available_sources"]}
    assert "@khmerdevjobs" in avail_keys
    assert "https://careers.example.com/jobs" in avail_keys
    assert "@khmerdevjobs" in r_after.json()["selected_sources"]

    # Cleanly pause & reset custom sources after test
    auto_scraper_scheduler._config["custom_sources"] = []
    auto_scraper_scheduler.update_schedule(enabled=False)
