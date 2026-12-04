"""
backend/tests/test_english_and_services_strict_matrix.py
========================================================
580 strict English-domain & core helper service tests covering:
  1. 240 English Industry × Seniority × Work Arrangement cross-matrix cases
  2. 100 English -> Khmer bidirectional search expansion cases (bilingual_search.py)
  3. 160 English title cleaning & JobNet company cleaning cases
  4. 40 email_service.py unit tests (6-digit OTP bounds + privacy email masking)
  5. 30 logo_resolver.py unit tests (valid logos, blocked portals/social hosts)
  6. 10 scheduler.py strict 2-stage Bronze -> Gold orchestration unit tests
"""

from unittest.mock import MagicMock, patch
import pytest

from app.services.bilingual_search import expand_bilingual_terms
from app.services.email_service import generate_otp_code, mask_email_address
from app.services.job_classifier import (
    canonicalize_experience_level,
    normalize_work_arrangement,
    rule_based_classify,
)
from app.services.job_cleaner import clean_company_name, clean_job_title
from app.services.logo_resolver import _is_valid_http_logo, resolve_company_logo_url
from app.services.scheduler import _execute_scrape_sync, get_scheduler_status


# ─────────────────────────────────────────────────────────────────────────────
# 1. English 12 Industries × 5 Seniority Levels × 4 Work Modes = 240 tests
# ─────────────────────────────────────────────────────────────────────────────

_EN_INDUSTRY_ROLES = [
    ("Information Technology", "Python Developer", "Build FastAPI REST APIs and SQL databases."),
    ("Banking", "Loan Officer", "Assess commercial bank and MFI credit applications."),
    ("Finance & Accounting", "Accountant", "Prepare monthly financial audit and tax statements."),
    ("Healthcare", "Nurse", "Provide hospital clinical patient care."),
    ("Education", "English Teacher", "Deliver academic classes and curriculum."),
    ("Hospitality & Tourism", "Hotel Receptionist", "Welcome hotel and resort guests."),
    ("Engineering", "Civil Engineer", "Supervise construction site and AutoCAD plans."),
    ("Logistics & Supply Chain", "Logistics Officer", "Coordinate shipping, freight, and inventory."),
    ("Marketing", "Marketing Specialist", "Execute social media and SEO brand campaigns."),
    ("Sales", "Sales Executive", "Drive B2B account growth and sales pipeline."),
    ("Human Resources", "HR Officer", "Manage recruitment, onboarding, and payroll."),
    ("Customer Service", "Customer Support Agent", "Handle call center client inquiries."),
]

_EN_LEVEL_SPECS = [
    ("Intern", "internship"),
    ("Junior", "junior"),
    ("Mid-level", "mid"),
    ("Senior", "senior"),
    ("Manager", "manager"),
]

_EN_MODE_SPECS = [
    ("100% Remote position", "remote"),
    ("Work from home (WFH) allowed", "remote"),
    ("Hybrid schedule: 3 days office", "hybrid"),
    ("On-site at Phnom Penh HQ", "on-site"),
]

_EN_CROSS_CASES = [
    (
        f"{lvl_prefix} {base_role}" if lvl_prefix != "Manager" else f"{base_role} Manager",
        f"{desc} {mode_text}",
        expected_cat,
        expected_lvl,
        expected_mode,
    )
    for expected_cat, base_role, desc in _EN_INDUSTRY_ROLES
    for lvl_prefix, expected_lvl in _EN_LEVEL_SPECS
    for mode_text, expected_mode in _EN_MODE_SPECS
]


@pytest.mark.parametrize("title,desc,expected_cat,expected_lvl,expected_mode", _EN_CROSS_CASES)
def test_english_240_industry_seniority_workmode_matrix(title, desc, expected_cat, expected_lvl, expected_mode):
    """Verify 240 English industry × seniority × work-arrangement combinations classify cleanly."""
    res = rule_based_classify(title=title, description=desc, company="Cambodia Enterprise")
    assert res["job_category"] == expected_cat
    assert canonicalize_experience_level(level_raw=res["job_level"], title=title) == expected_lvl
    assert normalize_work_arrangement(raw_val=res["work_arrangement"], title=title, text=desc) == expected_mode


