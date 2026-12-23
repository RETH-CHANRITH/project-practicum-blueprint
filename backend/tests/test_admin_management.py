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


def test_ep38_edit_job_listing(test_client, test_db):
    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)
    job = JobListing(
        title="Junior Dev",
        company="Cambodia Hiring Organization",
        location="Cambodia",
        description="Initial raw description.",
        source="Jobify",
        source_url="https://jobify.works/jobs/adm-38",
        dedup_hash="adm-38-hash",
        is_active=True,
        status="active",
    )
    test_db.add(job)
    test_db.commit()
    test_db.refresh(job)

    assert client.patch(f"/api/v1/admin/jobs/{job.id}", json={"title": "Hacked"}, headers=_headers(cand)).status_code == 403

    r = client.patch(
        f"/api/v1/admin/jobs/{job.id}",
        json={
            "title": "Lead Python Engineer",
            "company": "ABA Bank",
            "location": "Phnom Penh",
            "salary_min": 1800,
            "salary_max": 2800,
            "is_negotiable": False,
            "deadline": "2027-03-15",
            "description": "Updated clean job description.",
        },
        headers=_headers(admin),
    )
    assert r.status_code == 200
    body = r.json()
    assert body["title"] == "Lead Python Engineer"
    assert body["company"] == "ABA Bank"
    assert body["salary_min"] == 1800
    assert body["salary_max"] == 2800
    assert body["description"] == "Updated clean job description."
    assert client.patch("/api/v1/admin/jobs/999999", json={"title": "Missing"}, headers=_headers(admin)).status_code == 404


def test_ep39_ep40_user_role_and_delete(test_client, test_db):
    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)

    # Candidate forbidden
    assert client.patch(f"/api/v1/admin/users/{cand.id}/role", json={"role": "admin"}, headers=_headers(cand)).status_code == 403
    assert client.delete(f"/api/v1/admin/users/{cand.id}", headers=_headers(cand)).status_code == 403

    # Self-demotion & self-deletion blocked cleanly with 400
    assert client.patch(f"/api/v1/admin/users/{admin.id}/role", json={"role": "user"}, headers=_headers(admin)).status_code == 400
    assert client.delete(f"/api/v1/admin/users/{admin.id}", headers=_headers(admin)).status_code == 400

    # Promote candidate -> admin, then demote back -> user
    r_up = client.patch(f"/api/v1/admin/users/{cand.id}/role", json={"role": "admin"}, headers=_headers(admin))
    assert r_up.status_code == 200
    assert r_up.json()["role"] == "admin"
    r_dn = client.patch(f"/api/v1/admin/users/{cand.id}/role", json={"role": "user"}, headers=_headers(admin))
    assert r_dn.status_code == 200
    assert r_dn.json()["role"] == "user"

    # Delete candidate cleanly (unlinks profile & skills)
    r_del = client.delete(f"/api/v1/admin/users/{cand.id}", headers=_headers(admin))
    assert r_del.status_code == 200
    assert r_del.json()["deleted"] is True
    assert client.delete(f"/api/v1/admin/users/{cand.id}", headers=_headers(admin)).status_code == 404


def test_ep41_retry_raw_job_and_ep42_remove_custom_source(test_client, test_db, tmp_path, monkeypatch):
    from app.services.auto_scraper_scheduler import auto_scraper_scheduler

    monkeypatch.setattr(auto_scraper_scheduler, "_state_file", tmp_path / "schedule_rm.json")
    auto_scraper_scheduler._config["custom_sources"] = []

    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)

    raw = RawScrapedJob(
        source_platform="telegram",
        source_name="@TestChan",
        external_id="retry-raw-1",
        source_url="https://t.me/TestChan/99",
        raw_text="https://www.bongthom.com/job_detail/only_link.html",
        content_hash="hash-retry-raw-1",
        processing_status="failed",
        rejection_reason="temporary_timeout",
    )
    test_db.add(raw)
    test_db.commit()
    test_db.refresh(raw)

    assert client.post(f"/api/v1/admin/raw-jobs/{raw.id}/retry", headers=_headers(cand)).status_code == 403
    r_retry = client.post(f"/api/v1/admin/raw-jobs/{raw.id}/retry", headers=_headers(admin))
    assert r_retry.status_code == 200
    assert r_retry.json()["id"] == raw.id
    assert r_retry.json()["processing_status"] in ("processed", "duplicate", "rejected", "failed")
    assert client.post("/api/v1/admin/raw-jobs/999999/retry", headers=_headers(admin)).status_code == 404

    # EP-45 batch retry (by explicit raw_ids and by status_filter)
    raw2 = RawScrapedJob(
        source_platform="telegram",
        source_name="@TestChan",
        external_id="retry-raw-2",
        source_url="https://t.me/TestChan/100",
        raw_text=(
            "Position: QA Automation Engineer\n"
            "Company: Wing Bank\n"
            "Location: Phnom Penh\n"
            "Requirements: 2+ years Python and pytest experience.\n"
            "Salary: $800 - $1200 / month, Full-time.\n"
            "Apply: hr@wingbank.com.kh"
        ),
        content_hash="hash-retry-raw-2",
        processing_status="rejected",
        rejection_reason="old_rule_reject",
    )
    test_db.add(raw2)
    test_db.commit()
    test_db.refresh(raw2)

    assert client.post(
        "/api/v1/admin/raw-jobs/retry-batch",
        json={"raw_ids": [raw.id, raw2.id]},
        headers=_headers(cand),
    ).status_code == 403
    assert client.post(
        "/api/v1/admin/raw-jobs/retry-batch",
        json={},
        headers=_headers(admin),
    ).status_code == 400

    r_batch = client.post(
        "/api/v1/admin/raw-jobs/retry-batch",
        json={"raw_ids": [raw.id, raw2.id]},
        headers=_headers(admin),
    )
    assert r_batch.status_code == 200
    body = r_batch.json()
    assert body["retried"] == 2
    assert body["processed"] >= 1
    assert len(body["results"]) == 2

    # Retry by status_filter ("rejected")
    r_filter = client.post(
        "/api/v1/admin/raw-jobs/retry-batch",
        json={"status_filter": "rejected", "limit": 50},
        headers=_headers(admin),
    )
    assert r_filter.status_code == 200
    assert r_filter.json()["retried"] >= 1

    # EP-42 remove custom source
    auto_scraper_scheduler.register_custom_source("@removemechan")
    assert client.delete("/api/v1/admin/scraper-schedule/sources?key=@removemechan", headers=_headers(cand)).status_code == 403
    r_rm = client.delete("/api/v1/admin/scraper-schedule/sources?key=@removemechan", headers=_headers(admin))
    assert r_rm.status_code == 200
    assert "@removemechan" not in {s["key"] for s in r_rm.json()["available_sources"]}
    assert client.delete("/api/v1/admin/scraper-schedule/sources?key=@removemechan", headers=_headers(admin)).status_code == 404


