import pytest
from unittest.mock import patch, MagicMock
from app.services.job_classifier import (
    rule_based_classify,
    classify_job,
    normalize_work_arrangement,
    normalize_job_type,
    canonicalize_experience_level,
)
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

def test_classify_job_rules_run_first_without_external_ai():
    """Verify classify_job resolves clear roles via Tier 1 local bilingual rules without calling external AI."""
    res = classify_job(
        title="Frontend React Developer",
        description="Looking for mid-level engineer skilled in React and TypeScript."
    )
    assert res["classification_source"] == "rule"
    assert res["job_category"] == "Information Technology"
    assert res["job_subcategory"] == "Frontend Development"


def test_classify_job_with_mocked_qwen_27b_success():
    """Verify Tier 3 Qwen 27B rescues Unknown roles cleanly and infers level + work_arrangement."""
    with patch("app.services.job_classifier._minilm_classify_unknown", return_value=None), patch(
        "app.services.rag_llm_client.is_openai_compatible_configured", return_value=True
    ), patch(
        "app.services.rag_llm_client.generate_qwen_json",
        return_value={
            "job_category": "Information Technology",
            "job_subcategory": "Data Science",
            "job_level": "Mid-level",
            "work_arrangement": "Hybrid",
            "confidence": 0.93,
        },
    ):
        res = classify_job(
            title="General Staff",
            description="Build bilingual Khmer-English speech datasets and evaluate neural models in Phnom Penh.",
            company="Cambodia AI Lab",
        )
        assert res["classification_source"] == "qwen"
        assert res["job_category"] == "Information Technology"
        assert res["job_subcategory"] == "Data Science"
        assert res["job_level"] == "Mid-level"
        assert res["work_arrangement"] == "Hybrid"
        assert res["classification_confidence"] == 0.93


def test_classify_job_qwen_low_confidence_and_invalid_category_rejected():
    """Verify Qwen 27B results below confidence threshold or outside taxonomy are safely rejected."""
    with patch("app.services.job_classifier._minilm_classify_unknown", return_value=None), patch(
        "app.services.rag_llm_client.is_openai_compatible_configured", return_value=True
    ), patch(
        "app.services.gemini_client.is_gemini_configured", return_value=False
    ):
        # 1. Low confidence (< 0.65) -> ignored, falls back to safe rule result
        with patch(
            "app.services.rag_llm_client.generate_qwen_json",
            return_value={
                "job_category": "Finance & Accounting",
                "job_subcategory": "Unknown",
                "job_level": "Entry-level",
                "work_arrangement": "On-site",
                "confidence": 0.42,
            },
        ):
            low_res = classify_job(
                title="General Staff",
                description="Support daily operational coordination and special projects for our Cambodia branch.",
                company="Local Group",
            )
            assert low_res["classification_source"] == "rule"
            assert low_res["job_category"] == "Unknown"

        # 2. Hallucinated category outside JOB_CATEGORY_CRITERIA -> ignored
        with patch(
            "app.services.rag_llm_client.generate_qwen_json",
            return_value={
                "job_category": "Space Exploration",
                "job_subcategory": "Unknown",
                "job_level": "Senior",
                "confidence": 0.95,
            },
        ):
            bad_res = classify_job(
                title="General Staff",
                description="Support daily operational coordination and special projects for our Cambodia branch.",
                company="Local Group",
            )
            assert bad_res["classification_source"] == "rule"
            assert bad_res["job_category"] == "Unknown"