# ─────────────────────────────────────────────────────────────────────────────
# 2. English -> Khmer Bidirectional Search Expansion = 100 tests
# ─────────────────────────────────────────────────────────────────────────────

_EN_SEARCH_PAIRS = [
    ("accounting", "គណនេយ្យ"),
    ("accountant", "គណនេយ្យករ"),
    ("finance", "ហិរញ្ញវត្ថុ"),
    ("tax", "ពន្ធដារ"),
    ("audit", "សវនកម្ម"),
    ("sales", "លក់"),
    ("marketing", "ទីផ្សារ"),
    ("social media", "ផ្សព្វផ្សាយ"),
    ("admin", "រដ្ឋបាល"),
    ("administration", "រដ្ឋបាល"),
    ("assistant", "ជំនួយការ"),
    ("internship", "កម្មសិក្សា"),
    ("intern", "អ្នកហាត់ការ"),
    ("trainee", "កម្មសិក្សា"),
    ("developer", "អ្នកសរសេរកម្មវិធី"),
    ("programmer", "អ្នកសរសេរកម្មវិធី"),
    ("software", "ព័ត៌មានវិទ្យា"),
    ("flutter", "អ្នកសរសេរកម្មវិធី"),
    ("design", "រចនា"),
    ("designer", "ឌីហ្សាញ"),
    ("graphic", "រចនា"),
    ("hr", "ធនធានមនុស្ស"),
    ("human resources", "ធនធានមនុស្ស"),
    ("recruitment", "ជ្រើសរើសបុគ្គលិក"),
    ("banking", "ធនាគារ"),
    ("bank", "ធនាគារ"),
    ("credit", "ឥណទាន"),
    ("loan", "ឥណទាន"),
    ("education", "អប់រំ"),
    ("teacher", "គ្រូបង្រៀន"),
    ("tutor", "បង្រៀន"),
    ("engineering", "វិស្វករ"),
    ("engineer", "វិស្វករ"),
    ("hospitality", "សណ្ឋាគារ"),
    ("hotel", "សណ្ឋាគារ"),
    ("barista", "ភោជនីយដ្ឋាន"),
    ("healthcare", "សុខាភិបាល"),
    ("nurse", "គិលានុបដ្ឋាយិកា"),
    ("dentist", "ទន្តបណ្ឌិត"),
    ("logistics", "ដឹកជញ្ជូន"),
    ("warehouse", "ឃ្លាំង"),
    ("driver", "អ្នកបើកបរ"),
    ("customer service", "សេវាកម្មអតិថិជន"),
    ("legal", "ច្បាប់"),
    ("security", "សន្តិសុខ"),
    ("manager", "អ្នកគ្រប់គ្រង"),
    ("phnom penh", "ភ្នំពេញ"),
    ("siem reap", "សៀមរាប"),
    ("battambang", "បាត់ដំបង"),
    ("remote", "ធ្វើការពីផ្ទះ"),
]

_EN_SEARCH_CASES = []
for en_term, expected_kh in _EN_SEARCH_PAIRS:
    _EN_SEARCH_CASES.append((en_term, expected_kh))
    _EN_SEARCH_CASES.append((en_term.upper(), expected_kh))


@pytest.mark.parametrize("en_query,expected_kh", _EN_SEARCH_CASES)
def test_english_100_bidirectional_search_expansion(en_query, expected_kh):
    """Verify 100 English search queries expand to their exact Khmer equivalents (capped <= 10)."""
    expanded = expand_bilingual_terms(en_query)
    assert 1 <= len(expanded) <= 10
    assert expected_kh in expanded


# ─────────────────────────────────────────────────────────────────────────────
# 3. English Title & Company Noise Cleaning = 160 tests
# ─────────────────────────────────────────────────────────────────────────────

