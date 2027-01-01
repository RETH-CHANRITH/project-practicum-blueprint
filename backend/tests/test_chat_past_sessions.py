from unittest.mock import patch

from fastapi.testclient import TestClient

from main import app


def _login_demo_candidate(client: TestClient) -> str:
    resp = client.post(
        "/api/v1/auth/login",
        json={"email": "dara@example.com", "password": "Password123!"},
    )
    assert resp.status_code == 200, resp.text
    return resp.json()["access_token"]


def test_chat_reads_past_sessions_in_grounded_prompt():
    client = TestClient(app)
    token = _login_demo_candidate(client)

    captured = {}

    def fake_generate_text(
        prompt, system_instruction, history=None, temperature=0.3, timeout=6.0
    ):
        captured["prompt"] = prompt
        captured["system_instruction"] = system_instruction
        captured["history"] = history
        return (
            "From your earlier chat about Flutter Capstone, "
            "you were targeting mobile internships in Phnom Penh."
        )

    with (
        patch("app.services.chat_service.is_gemini_configured", return_value=True),
        patch(
            "app.services.chat_service.is_openai_compatible_configured",
            return_value=False,
        ),
        patch(
            "app.services.chat_service.generate_text",
            side_effect=fake_generate_text,
        ),
    ):
        resp = client.post(
            "/api/v1/chat",
            headers={"Authorization": f"Bearer {token}"},
            json={
                "message": "What did we discuss in my previous chat?",
                "model": "gemini",
                "history": [],
                "past_sessions": [
                    {
                        "title": "Flutter Capstone Internship",
                        "updated_at": "2027-01-01",
                        "summary": (
                            "User: I am building a Flutter job app and want an internship in Phnom Penh. "
                            "| AI: Highlight Flutter, Dart, and FastAPI."
                        ),
                    }
                ],
            },
        )

    assert resp.status_code == 200, resp.text
    data = resp.json()
    assert data["source"] == "gemini"
    assert "CANDIDATE PAST CHAT HISTORY" in captured["prompt"]
    assert "Flutter Capstone Internship" in captured["prompt"]
    assert "building a Flutter job app" in captured["prompt"]


def test_chat_offline_fallback_recalls_past_sessions_bilingual():
    client = TestClient(app)
    token = _login_demo_candidate(client)

    resp = client.post(
        "/api/v1/chat",
        headers={"Authorization": f"Bearer {token}"},
        json={
            "message": "តើប្រវត្តិជជែកមុននេះយើងនិយាយអំពីអ្វី?",
            "model": "local-fallback",
            "past_sessions": [
                {
                    "title": "ABA Bank Interview Prep",
                    "updated_at": "2027-01-01",
                    "summary": (
                        "User: Help me prep for ABA Mobile Dev interview "
                        "| AI: Practice Flutter state management."
                    ),
                }
            ],
        },
    )

    assert resp.status_code == 200, resp.text
    data = resp.json()
    assert data["source"] == "fallback"
    assert "ABA Bank Interview Prep" in data["reply"]