def test_classify_job_qwen_error_falls_back_to_gemini_then_rule():
    """Verify Qwen 27B failure triggers Gemini Tier 4 backup cleanly without crashing."""
    with patch("app.services.job_classifier._minilm_classify_unknown", return_value=None), patch(
        "app.services.rag_llm_client.is_openai_compatible_configured", return_value=True
    ), patch(
        "app.services.rag_llm_client.generate_qwen_json", return_value=None
    ), patch(
        "app.services.gemini_client.is_gemini_configured", return_value=True
    ), patch(
        "app.services.gemini_client.generate_json",
        return_value={
            "job_category": "Finance & Accounting",
            "job_subcategory": "Unknown",
            "job_level": "Entry-level",
            "work_arrangement": "On-site",
            "confidence": 0.88,
        },
    ):
        res = classify_job(
            title="General Staff",
            description="Assist with stock exchange listings, equity reporting, and investor filings in Phnom Penh.",
            company="Cambodia Securities Exchange",
        )
        assert res["classification_source"] == "gemini"
        assert res["job_category"] == "Finance & Accounting"
        assert res["job_level"] == "Entry-level"
        assert res["work_arrangement"] == "On-site"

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

    # Graceful degradation if MiniLM, Qwen, and Gemini are all unavailable
    with patch("app.services.job_classifier._get_minilm_model", return_value=None), patch(
        "app.services.rag_llm_client.is_openai_compatible_configured", return_value=False
    ), patch("app.services.gemini_client.is_gemini_configured", return_value=False):
        no_ml_res = classify_job(
            title="Human Rights Intern",
            description="Looking to gain practical experience in human rights, international development, and UN policy work.",
            company="United Nations Human Rights",
        )
        assert no_ml_res["job_category"] == "Unknown"
        assert no_ml_res["classification_source"] == "rule"