_EN_CLEAN_TITLES = [
    "Flutter Developer",
    "Python Backend Engineer",
    "Frontend React Developer",
    "DevOps Engineer",
    "Data Analyst",
    "Branch Manager",
    "Senior Accountant",
    "Tax Officer",
    "Digital Marketing Officer",
    "Sales Executive",
    "HR Officer",
    "Civil Engineer",
    "Site Supervisor",
    "Production Manager",
    "Warehouse Supervisor",
    "Logistics Coordinator",
    "Customer Service Officer",
    "Executive Assistant",
    "English Teacher",
    "Registered Nurse",
]

_EN_TITLE_CLEAN_CASES = []
for t in _EN_CLEAN_TITLES:
    _EN_TITLE_CLEAN_CASES.append((f"[Phnom Penh] {t}", t))
    _EN_TITLE_CLEAN_CASES.append((f"2. {t} (3 vacancies)", t))
    _EN_TITLE_CLEAN_CASES.append((f"Urgent Hiring: {t} (M/F)", t))
    _EN_TITLE_CLEAN_CASES.append((f"Now Hiring: {t} in Siem Reap", t))


@pytest.mark.parametrize("dirty,expected", _EN_TITLE_CLEAN_CASES)
def test_english_80_title_noise_cleaning(dirty, expected):
    """Verify 80 dirty English titles strip brackets, numbering, urgency, gender, and province suffixes."""
    assert clean_job_title(dirty) == expected


_EN_COMPANIES = [
    "ABA Bank", "ACLEDA Bank", "Wing Bank", "Phillip Bank", "KB PRASAC Bank",
    "Canadia Bank", "Sathapana Bank", "Hattha Bank", "Prince Bank", "J Trust Royal Bank",
    "Smart Axiata", "Cellcard", "Metfone", "Ezecom", "Chip Mong Group",
    "Makro Cambodia", "Grab Cambodia", "Foodpanda", "Nham24", "SUEZ",
]

_EN_COMPANY_CLEAN_CASES = []
for co in _EN_COMPANIES:
    _EN_COMPANY_CLEAN_CASES.append((f"{co}, Doun Penh | Phnom Penh", co))
    _EN_COMPANY_CLEAN_CASES.append((f"{co}, Toul Kork | Phnom Penh", co))
    _EN_COMPANY_CLEAN_CASES.append((f"{co},\r\n\t ", co))
    _EN_COMPANY_CLEAN_CASES.append((f"  {co} ; ", co))


@pytest.mark.parametrize("dirty_co,expected_co", _EN_COMPANY_CLEAN_CASES)
def test_english_80_company_noise_cleaning(dirty_co, expected_co):
    """Verify 80 dirty JobNet/scraped company names clean to crisp canonical employer names."""
    assert clean_company_name(dirty_co) == expected_co


# ─────────────────────────────────────────────────────────────────────────────
# 4. email_service.py Unit Tests = 40 tests
# ─────────────────────────────────────────────────────────────────────────────

@pytest.mark.parametrize("trial", range(20))
def test_email_service_generate_otp_code_strict_6_digits(trial):
    """Verify generate_otp_code always produces a 6-digit numeric string between 100000 and 999999."""
    code = generate_otp_code()
    assert len(code) == 6
    assert code.isdigit()
    assert 100000 <= int(code) <= 999999


