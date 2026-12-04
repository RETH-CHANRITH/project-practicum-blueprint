from unittest.mock import MagicMock, patch
import pytest
from fastapi.testclient import TestClient

from main import app
from app.services import gemini_client
from app.services.scraper import _maybe_enrich_telegram_with_gemini, _is_teaser_or_header

client = TestClient(app)


def _login_candidate() -> str:
    res = client.post(
        "/api/v1/auth/login",
        json={"email": "dara@example.com", "password": "Password123!"},
    )
    assert res.status_code == 200
    return res.json()["access_token"]


def test_gemini_client_offline_and_404_fallback():
    """gemini_client strips markdown fences, retries 404/503 once, and returns None cleanly offline."""
    resp_404 = MagicMock(status_code=404, text="deprecated")
    resp_200 = MagicMock(status_code=200)
    resp_200.json.return_value = {
        "candidates": [{"content": {"parts": [{"text": '```json\n{"title": "Accountant"}\n```'}]}}]
    }

    with patch.dict(
        "os.environ",
        {"GEMINI_API_KEY": "test-fake-key", "GEMINI_ENABLED": "true", "GEMINI_MODEL": "gemini-old"},
    ):
        with patch("app.services.gemini_client.requests.post", side_effect=[resp_404, resp_200]) as mock_post:
            parsed = gemini_client.generate_json("Extract title")
            assert parsed == {"title": "Accountant"}
            assert mock_post.call_count == 2

        with patch("app.services.gemini_client.requests.post", side_effect=OSError("Offline")):
            assert gemini_client.generate_text("Hello") is None
            assert gemini_client.generate_json("Extract") is None

        # 429 rate limit activates cooldown so background tasks skip redundant calls
        gemini_client._cooldown_until = 0.0
        resp_429 = MagicMock(status_code=429, text="rate limit")
        with patch("app.services.gemini_client.requests.post", return_value=resp_429) as mock_429:
            assert gemini_client.generate_json("First call") is None
            assert gemini_client.generate_json("Second call during cooldown") is None
            assert mock_429.call_count == 1
        gemini_client._cooldown_until = 0.0


def test_scraper_gemini_smart_rescue_and_teaser_fix():
    """Teaser lines like 'to join our team' are filtered, strong parses skip Gemini, and weak parses upgrade safely."""
    assert _is_teaser_or_header("to join our team") is True

    # 1. High-confidence parse must NOT waste Gemini calls
    with patch("app.services.gemini_client.generate_json") as mock_gen:
        t, c, loc = _maybe_enrich_telegram_with_gemini(
            raw_text="Senior Flutter Developer at Smart Axiata",
            title="Senior Flutter Developer",
            company="Smart Axiata",
            normalized_location="Phnom Penh, Cambodia",
            parse_conf=0.95,
        )
        assert (t, c, loc) == ("Senior Flutter Developer", "Smart Axiata", "Phnom Penh, Cambodia")
        mock_gen.assert_not_called()

    # 2. Weak parse calls Gemini cleanly and normalizes province
    with patch("app.services.gemini_client.is_gemini_configured", return_value=True), patch(
        "app.services.gemini_client.generate_json",
        return_value={
            "title": "Outdoor Sales",
            "company": "Vorasak Trading",
            "location": "Siem Reap",
        },
    ):
        t, c, loc = _maybe_enrich_telegram_with_gemini(
            raw_text="Hiring to join our team in Siem Reap",
            title="General Staff",
            company="Cambodia Hiring Organization",
            normalized_location="Phnom Penh, Cambodia",
            parse_conf=0.50,
        )
        assert t == "Outdoor Sales"
        assert c == "Vorasak Trading"
        assert loc == "Siem Reap, Cambodia"