def test_classify_job_gemini_rescue_and_offline_safety():
    """Gemini Tier 4 rescues Unknown roles when Qwen is unconfigured, rejects invalid labels, and degrades cleanly offline."""
    with patch("app.services.job_classifier._minilm_classify_unknown", return_value=None), patch(
        "app.services.rag_llm_client.is_openai_compatible_configured", return_value=False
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


@pytest.mark.parametrize(
    "title,description,company,expected_category",
    [
        ("Senior Python Backend Developer", "Build FastAPI REST APIs and PostgreSQL services.", "Tech KH", "Information Technology"),
        ("Registered Nurse", "Provide hospital patient care and clinical support.", "Calmette Clinic", "Healthcare"),
        ("IELTS English Teacher", "Teach academic English classes and prepare curriculum.", "ACE Cambodia", "Education"),
        ("Branch Manager", "Lead commercial banking branch growth and loan portfolio.", "Phillip Bank", "Banking"),
        ("Senior Deposit Support Officer", "Manage retail bank deposit operations and client accounts.", "KB PRASAC Bank", "Banking"),
        ("Tax Accountant", "Prepare monthly tax filing, bookkeeping, and financial audit reports.", "KPMG Cambodia", "Finance & Accounting"),
        ("Hotel Front Desk Receptionist", "Welcome hotel guests, manage resort check-ins and F&B coordination.", "Sokha Hotel", "Hospitality & Tourism"),
        ("Civil Site Engineer", "Supervise building construction site and review AutoCAD drawings.", "Chip Mong", "Engineering"),
        ("Production Manager", "Lead factory manufacturing line output and industrial QA.", "Cambodia Factory", "Engineering"),
        ("Warehouse & Inventory Officer", "Coordinate shipping, freight logistics, and stock procurement.", "DHL Cambodia", "Logistics & Supply Chain"),
        ("Digital Marketing Executive", "Manage Facebook ads, SEO content, and brand campaigns.", "Cellcard", "Marketing"),
        ("Outdoor Sales Executive", "Drive B2B sales targets, lead generation, and client acquisitions.", "Smart Axiata", "Sales"),
        ("HR Recruitment Officer", "Manage talent acquisition, interviews, and monthly payroll.", "Wing Bank", "Human Resources"),
        ("Call Center Customer Support", "Handle customer service tickets and client care inquiries.", "Metfone", "Customer Service"),
        ("Executive Administrative Assistant", "Manage office reception, document control, and executive calendar.", "UN Office", "Administration"),
        ("អ្នកសរសេរកម្មវិធី", "អភិវឌ្ឍន៍កម្មវិធីទូរស័ព្ទ និងគេហទំព័រ", "ក្រុមហ៊ុនបច្ចេកវិទ្យា", "Information Technology"),
        ("មន្ត្រីឥណទាន", "វាយតម្លៃឥណទាន និងប្រាក់កម្ចីនៅធនាគារ", "ធនាគារកម្ពុជា", "Banking"),
        ("បុគ្គលិកលក់", "ជម្រុញការលក់ផលិតផល និងស្វែងរកអតិថិជនថ្មី", "ក្រុមហ៊ុនពាណិជ្ជកម្ម", "Sales"),
    ],
)
def test_rule_based_all_industry_categories(title, description, company, expected_category):
    """Verify high-precision title-first classification across all core English & Khmer categories."""
    res = rule_based_classify(title=title, description=description, company=company)
    assert res["job_category"] == expected_category
    assert res["classification_source"] == "rule"
    assert res["classification_confidence"] >= 0.70


@pytest.mark.parametrize(
    "title,description,expected_subcat",
    [
        ("Full Stack Web Developer", "Build React and Node.js apps.", "Full Stack Development"),
        ("Frontend React Engineer", "TypeScript, HTML, CSS UI components.", "Frontend Development"),
        ("Backend FastAPI Developer", "Python APIs, Django, and microservices.", "Backend Development"),
        ("Flutter Mobile Developer", "Android and iOS apps in Dart and Flutter.", "Mobile Development"),
        ("Senior UI/UX Designer", "Wireframing and prototyping in Figma.", "UI/UX Design"),
        ("DevOps Cloud Engineer", "Manage Docker, Kubernetes, CI/CD, and AWS.", "DevOps"),
        ("Machine Learning Data Scientist", "Train deep learning and predictive models.", "Data Science"),
        ("Data Warehouse Administration Officer", "SQL analytics, Power BI, and ETL reporting.", "Data Analysis"),
        ("Cybersecurity SOC Analyst", "Penetration testing and infosec audits.", "Cybersecurity"),
        ("IT Support Technician", "Office hardware troubleshooting and helpdesk.", "IT Support"),
        ("Network Administrator (CCNA)", "Configure Cisco routers, switches, and servers.", "Network Administration"),
    ],
)
def test_rule_based_it_subcategories(title, description, expected_subcat):
    """Verify all 11 IT subcategories are accurately resolved."""
    res = rule_based_classify(title=title, description=description, company="Cambodia Tech")
    assert res["job_category"] == "Information Technology"
    assert res["job_subcategory"] == expected_subcat


@pytest.mark.parametrize(
    "raw_val,title,text,expected",
    [
        (None, "Backend Developer", "100% remote / work from home allowed.", "remote"),
        (None, "Product Designer", "Hybrid schedule: 2 days home, 3 days office.", "hybrid"),
        (None, "Accountant", "On-site at our Phnom Penh headquarters.", "on-site"),
        (None, "Developer", "អាចធ្វើការពីផ្ទះបានពេញម៉ោង", "remote"),
        (None, "Designer", "ធ្វើការបែបចម្រុះ", "hybrid"),
        (None, "Staff", "ធ្វើការនៅការិយាល័យ", "on-site"),
    ],
)
def test_normalize_work_arrangement_bilingual(raw_val, title, text, expected):
    """Verify bilingual work arrangement detection (Remote/Hybrid/On-site)."""
    assert normalize_work_arrangement(raw_val=raw_val, title=title, text=text) == expected


@pytest.mark.parametrize(
    "title,text,expected",
    [
        ("Software Engineer", "Full-time permanent role in Phnom Penh.", "full_time"),
        ("Part-Time Barista", "Flexible part time weekend shift.", "part_time"),
        ("Freelance Graphic Designer", "Project-based freelance branding work.", "freelance"),
        ("Contract Civil Engineer", "6-month contract assignment.", "contract"),
        ("Flutter Intern", "Paid student internship program.", "internship"),
        ("Internal Audit Officer", "Conduct internal compliance checks for International Bank.", "full_time"),
    ],
)
def test_normalize_job_type_and_false_intern_guard(title, text, expected):
    """Verify snake_case job_type normalization without false 'internal'/'international' intern hits."""
    assert normalize_job_type(title=title, text=text) == expected


@pytest.mark.parametrize(
    "level_raw,title,expected",
    [
        ("Internship", "IT Intern", "internship"),
        ("Entry-level", "Fresh Graduate Accountant", "entry"),
        ("Junior", "Junior QA Tester", "junior"),
        ("Mid-level", "Mid-level Backend Developer", "mid"),
        ("Senior", "Senior Solutions Architect", "senior"),
        ("Manager", "Engineering Manager", "manager"),
        ("Director", "Director of Finance", "manager"),
        (None, "Assistant to the General Manager", "junior"),
    ],
)
def test_canonicalize_experience_level_matrix(level_raw, title, expected):
    """Verify canonical lowercase API filter tokens across all seniority levels."""
    assert canonicalize_experience_level(level_raw=level_raw, title=title) == expected