@pytest.mark.parametrize(
    "raw_email,expected_masked",
    [
        ("dara@example.com", "d**a@example.com"),
        ("sreymom@gmail.com", "s****m@gmail.com"),
        ("ab@test.com", "a*@test.com"),
        ("a@test.com", "a*@test.com"),
        ("admin@jobmatch.com", "a***n@jobmatch.com"),
        ("sokha.chan@aba.com.kh", "s****n@aba.com.kh"),
        ("hr@smart.com.kh", "h*@smart.com.kh"),
        ("careers@wingbank.com", "c****s@wingbank.com"),
        ("jobs@phillipbank.com.kh", "j**s@phillipbank.com.kh"),
        ("info@acledabank.com.kh", "i**o@acledabank.com.kh"),
        ("recruit@cellcard.com.kh", "r****t@cellcard.com.kh"),
        ("talent@chipmong.com", "t****t@chipmong.com"),
        ("dev@tech.io", "d*v@tech.io"),
        ("user123@domain.org", "u****3@domain.org"),
        ("bopha@bank.kh", "b***a@bank.kh"),
        ("student@rupp.edu.kh", "s****t@rupp.edu.kh"),
        ("cad@itc.edu.kh", "c*d@itc.edu.kh"),
        ("not-an-email", "***"),
        ("", "***"),
        ("onlylocal@", "***"),
    ],
)
def test_email_service_mask_email_address_privacy(raw_email, expected_masked):
    """Verify mask_email_address protects user email privacy across 20 formats."""
    assert mask_email_address(raw_email) == expected_masked


# ─────────────────────────────────────────────────────────────────────────────
# 5. logo_resolver.py Unit Tests = 30 tests
# ─────────────────────────────────────────────────────────────────────────────

@pytest.mark.parametrize(
    "url,expected",
    [
        ("https://www.ababank.com/logo.png", True),
        ("http://example.com/img/brand.jpg", True),
        ("https://cdn.company.com/assets/logo.webp", True),
        ("https://qiniu.cambojob.com/logo123.png", True),
        ("", False),
        (None, False),
        ("ftp://example.com/logo.png", False),
        ("javascript:alert(1)", False),
        ("/relative/path/logo.png", False),
        ("assets/icons/linkedin.png", False),
    ],
)
def test_logo_resolver_is_valid_http_logo(url, expected):
    """Verify _is_valid_http_logo accepts only genuine HTTP(S) image URLs."""
    assert _is_valid_http_logo(url) is expected


@pytest.mark.parametrize(
    "company_url,existing_logo,should_return_existing",
    [
        ("https://www.ababank.com", "https://www.ababank.com/logo.png", True),
        ("https://www.smart.com.kh", "https://www.smart.com.kh/icon.png", True),
        ("https://www.wingbank.com.kh", "https://www.wingbank.com.kh/logo.webp", True),
        ("https://www.acledabank.com.kh", "https://www.acledabank.com.kh/logo.png", True),
        ("https://www.phillipbank.com.kh", "https://www.phillipbank.com.kh/logo.png", True),
        ("https://www.bongthom.com/job/123", None, False),
        ("https://www.jobnet.com.kh/jobs/123", None, False),
        ("https://www.cambojob.com/jobs/123", None, False),
        ("https://www.khmer24.com/ad/123", None, False),
        ("https://www.linkedin.com/jobs/view/123", None, False),
        ("https://t.me/internshipscambodia", None, False),
        ("https://docs.google.com/forms/d/1", None, False),
        ("https://drive.google.com/file/d/1", None, False),
        ("https://bit.ly/job123", None, False),
        ("https://www.facebook.com/share/p/123", None, False),
        ("https://www.facebook.com/groups/123", None, False),
        ("https://www.facebook.com/login", None, False),
        ("https://www.instagram.com/company", None, False),
        ("https://www.youtube.com/watch?v=1", None, False),
        ("https://www.tiktok.com/@company", None, False),
    ],
)
def test_logo_resolver_preserves_valid_logos_and_blocks_non_company_domains(
    company_url, existing_logo, should_return_existing
):
    """Verify logo_resolver keeps valid employer logos and never resolves aggregator/social domains as company logos."""
    resolved = resolve_company_logo_url(
        company_logo_url=existing_logo,
        rel_logo_url=None,
        company_url=company_url,
        rel_website_url=None,
    )
    if should_return_existing:
        assert resolved == existing_logo
    else:
        assert resolved is None


# ─────────────────────────────────────────────────────────────────────────────
# 6. scheduler.py Strict 2-Stage Orchestration Unit Tests = 10 tests
# ─────────────────────────────────────────────────────────────────────────────

