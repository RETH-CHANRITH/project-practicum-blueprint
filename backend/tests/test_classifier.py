import pytest
from unittest.mock import patch, MagicMock
from app.services.job_classifier import rule_based_classify, classify_job
from fastapi.testclient import TestClient
from main import app

client = TestClient(app)

def test_rule_based_classify_it_flutter():
    """Verify local classifier correctly identifies IT Flutter roles"""
    res = rule_based_classify(
        title="Junior Flutter Developer",
        description="We are seeking a junior mobile developer with Dart, Flutter and Firebase experience in Phnom Penh.",
        company="ABC Tech"
    )
    assert res["job_category"] == "Information Technology"
    assert res["job_subcategory"] == "Mobile Development"
    assert res["job_level"] == "Junior"
    assert res["classification_source"] == "rule"

def test_rule_based_classify_finance_and_remote():
    """Verify local classifier identifies Finance and Remote work arrangement"""
    res = rule_based_classify(
        title="Senior Accountant",
        description="Responsible for monthly tax reports, auditing, and financial statements. Fully remote / work from home.",
        company="Phnom Penh Holdings"
    )
    assert res["job_category"] == "Finance & Accounting"
    assert res["job_level"] == "Senior"
    assert res["work_arrangement"] == "Remote"

def test_rule_based_classify_unknown_fallback():
    """Verify unclassifiable text returns Unknown gracefully without throwing"""
    res = rule_based_classify(
        title="General Vacancy",
        description="Please contact office for details.",
        company="Local Shop"
    )
    assert res["job_category"] == "Unknown"
    assert res["job_level"] == "Unknown"

def test_classify_job_without_api_key_uses_fallback():
    """Verify classify_job runs rule-based fallback when JEV_API_KEY is unset"""
    with patch("app.services.job_classifier.JEV_API_KEY", ""):
        res = classify_job(
            title="Frontend React Developer",
            description="Looking for mid-level engineer skilled in React and TypeScript."
        )
        assert res["classification_source"] == "rule"
        assert res["job_category"] == "Information Technology"
        assert res["job_subcategory"] == "Frontend Development"

def test_classify_job_with_mocked_jev_success():
    """Verify classify_job parses Jev Choice responses with confidence >= threshold"""
    mock_response = MagicMock()
    mock_response.status_code = 200
    mock_response.json.return_value = {
        "model": "jev-latest",
        "answers": {
            "job_category": {
                "type": "choice",
                "choice": "Information Technology",
                "confidence": 0.95
            },
            "job_level": {
                "type": "choice",
                "choice": "Junior",
                "confidence": 0.90
            },
            "job_subcategory": {
                "type": "choice",
                "choice": "Mobile Development",
                "confidence": 0.88
            },
            "work_arrangement": {
                "type": "choice",
                "choice": "On-site",
                "confidence": 0.92
            }
        }
    }

    with patch("app.services.job_classifier.JEV_API_KEY", "mock-jev-key-123"):
        with patch("requests.post", return_value=mock_response):
            res = classify_job(
                title="Junior Flutter Developer",
                description="Flutter app developer needed."
            )
            assert res["classification_source"] == "jev"
            assert res["job_category"] == "Information Technology"
            assert res["job_subcategory"] == "Mobile Development"
            assert res["job_level"] == "Junior"
            assert res["classification_confidence"] >= 0.65

def test_classify_job_with_mocked_jev_low_confidence_fallback():
    """Verify low confidence results trigger rule-based fallback"""
    mock_response = MagicMock()
    mock_response.status_code = 200
    mock_response.json.return_value = {
        "model": "jev-latest",
        "answers": {
            "job_category": {
                "type": "choice",
                "choice": "Information Technology",
                "confidence": 0.30  # Low confidence
            },
            "job_level": {
                "type": "choice",
                "choice": "Unknown",
                "confidence": 0.20
            }
        }
    }

    with patch("app.services.job_classifier.JEV_API_KEY", "mock-jev-key-123"):
        with patch("requests.post", return_value=mock_response):
            res = classify_job(
                title="Junior Flutter Developer",
                description="Flutter mobile work."
            )
            # Should fall back to rule
            assert res["classification_source"] == "rule"
            assert res["job_category"] == "Information Technology"

def test_classify_job_api_error_fallback():
    """Verify network or HTTP failure falls back to rule without crashing"""
    with patch("app.services.job_classifier.JEV_API_KEY", "mock-jev-key-123"):
        with patch("requests.post", side_effect=Exception("API Connection Refused")):
            res = classify_job(
                title="Marketing Specialist",
                description="Social media campaigns and digital marketing."
            )
            assert res["classification_source"] == "rule"
            assert res["job_category"] == "Marketing"

def test_api_jobs_includes_classification_fields():
    """Verify GET /api/v1/jobs returns classification attributes"""
    res = client.get("/api/v1/jobs?limit=5")
    assert res.status_code == 200
    data = res.json()
    jobs = data["jobs"]
    assert len(jobs) > 0
    first = jobs[0]
    for key in ["job_category", "job_subcategory", "job_level", "classification_source"]:
        assert key in first