def test_ep43_admin_jobs_hidden_trash_and_undo_restore(test_client, test_db):
    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)
    job = JobListing(
        title="QA Lead",
        company="Wing Bank",
        location="Phnom Penh",
        description="Lead QA automation.",
        source="Jobify",
        source_url="https://jobify.works/jobs/adm-43",
        dedup_hash="adm-43-hash",
        is_active=True,
        status="active",
    )
    test_db.add(job)
    test_db.commit()
    test_db.refresh(job)

    assert client.get("/api/v1/admin/jobs", headers=_headers(cand)).status_code == 403

    # Hide -> appears in hidden_count
    assert client.patch(f"/api/v1/admin/jobs/{job.id}/status", json={"is_active": False}, headers=_headers(admin)).status_code == 200
    r_hid = client.get("/api/v1/admin/jobs?status=hidden", headers=_headers(admin))
    assert r_hid.status_code == 200
    assert r_hid.json()["hidden_count"] >= 1
    assert any(j["id"] == job.id for j in r_hid.json()["jobs"])
    # Admin detail still works for hidden jobs
    assert client.get(f"/api/v1/admin/jobs/{job.id}", headers=_headers(admin)).status_code == 200

    # Soft delete -> moves to Trash (status='expired', is_active=False, undoable!)
    r_soft = client.delete(f"/api/v1/admin/jobs/{job.id}?soft=true", headers=_headers(admin))
    assert r_soft.status_code == 200
    assert r_soft.json()["status"] == "expired"
    r_tr = client.get("/api/v1/admin/jobs?status=trash", headers=_headers(admin))
    assert r_tr.json()["trash_count"] >= 1
    assert any(j["id"] == job.id for j in r_tr.json()["jobs"])

    # Undo / Restore back to Active via EP-31
    assert client.patch(f"/api/v1/admin/jobs/{job.id}/status", json={"is_active": True}, headers=_headers(admin)).status_code == 200
    r_act = client.get("/api/v1/admin/jobs?status=active", headers=_headers(admin))
    assert any(j["id"] == job.id for j in r_act.json()["jobs"])


def test_ep44_admin_realtime_sse_and_hub_pubsub(test_client, test_db):
    import asyncio
    import threading
    from app.services.realtime_events import realtime_hub, publish_admin_event

    client = test_client
    admin, cand, _ = _seed_admin_and_candidate(test_db)

    # Auth enforcement: 401 without token, 403 for candidate
    assert client.get("/api/v1/admin/events?once=true").status_code == 401
    assert client.get("/api/v1/admin/events?once=true", headers=_headers(cand)).status_code == 403

    # Admin Bearer header returns valid SSE `connected` frame
    r_hdr = client.get("/api/v1/admin/events?once=true", headers=_headers(admin))
    assert r_hdr.status_code == 200
    assert "text/event-stream" in r_hdr.headers.get("content-type", "")
    assert "event: connected" in r_hdr.text
    assert f'"admin_id": {admin.id}' in r_hdr.text

    # Admin `?token=` query param also works cleanly
    admin_token = create_access_token(subject=str(admin.id))
    r_qs = client.get(f"/api/v1/admin/events?once=true&token={admin_token}")
    assert r_qs.status_code == 200
    assert "event: connected" in r_qs.text

    # Cross-thread publish -> async subscriber receives event in <100ms
    async def _verify_cross_thread_delivery():
        sub = realtime_hub.subscribe()
        _, q = sub
        try:
            t = threading.Thread(
                target=publish_admin_event,
                kwargs={
                    "topic": "users",
                    "action": "user_registered",
                    "summary": "New candidate registered: Dara",
                    "data": {"user_id": 99},
                },
            )
            t.start()
            evt = await asyncio.wait_for(q.get(), timeout=2.0)
            t.join(timeout=2.0)
            return evt
        finally:
            realtime_hub.unsubscribe(sub)

    delivered = asyncio.run(_verify_cross_thread_delivery())
    assert delivered["topic"] == "users"
    assert delivered["action"] == "user_registered"
    assert "Dara" in delivered["summary"]