def test_ep21_chat_auth_validation_online_and_offline_fallback():
    """EP-21 /api/v1/chat enforces auth, validates input, works online with Gemini, and degrades offline cleanly."""
    # 1. Unauthenticated rejected
    assert client.post("/api/v1/chat", json={"message": "Hello"}).status_code == 401

    token = _login_candidate()
    headers = {"Authorization": f"Bearer {token}"}

    # 2. Empty message -> 422
    assert client.post("/api/v1/chat", headers=headers, json={"message": ""}).status_code == 422

    # 3. Non-existent job_id -> 404
    res_404 = client.post("/api/v1/chat", headers=headers, json={"message": "Tell me about this job", "job_id": 9999999})
    assert res_404.status_code == 404
    assert res_404.json()["detail"]["error"]["code"] == "JOB_NOT_FOUND"

    # Resolve a real active job from the live database instead of assuming id=1
    jobs_res = client.get("/api/v1/jobs?limit=1")
    assert jobs_res.status_code == 200 and jobs_res.json()["jobs"], jobs_res.text
    sample_job = jobs_res.json()["jobs"][0]
    sample_job_id = sample_job["id"]
    sample_job_title = sample_job["title"]

    # 4. Online mocked Gemini grounded on profile + MiniLM matches
    with patch("app.services.chat_service.is_gemini_configured", return_value=True), patch(
        "app.services.chat_service.generate_text",
        return_value="You already have strong Flutter skills. Add Firebase to match 100%.",
    ) as mock_text:
        res_ok = client.post(
            "/api/v1/chat",
            headers=headers,
            json={"message": "What skills am I missing?", "job_id": sample_job_id},
        )
        assert res_ok.status_code == 200, res_ok.text
        data = res_ok.json()
        assert data["source"] == "gemini"
        assert data["used_job_id"] == sample_job_id
        assert "Flutter" in data["reply"]
        # Grounded prompt must include MiniLM/DB job context
        sent_prompt = mock_text.call_args.kwargs["prompt"]
        assert "CANDIDATE PROFILE" in sent_prompt
        assert sample_job_title in sent_prompt

    # 5. Offline / Gemini unavailable -> deterministic MiniLM fallback without crashing
    with patch("app.services.chat_service.is_gemini_configured", return_value=False):
        res_fb = client.post(
            "/api/v1/chat",
            headers=headers,
            json={"message": "Which jobs fit me best?", "job_id": sample_job_id},
        )
        assert res_fb.status_code == 200, res_fb.text
        fb = res_fb.json()
        assert fb["source"] == "fallback"
        assert fb["used_job_id"] == sample_job_id
        assert "JobMatch" in fb["reply"]


def test_gemini_client_disabled_when_env_flag_false_or_key_empty():
    """Verify is_gemini_configured returns False safely when disabled or key missing."""
    from app.core.config import settings
    with patch.dict("os.environ", {"GEMINI_ENABLED": "false", "GEMINI_API_KEY": "some-key"}):
        assert gemini_client.is_gemini_configured() is False
    with patch.dict("os.environ", {"GEMINI_ENABLED": "true", "GEMINI_API_KEY": ""}), \
         patch.object(settings, "GEMINI_API_KEY", ""):
        assert gemini_client.is_gemini_configured() is False


@pytest.mark.parametrize(
    "teaser_line,expected",
    [
        ("to join our team", True),
        ("We are hiring!", True),
        ("Senior Python Backend Developer", False),
        ("Branch Manager", False),
    ],
)
def test_teaser_or_header_detection_cases(teaser_line, expected):
    """Verify scraper distinguishes teaser headers from real job titles."""
    assert _is_teaser_or_header(teaser_line) is expected


@pytest.mark.parametrize(
    "prompt_msg",
    [
        "What skills should I learn to get hired faster?",
        "Which jobs in Phnom Penh match my profile?",
        "តើខ្ញុំគួររៀនជំនាញអ្វីបន្ថែមដើម្បីរកការងារ?",
        "How can I prepare for a Flutter developer interview?",
    ],
)
def test_ep21_chat_bilingual_offline_fallback_prompts(prompt_msg):
    """Verify EP-21 returns helpful bilingual responses offline via MiniLM fallback without crashing."""
    token = _login_candidate()
    headers = {"Authorization": f"Bearer {token}"}
    with patch("app.services.chat_service.is_gemini_configured", return_value=False):
        res = client.post("/api/v1/chat", headers=headers, json={"message": prompt_msg})
        assert res.status_code == 200, res.text
        body = res.json()
        assert body["source"] == "fallback"
        assert isinstance(body["reply"], str) and len(body["reply"]) > 20