def test_rule_based_classifier_real_world_regression_guards():
    """Verify title-first precedence and immunity to Khmer 'ជ្រើសរើសបុគ្គលិក' / HR emails / logistics company names."""
    # 1. Khmer hiring header 'ជ្រើសរើសបុគ្គលិក' + 'hr@' must NOT turn an assistant chef into Human Resources
    chef = rule_based_classify(
        title="ជំនួយការចុងភៅ",
        description="ដំណឹងជ្រើសរើសបុគ្គលិក ជំនួយការចុងភៅ អ៊ីមែល hr@school.edu.kh",
        company="Cambodia Hiring Organization",
    )
    assert chef["job_category"] == "Hospitality & Tourism"

    # 2. Company name containing 'LOGISTICS' must NOT override 'UX/UI Designer'
    ux = rule_based_classify(
        title="UX/UI Designer",
        description="Monday to Saturday. Telegram: https://t.me/hrvts",
        company="VTS LOGISTICS SERVICE SOLUTIONS",
    )
    assert ux["job_category"] == "Information Technology"
    assert ux["job_subcategory"] == "UI/UX Design"

    # 3. 'Chinese Translator' at a software company must NOT become Information Technology
    trans = rule_based_classify(
        title="Chinese Translator",
        description="Translate documents cleanly between Chinese and Khmer.",
        company="VTECH Software Development",
    )
    assert trans["job_category"] == "Administration"

    # 4. Event 'Expand your network' must NOT turn Booth Assistant into IT Network Administration
    booth = rule_based_classify(
        title="Booth Assistant",
        description="Gain volunteer experience and expand your network at our forum.",
        company="VIYA Cambodia",
    )
    assert booth["job_category"] != "Information Technology"

    # 5. 'Backend' title mentioning 'mobile application' in description stays Backend Development
    backend = rule_based_classify(
        title="Senior Digital Backend Development Officer (JAVA Springboot)",
        description="Develop APIs used by frontend developers and mobile application developers.",
        company="KB PRASAC Bank",
    )
    assert backend["job_category"] == "Information Technology"
    assert backend["job_subcategory"] == "Backend Development"

    # 6. 'Salon Manager Assistant' must NOT become senior Manager level
    asst = rule_based_classify(
        title="Salon Manager Assistant",
        description="Support daily salon operations.",
        company="Local Salon",
    )
    assert asst["job_level"] != "Manager"


def test_classify_job_minilm_fallback_and_generic_guard():
    """Unseen specific roles fall back to local MiniLM, while generic placeholders stay Unknown."""
    with patch("app.services.job_classifier.JEV_API_KEY", ""):
        # Unseen specific NGO/development role (rule returns Unknown) -> MiniLM fills Administration
        ngo_res = classify_job(
            title="Human Rights Intern",
            description="Looking to gain practical experience in human rights, international development, and UN policy work.",
            company="United Nations Human Rights",
        )
        assert ngo_res["classification_source"] == "minilm"
        assert ngo_res["job_category"] == "Administration"
        assert ngo_res["classification_confidence"] >= 0.70

        # Generic placeholder without clear domain signal stays Unknown
        generic_res = classify_job(
            title="General Vacancy",
            description="Please contact office for details.",
            company="Local Shop",
        )
        assert generic_res["job_category"] == "Unknown"
        assert generic_res["classification_source"] == "rule"

        # Graceful degradation if both MiniLM and Gemini are unavailable
        with patch("app.services.job_classifier._get_minilm_model", return_value=None), patch(
            "app.services.gemini_client.is_gemini_configured", return_value=False
        ):
            no_ml_res = classify_job(
                title="Human Rights Intern",
                description="Looking to gain practical experience in human rights, international development, and UN policy work.",
                company="United Nations Human Rights",
            )
            assert no_ml_res["job_category"] == "Unknown"
            assert no_ml_res["classification_source"] == "rule"


def test_classify_job_gemini_rescue_and_offline_safety():
    """Gemini rescues Unknown roles when online, rejects invalid labels, and degrades cleanly offline."""
    with patch("app.services.job_classifier.JEV_API_KEY", ""), patch(
        "app.services.job_classifier._minilm_classify_unknown", return_value=None
    ):
        with patch("app.services.gemini_client.is_gemini_configured", return_value=True), patch(
            "app.services.gemini_client.generate_json",
            return_value={
                "job_category": "Finance & Accounting",
                "job_subcategory": "Unknown",
                "job_level": "Entry-level",
                "confidence": 0.91,
            },
        ):
            gem_res = classify_job(
                title="General Staff",
                description="Are you interested in learning more about stock market investment and securities sector at CSX?",
                company="Cambodia Securities Exchange",
            )
            assert gem_res["classification_source"] == "gemini"
            assert gem_res["job_category"] == "Finance & Accounting"
            assert gem_res["job_level"] == "Entry-level"
            assert gem_res["classification_confidence"] == 0.91

        # Hallucinated/invalid category is ignored safely
        with patch("app.services.gemini_client.is_gemini_configured", return_value=True), patch(
            "app.services.gemini_client.generate_json",
            return_value={"job_category": "NonExistentCategory", "job_level": "Senior", "confidence": 0.95},
        ):
            bad_cat = classify_job(
                title="Litigation Fellow",
                description="Support legal advocacy and research projects across Cambodia.",
                company="Legal NGO",
            )
            assert bad_cat["job_category"] == "Unknown"
            assert bad_cat["classification_source"] == "rule"

        # Offline / API failure keeps safe rule result
        with patch("app.services.gemini_client.is_gemini_configured", return_value=True), patch(
            "app.services.gemini_client.generate_json", return_value=None
        ):
            offline_res = classify_job(
                title="Litigation Fellow",
                description="Support legal advocacy and research projects across Cambodia.",
                company="Legal NGO",
            )
            assert offline_res["job_category"] == "Unknown"
            assert offline_res["classification_source"] == "rule"

