"""
Automated tests for EP-46: Candidate Real-Time SSE Event Stream (`GET /api/v1/events/stream`).
"""

import json
import threading
import time

from app.services.realtime_events import publish_admin_event, realtime_hub


def _register_candidate(client, email: str = "sse_candidate@example.com") -> str:
    res = client.post(
        "/api/v1/auth/register",
        json={
            "email": email,
            "password": "Password123!",
            "full_name": "SSE Candidate",
        },
    )
    assert res.status_code == 201, res.text
    return res.json()["token"]


def test_candidate_sse_requires_auth(test_client):
    res = test_client.get("/api/v1/events/stream?once=true")
    assert res.status_code == 401

    bad = test_client.get(
        "/api/v1/events/stream?once=true",
        headers={"Authorization": "Bearer invalid.jwt.token"},
    )
    assert bad.status_code == 401


def test_candidate_sse_connects_with_bearer_header(test_client):
    token = _register_candidate(test_client, "sse_bearer@example.com")
    res = test_client.get(
        "/api/v1/events/stream?once=true",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert res.status_code == 200
    assert "text/event-stream" in res.headers.get("content-type", "")
    assert "event: connected" in res.text
    assert '"latest_job_id"' in res.text


def test_candidate_sse_connects_with_query_token(test_client):
    token = _register_candidate(test_client, "sse_query@example.com")
    res = test_client.get(f"/api/v1/events/stream?once=true&token={token}")
    assert res.status_code == 200
    assert "event: connected" in res.text


def test_candidate_sse_delivers_jobs_updated_and_filters_admin_topics(test_client):
    token = _register_candidate(test_client, "sse_live@example.com")
    baseline_subs = realtime_hub.subscriber_count

    def _emit_events():
        deadline = time.monotonic() + 3.0
        while realtime_hub.subscriber_count <= baseline_subs and time.monotonic() < deadline:
            time.sleep(0.02)
        # Private admin-only topic must NEVER reach candidate stream
        publish_admin_event(topic="users", action="deleted", summary="secret admin action")
        time.sleep(0.03)
        # Public jobs topic MUST reach candidate stream immediately
        publish_admin_event(topic="jobs", action="published", summary="New Flutter role added")

    t = threading.Thread(target=_emit_events, daemon=True)
    t.start()

    received_events = []
    with test_client.stream(
        "GET",
        "/api/v1/events/stream?max_events=2",
        headers={"Authorization": f"Bearer {token}"},
    ) as resp:
        assert resp.status_code == 200
        current_event = None
        for line in resp.iter_lines():
            if line.startswith("event:"):
                current_event = line.split(":", 1)[1].strip()
            elif line.startswith("data:") and current_event:
                payload = json.loads(line.split(":", 1)[1].strip())
                received_events.append((current_event, payload))
                current_event = None

    t.join(timeout=2.0)
    names = [e[0] for e in received_events]
    assert names == ["connected", "jobs_updated"]
    # Verify private admin topic was filtered out
    all_summaries = [str(e[1].get("summary", "")) for e in received_events]
    assert "secret admin action" not in all_summaries
    assert any("New Flutter role added" in s for s in all_summaries)