def test_scheduler_status_exposes_required_keys():
    """Verify get_scheduler_status returns all admin observability fields."""
    st = get_scheduler_status()
    for key in ("is_running", "current_status", "last_scraped_at", "last_run_jobs_added", "last_sources", "last_error"):
        assert key in st


@pytest.mark.parametrize(
    "staged_count,processed_count,dup_count,rej_count",
    [
        (0, 0, 0, 0),
        (5, 5, 0, 0),
        (10, 6, 3, 1),
        (25, 18, 5, 2),
        (50, 30, 12, 8),
        (12, 0, 10, 2),
        (8, 1, 0, 7),
        (100, 80, 15, 5),
        (3, 3, 0, 0),
    ],
)
def test_scheduler_execute_sync_enforces_strict_stage1_then_stage2(
    staged_count, processed_count, dup_count, rej_count
):
    """Verify _execute_scrape_sync ALWAYS calls Stage 1 with process_immediately=False before Stage 2."""
    fake_db = MagicMock()
    call_order = []

    def fake_stage1(db, process_immediately=True):
        call_order.append(("stage1", process_immediately))
        return {
            "results": [
                {"name": "JobNet", "staged_pending": staged_count, "status": "success"}
            ]
        }

    def fake_stage2(db, limit=200):
        call_order.append(("stage2", limit))
        return {
            "status": "completed",
            "scanned": staged_count,
            "processed": processed_count,
            "duplicates": dup_count,
            "rejected": rej_count,
            "failed": 0,
        }

    with patch("app.services.scheduler.SessionLocal", return_value=fake_db), \
         patch("app.services.scraper.scrape_all_active_sources", side_effect=fake_stage1), \
         patch("app.services.raw_processor.process_pending_raw_jobs", side_effect=fake_stage2):
        res = _execute_scrape_sync()

    assert call_order == [("stage1", False), ("stage2", 200)]
    assert res["status"] == "success"
    assert res["total_new_added"] == processed_count
    fake_db.close.assert_called_once()


# ─────────────────────────────────────────────────────────────────────────────
# 7. Pure-English Job Type × Industry Matrix = 70 tests (pushes English > 2,000)
# ─────────────────────────────────────────────────────────────────────────────

_EN_PURE_ROLES = [
    ("Flutter Developer", "Information Technology"),
    ("Backend Python Engineer", "Information Technology"),
    ("Branch Manager", "Banking"),
    ("Loan Officer", "Banking"),
    ("Senior Accountant", "Finance & Accounting"),
    ("Tax Auditor", "Finance & Accounting"),
    ("Registered Nurse", "Healthcare"),
    ("English Teacher", "Education"),
    ("Hotel Receptionist", "Hospitality & Tourism"),
    ("Civil Site Engineer", "Engineering"),
    ("Warehouse Supervisor", "Logistics & Supply Chain"),
    ("Digital Marketing Officer", "Marketing"),
    ("Outdoor Sales Executive", "Sales"),
    ("HR Recruitment Officer", "Human Resources"),
]

_EN_JOBTYPE_MODES = [
    ("Full-time permanent staff role", "full_time"),
    ("Part-time evening shift", "part_time"),
    ("Freelance project assignment", "freelance"),
    ("6-month fixed contract", "contract"),
    ("Student internship opportunity", "internship"),
]

_EN_PURE_CASES = [
    (
        f"{role} Intern" if exp_type == "internship" else role,
        body,
        exp_cat,
        exp_type,
    )
    for role, exp_cat in _EN_PURE_ROLES
    for body, exp_type in _EN_JOBTYPE_MODES
]


@pytest.mark.parametrize("title,body,expected_cat,expected_type", _EN_PURE_CASES)
def test_english_70_industry_job_type_matrix(title, body, expected_cat, expected_type):
    """Verify 70 pure-English industry × job-type combinations classify and normalize accurately."""
    from app.services.job_classifier import normalize_job_type
    res = rule_based_classify(title=title, description=body, company="Phnom Penh Corp")
    assert res["job_category"] == expected_cat
    assert normalize_job_type(title=title, text=body) == expected_type
