"""
backend/tests/test_pipeline_stress_matrix.py
============================================
1,650-case deterministic Cambodia pipeline stress & comprehensive matrix across the JobMatch Cambodia
backend pipeline:
  1. 250 bilingual 25-province location & deduplication stress cases
  2. 200 cross-source dedup_hash invariance cases (urgency/company/case)
  3. 150 multi-industry skill canonicalization & extraction cases
  4. 140 raw_staging platform enum & SHA-256 content_hash cases
  5. 160 Khmer/English USD/KHR salary stress cases
  6. 100 specific job URL key vs generic/Telegram link filtering cases
"""

import pytest

from app.services.company_resolver import generate_company_slug
from app.services.dedup_manager import (
    compute_dedup_hash,
    extract_specific_job_url_key,
    normalize_company_name,
    normalize_phone_digits,
)
from app.services.job_classifier import (
    canonicalize_experience_level,
    normalize_job_type,
    normalize_work_arrangement,
    rule_based_classify,
)
from app.services.job_cleaner import (
    clean_company_name,
    clean_job_title,
    clean_location,
    is_non_job_post,
)
from app.services.matching_engine import normalize_skill
from app.pipeline.tools.raw_hash import (
    ALLOWED_PLATFORMS,
    compute_raw_content_hash,
    normalize_source_platform,
)
from app.pipeline.tools.text_rules import _normalize_location, _parse_salary_from_text

_KH_DIGITS = str.maketrans("0123456789", "០១២៣៤៥៦៧៨៩")


# ─────────────────────────────────────────────────────────────────────────────
# 1. 25 Cambodia Provinces × 10 Scraped Formats = 250 tests
# ─────────────────────────────────────────────────────────────────────────────

_PROVINCES_25 = [
    ("Phnom Penh", "ភ្នំពេញ", "Phnom Penh, Cambodia"),
    ("Siem Reap", "សៀមរាប", "Siem Reap, Cambodia"),
    ("Battambang", "បាត់ដំបង", "Battambang, Cambodia"),
    ("Preah Sihanouk", "ព្រះសីហនុ", "Preah Sihanouk, Cambodia"),
    ("Kandal", "កណ្តាល", "Kandal, Cambodia"),
    ("Kampot", "កំពត", "Kampot, Cambodia"),
    ("Kampong Cham", "កំពង់ចាម", "Kampong Cham, Cambodia"),
    ("Kampong Speu", "កំពង់ស្ពឺ", "Kampong Speu, Cambodia"),
    ("Kampong Thom", "កំពង់ធំ", "Kampong Thom, Cambodia"),
    ("Kampong Chhnang", "កំពង់ឆ្នាំង", "Kampong Chhnang, Cambodia"),
    ("Takeo", "តាកែវ", "Takeo, Cambodia"),
    ("Prey Veng", "ព្រៃវែង", "Prey Veng, Cambodia"),
    ("Svay Rieng", "ស្វាយរៀង", "Svay Rieng, Cambodia"),
    ("Pursat", "ពោធិ៍សាត់", "Pursat, Cambodia"),
    ("Koh Kong", "កោះកុង", "Koh Kong, Cambodia"),
    ("Kratie", "ក្រចេះ", "Kratie, Cambodia"),
    ("Preah Vihear", "ព្រះវិហារ", "Preah Vihear, Cambodia"),
    ("Mondulkiri", "មណ្ឌលគិរី", "Mondulkiri, Cambodia"),
    ("Ratanakiri", "រតនគិរី", "Ratanakiri, Cambodia"),
    ("Stung Treng", "ស្ទឹងត្រែង", "Stung Treng, Cambodia"),
    ("Kep", "កែប", "Kep, Cambodia"),
    ("Pailin", "ប៉ៃលិន", "Pailin, Cambodia"),
    ("Oddar Meanchey", "ឧត្តរមានជ័យ", "Oddar Meanchey, Cambodia"),
    ("Banteay Meanchey", "បន្ទាយមានជ័យ", "Banteay Meanchey, Cambodia"),
    ("Tboung Khmum", "ត្បូងឃ្មុំ", "Tboung Khmum, Cambodia"),
]

_STRESS_LOC_CASES = []
for en, kh, expected in _PROVINCES_25:
    _STRESS_LOC_CASES.extend([
        (f"{en}", expected),
        (f"{en}, Cambodia", expected),
        (f"{en} Province", expected),
        (f"Office in {en}", expected),
        (f"Work location: {en} City", expected),
        (f"{en.upper()}, CAMBODIA", expected),
        (f"{kh}", expected),
        (f"ខេត្ត{kh}", expected),
        (f"ទីតាំងនៅ{kh}", expected),
        (f"សាខា{kh}", expected),
    ])


@pytest.mark.parametrize("raw_loc,expected", _STRESS_LOC_CASES)
def test_stress_250_province_location_formats(raw_loc, expected):
    """Verify _normalize_location + clean_location across 250 real bilingual province formats."""
    normalized = _normalize_location(raw_loc)
    assert normalized == expected
    assert clean_location(f"{normalized}, {normalized}") == expected


# ─────────────────────────────────────────────────────────────────────────────
# 2. Cross-Source Dedup Hash Invariance = 200 tests
# ─────────────────────────────────────────────────────────────────────────────

_DEDUP_TITLES = [
    "Flutter Developer",
    "Python Backend Developer",
    "Frontend React Engineer",
    "Full Stack Developer",
    "UI/UX Designer",
    "DevOps Engineer",
    "Data Analyst",
    "IT Support Officer",
    "Branch Manager",
    "Relationship Manager",
    "Senior Accountant",
    "Tax Officer",
    "Internal Auditor",
    "Digital Marketing Specialist",
    "Outdoor Sales Executive",
    "HR Officer",
    "Civil Site Engineer",
    "Warehouse Supervisor",
    "Customer Service Officer",
    "Administrative Assistant",
]

_DEDUP_COMPANIES = [
    ("ABA Bank", "ABA Bank (Cambodia) Plc."),
    ("Smart Axiata", "Smart Axiata Co., Ltd."),
    ("Wing Bank", "Wing Bank (Cambodia) Plc."),
    ("Phillip Bank", "Phillip Bank Plc."),
    ("ACLEDA Bank", "ACLEDA Bank Plc."),
]

_DEDUP_NOISE_PREFIXES = ["URGENT! ", "We Are Hiring: "]

_DEDUP_STRESS_CASES = [
    (title, comp_clean, comp_legal, prefix)
    for title in _DEDUP_TITLES
    for comp_clean, comp_legal in _DEDUP_COMPANIES
    for prefix in _DEDUP_NOISE_PREFIXES
]


@pytest.mark.parametrize("title,comp_clean,comp_legal,prefix", _DEDUP_STRESS_CASES)
def test_stress_200_dedup_hash_cross_source_invariance(title, comp_clean, comp_legal, prefix):
    """Verify Telegram noisy titles + legal suffixes hash identically to clean Web portal rows."""
    h_web = compute_dedup_hash(title, comp_clean, "Phnom Penh, Cambodia")
    h_tg = compute_dedup_hash(f"{prefix}{title}", comp_legal, "Phnom Penh, Cambodia")
    assert len(h_web) == 64
    assert h_web == h_tg


# ─────────────────────────────────────────────────────────────────────────────
# 3. Multi-Industry Skill Normalization Matrix = 150 tests
# ─────────────────────────────────────────────────────────────────────────────

_SKILL_TRIPLES = [
    ("Flutter", "flutter", "  Flutter  "),
    ("Dart", "dart", "DART"),
    ("Python", "python", "  python "),
    ("FastAPI", "fastapi", "FASTAPI"),
    ("PostgreSQL", "postgresql", "postgresql"),
    ("Docker", "docker", "  Docker "),
    ("React", "react", "REACT"),
    ("TypeScript", "typescript", "typescript"),
    ("JavaScript", "javascript", "JAVASCRIPT"),
    ("Node.js", "nodejs", "NODE.JS"),
    ("Java", "java", "  Java "),
    ("Kotlin", "kotlin", "KOTLIN"),
    ("Swift", "swift", "SWIFT"),
    ("Firebase", "firebase", "FIREBASE"),
    ("Git", "git", "GIT"),
    ("REST API", "rest api", "rest api"),
    ("Figma", "figma", "FIGMA"),
    ("AutoCAD", "autocad", "autocad"),
    ("Civil Engineering", "civil engineering", "CIVIL ENGINEERING"),
    ("Site Safety", "site safety supervision", "site safety"),
    ("Nurse", "nursing", "nurse"),
    ("Pharmacist", "pharmacy", "pharmacist"),
    ("Patient Care", "patient care", "PATIENT CARE"),
    ("Barista", "barista operations", "barista"),
    ("Chef", "culinary arts", "chef"),
    ("Cooking", "culinary arts", "cooking"),
    ("Front Desk", "hotel front desk", "front desk"),
    ("Accounting", "accounting", "គណនេយ្យ"),
    ("English Communication", "english communication", "ភាសាអង់គ្លេស"),
    ("Software Engineering", "software engineering", "សរសេរកូដ"),
    ("Digital Marketing", "digital marketing", "DIGITAL MARKETING"),
    ("SEO", "seo", "  SEO "),
    ("Auditing", "auditing", "AUDITING"),
    ("Bookkeeping", "bookkeeping", "BOOKKEEPING"),
    ("Payroll", "payroll management", "PAYROLL"),
    ("Recruitment", "recruitment", "RECRUITMENT"),
    ("Customer Service", "customer service", "CUSTOMER SERVICE"),
    ("B2B Sales", "b2b sales", "B2B SALES"),
    ("Supply Chain", "supply chain", "SUPPLY CHAIN"),
    ("Inventory Management", "inventory management", "INVENTORY MANAGEMENT"),
    ("Procurement", "procurement", "PROCUREMENT"),
    ("Taxation", "tax compliance", "TAXATION"),
    ("Credit Analysis", "credit analysis", "CREDIT ANALYSIS"),
    ("Risk Management", "risk management", "RISK MANAGEMENT"),
    ("Project Management", "project management", "PROJECT MANAGEMENT"),
    ("Excel", "microsoft excel", "EXCEL"),
    ("Power BI", "power bi", "POWER BI"),
    ("Tableau", "tableau", "TABLEAU"),
    ("Linux", "linux", "LINUX"),
    ("Cybersecurity", "cybersecurity", "CYBERSECURITY"),
]

_SKILL_CASES = []
for raw_a, expected, raw_b in _SKILL_TRIPLES:
    _SKILL_CASES.append((raw_a, expected))
    _SKILL_CASES.append((raw_b, expected))
    _SKILL_CASES.append((f" {raw_a.lower()} ", expected))


@pytest.mark.parametrize("raw_skill,expected", _SKILL_CASES)
def test_stress_150_skill_normalization(raw_skill, expected):
    """Verify 150 skill strings (English, uppercase, padded, and Khmer aliases) canonicalize cleanly."""
    assert normalize_skill(raw_skill) == expected


# ─────────────────────────────────────────────────────────────────────────────
# 4. Raw Staging Platform Enum & Content Hash Stress = 140 tests
# ─────────────────────────────────────────────────────────────────────────────

_PLATFORM_LABELS = [
    ("telegram", "telegram"),
    ("Telegram", "telegram"),
    ("telegram_channel", "telegram"),
    ("t.me Telegram", "telegram"),
    ("bongthom", "bongthom"),
    ("BongThom.com", "bongthom"),
    ("BongThom Portal", "bongthom"),
    ("linkedin", "linkedin"),
    ("LinkedIn Cambodia", "linkedin"),
    ("linkedin_jobs", "linkedin"),
    ("jobnet", "jobnet"),
    ("JobNet.com.kh", "jobnet"),
    ("khmer24", "khmer24"),
    ("Khmer24 Jobs", "khmer24"),
    ("cambojob", "cambojob"),
    ("CamboJob.com", "cambojob"),
    ("web", "web"),
    ("website", "web"),
    ("career_portal", "web"),
    ("unknown_board", "web"),
]

_RAW_HASH_CASES = [
    (raw_label, expected_plat, idx)
    for raw_label, expected_plat in _PLATFORM_LABELS
    for idx in range(7)
]


@pytest.mark.parametrize("raw_label,expected_plat,idx", _RAW_HASH_CASES)
def test_stress_140_raw_staging_platform_and_hash(raw_label, expected_plat, idx):
    """Verify platform enum mapping and deterministic SHA-256 content_hash across 140 cases."""
    plat = normalize_source_platform(raw_label)
    assert plat == expected_plat
    assert plat in ALLOWED_PLATFORMS

    h1 = compute_raw_content_hash(raw_label, f"ext_{idx}", f"https://example.com/{idx}", f"Body text #{idx}")
    h2 = compute_raw_content_hash(expected_plat, f" ext_{idx} ", f"https://example.com/{idx}", f"  Body text #{idx}  ")
    h_other = compute_raw_content_hash(expected_plat, f"ext_{idx + 100}", f"https://example.com/{idx + 100}", f"Body text #{idx}")
    assert len(h1) == 64
    assert h1 == h2
    assert h1 != h_other


# ─────────────────────────────────────────────────────────────────────────────
# 5. Bilingual Salary Stress Matrix = 160 tests
# ─────────────────────────────────────────────────────────────────────────────

_SALARY_BRACKETS = [
    (200, 300), (250, 350), (300, 400), (300, 500), (350, 450),
    (350, 550), (400, 500), (400, 600), (450, 600), (450, 650),
    (500, 600), (500, 700), (500, 800), (550, 750), (600, 800),
    (600, 900), (650, 850), (700, 900), (700, 1000), (750, 1000),
    (800, 1000), (800, 1200), (850, 1100), (900, 1200), (900, 1400),
    (1000, 1300), (1000, 1500), (1100, 1500), (1200, 1600), (1200, 1800),
    (1300, 1800), (1400, 2000), (1500, 2000), (1500, 2500), (1600, 2200),
    (1800, 2500), (2000, 2800), (2000, 3000), (2500, 3500), (3000, 4500),
]

_SALARY_STRESS_CASES = []
for lo, hi in _SALARY_BRACKETS:
    kh_lo = f"{lo:,}".translate(_KH_DIGITS)
    kh_hi = f"{hi:,}".translate(_KH_DIGITS)
    khr_lo = lo * 4000
    khr_hi = hi * 4000
    kh_khr_lo = f"{khr_lo:,}".translate(_KH_DIGITS)
    kh_khr_hi = f"{khr_hi:,}".translate(_KH_DIGITS)

    _SALARY_STRESS_CASES.append((f"Salary: ${lo:,} - ${hi:,} / month", float(lo), float(hi), "USD", "monthly", False))
    _SALARY_STRESS_CASES.append((f"Salary: ${lo:,} / month", float(lo), float(lo), "USD", "monthly", False))
    _SALARY_STRESS_CASES.append((f"ប្រាក់ខែ {kh_lo}$ - {kh_hi}$ / ខែ (ចរចា)", float(lo), float(hi), "USD", "monthly", True))
    _SALARY_STRESS_CASES.append((f"ប្រាក់ខែ {kh_khr_lo} ដល់ {kh_khr_hi} រៀល / ខែ", float(khr_lo), float(khr_hi), "KHR", "monthly", False))


@pytest.mark.parametrize("raw_text,exp_min,exp_max,exp_curr,exp_period,exp_neg", _SALARY_STRESS_CASES)
def test_stress_160_bilingual_salary_brackets(raw_text, exp_min, exp_max, exp_curr, exp_period, exp_neg):
    """Verify 160 USD/KHR/Khmer-digit salary brackets preserve exact bounds without 1.3x inflation."""
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(raw_text)
    assert s_min == exp_min
    assert s_max == exp_max
    assert s_curr == exp_curr
    assert s_period == exp_period
    assert is_neg is exp_neg


# ─────────────────────────────────────────────────────────────────────────────
# 6. Specific Job URL Key vs Generic / Telegram Links = 100 tests
# ─────────────────────────────────────────────────────────────────────────────

_URL_KEY_CASES = []
for i in range(1, 11):
    _URL_KEY_CASES.append((f"https://www.bongthom.com/job/software-engineer-{i}", True))
    _URL_KEY_CASES.append((f"https://www.jobnet.com.kh/jobs/detail/backend-dev-{i}", True))
    _URL_KEY_CASES.append((f"https://www.cambojob.com/jobs/jobs-show-{20000 + i}-.htm", True))
    _URL_KEY_CASES.append((f"https://www.linkedin.com/jobs/view/{4000000000 + i}/?trk=public", True))
    _URL_KEY_CASES.append((f"https://www.khmer24.com/careers/accountant-position-{i}", True))
    # Non-specific / Telegram / Maps / bare-host links must return None
    _URL_KEY_CASES.append((f"https://t.me/internshipscambodia/{1000 + i}", False))
    _URL_KEY_CASES.append((f"https://maps.app.goo.gl/abc{i}", False))
    _URL_KEY_CASES.append((f"https://goo.gl/maps/xyz{i}", False))
    _URL_KEY_CASES.append((f"https://example{i}.com/", False))
    _URL_KEY_CASES.append((f"not-a-valid-url-{i}", False))


@pytest.mark.parametrize("url,expect_key", _URL_KEY_CASES)
def test_stress_100_specific_job_url_key_extraction(url, expect_key):
    """Verify extract_specific_job_url_key isolates canonical detail URLs and ignores Telegram/Maps/homepages."""
    key = extract_specific_job_url_key(url)
    if expect_key:
        assert key is not None and "/" in key
    else:
        assert key is None


# =============================================================================
# Comprehensive Cambodia Domain Matrix (merged from test_cambodia_comprehensive_matrix.py)
# =============================================================================

# ─────────────────────────────────────────────────────────────────────────────
# 1. All 25 Cambodia Provinces × 4 Bilingual Scraped Formats = 100 tests
# ─────────────────────────────────────────────────────────────────────────────

_PROVINCE_SPECS = [
    ("Phnom Penh", "Phnom Penh", "ភ្នំពេញ", "Phnom Penh, Cambodia"),
    ("Siem Reap", "Siem Reap", "សៀមរាប", "Siem Reap, Cambodia"),
    ("Battambang", "Battambang", "បាត់ដំបង", "Battambang, Cambodia"),
    ("Preah Sihanouk", "Sihanoukville", "ព្រះសីហនុ", "Preah Sihanouk, Cambodia"),
    ("Kandal", "Kandal", "កណ្តាល", "Kandal, Cambodia"),
    ("Kampot", "Kampot", "កំពត", "Kampot, Cambodia"),
    ("Kampong Cham", "Kampong Cham", "កំពង់ចាម", "Kampong Cham, Cambodia"),
    ("Kampong Speu", "Kampong Speu", "កំពង់ស្ពឺ", "Kampong Speu, Cambodia"),
    ("Kampong Thom", "Kampong Thom", "កំពង់ធំ", "Kampong Thom, Cambodia"),
    ("Kampong Chhnang", "Kampong Chhnang", "កំពង់ឆ្នាំង", "Kampong Chhnang, Cambodia"),
    ("Takeo", "Takeo", "តាកែវ", "Takeo, Cambodia"),
    ("Prey Veng", "Prey Veng", "ព្រៃវែង", "Prey Veng, Cambodia"),
    ("Svay Rieng", "Svay Rieng", "ស្វាយរៀង", "Svay Rieng, Cambodia"),
    ("Pursat", "Pursat", "ពោធិ៍សាត់", "Pursat, Cambodia"),
    ("Koh Kong", "Koh Kong", "កោះកុង", "Koh Kong, Cambodia"),
    ("Kratie", "Kratie", "ក្រចេះ", "Kratie, Cambodia"),
    ("Preah Vihear", "Preah Vihear", "ព្រះវិហារ", "Preah Vihear, Cambodia"),
    ("Mondulkiri", "Mondulkiri", "មណ្ឌលគិរី", "Mondulkiri, Cambodia"),
    ("Ratanakiri", "Ratanakiri", "រតនគិរី", "Ratanakiri, Cambodia"),
    ("Stung Treng", "Stung Treng", "ស្ទឹងត្រែង", "Stung Treng, Cambodia"),
    ("Kep", "Kep", "កែប", "Kep, Cambodia"),
    ("Pailin", "Pailin", "ប៉ៃលិន", "Pailin, Cambodia"),
    ("Oddar Meanchey", "Oddar Meanchey", "ឧត្តរមានជ័យ", "Oddar Meanchey, Cambodia"),
    ("Banteay Meanchey", "Banteay Meanchey", "បន្ទាយមានជ័យ", "Banteay Meanchey, Cambodia"),
    ("Tboung Khmum", "Tboung Khmum", "ត្បូងឃ្មុំ", "Tboung Khmum, Cambodia"),
]

_PROVINCE_CASES = []
for en_plain, en_alias, kh_plain, expected_loc in _PROVINCE_SPECS:
    _PROVINCE_CASES.append((en_plain, expected_loc))
    _PROVINCE_CASES.append((f"Branch office in {en_alias}, Cambodia", expected_loc))
    _PROVINCE_CASES.append((kh_plain, expected_loc))
    _PROVINCE_CASES.append((f"ទីតាំងនៅខេត្ត{kh_plain}", expected_loc))


@pytest.mark.parametrize("raw_location,expected", _PROVINCE_CASES)
def test_matrix_25_cambodia_provinces_bilingual(raw_location, expected):
    """Verify all 25 Cambodian provinces normalize accurately across 4 bilingual scraped patterns."""
    assert _normalize_location(raw_location) == expected


# ─────────────────────────────────────────────────────────────────────────────
# 2. 13 Core Industries × 10 Real Cambodia Roles = 130 tests
# ─────────────────────────────────────────────────────────────────────────────

_INDUSTRY_ROLE_CASES = [
    # Information Technology (10)
    ("Flutter Mobile Developer", "Dart, Flutter, REST API", "Information Technology"),
    ("Python Backend Engineer", "FastAPI, PostgreSQL, Docker", "Information Technology"),
    ("Frontend React Developer", "React, TypeScript, CSS", "Information Technology"),
    ("Full Stack Web Developer", "Node.js, Vue, SQL", "Information Technology"),
    ("UI/UX Designer", "Figma, wireframing, product design", "Information Technology"),
    ("DevOps Cloud Engineer", "AWS, Kubernetes, CI/CD", "Information Technology"),
    ("Data Warehouse Administration Officer", "SQL, ETL, database performance", "Information Technology"),
    ("Cybersecurity Analyst", "SOC, penetration testing, infosec", "Information Technology"),
    ("IT Support Specialist", "Helpdesk, hardware troubleshooting", "Information Technology"),
    ("អ្នកសរសេរកម្មវិធី", "អភិវឌ្ឍន៍កម្មវិធីគេហទំព័រ និងទូរស័ព្ទ", "Information Technology"),
    # Banking (10)
    ("Branch Manager", "Manage retail bank branch operations", "Banking"),
    ("Relationship Manager", "Corporate banking client portfolio", "Banking"),
    ("Senior Deposit Support Officer", "Retail bank deposit support", "Banking"),
    ("Bank Teller", "Cash handling and branch teller counter", "Banking"),
    ("Loan Officer", "Assess MFI and SME loan applications", "Banking"),
    ("Credit Risk Analyst", "Evaluate credit applications and risk", "Banking"),
    ("Credit Officer", "Microfinance credit disbursement", "Banking"),
    ("Microfinance Field Officer", "MFI branch customer outreach", "Banking"),
    ("មន្ត្រីឥណទាន", "វាយតម្លៃឥណទានធនាគារ", "Banking"),
    ("បុគ្គលិកបេឡាធនាគារ", "បម្រើការនៅធនាគារពាណិជ្ជ", "Banking"),
    # Finance & Accounting (10)
    ("Senior Accountant", "Monthly financial statements and GL", "Finance & Accounting"),
    ("Junior Accountant", "Bookkeeping and voucher entry", "Finance & Accounting"),
    ("Tax Officer", "Monthly tax declaration and GDT compliance", "Finance & Accounting"),
    ("Internal Auditor", "Financial audit and internal control", "Finance & Accounting"),
    ("Finance Manager", "Budgeting, cashflow, and financial analysis", "Finance & Accounting"),
    ("Bookkeeper", "Daily ledger reconciliation and invoices", "Finance & Accounting"),
    ("Audit Associate", "External financial statement auditing", "Finance & Accounting"),
    ("Financial Controller", "Corporate accounting and tax reporting", "Finance & Accounting"),
    ("បុគ្គលិកគណនេយ្យ", "រៀបចំរបាយការណ៍គណនេយ្យ និងហិរញ្ញវត្ថុ", "Finance & Accounting"),
    ("មន្ត្រីពន្ធដារ", "ប្រកាសពន្ធប្រចាំខែ", "Finance & Accounting"),
    # Healthcare (10)
    ("Registered Nurse", "Hospital patient care and clinical support", "Healthcare"),
    ("General Doctor", "Medical consultation at clinic", "Healthcare"),
    ("Pharmacist", "Dispense medication at pharmacy", "Healthcare"),
    ("Dental Assistant", "Assist dentist in dental clinic", "Healthcare"),
    ("Lab Technician", "Clinical laboratory testing", "Healthcare"),
    ("Public Health Officer", "Community health program coordination", "Healthcare"),
    ("Clinic Nurse", "Outpatient medical care", "Healthcare"),
    ("Orthodontic Specialist", "Dental orthodontic treatments", "Healthcare"),
    ("គិលានុបដ្ឋាយិកា", "មើលថែអ្នកជំងឺនៅមន្ទីរពេទ្យ", "Healthcare"),
    ("ឱសថការី", "គ្រប់គ្រងឱសថស្ថាន", "Healthcare"),
    # Education (10)
    ("English Teacher", "Teach primary school students", "Education"),
    ("IELTS Instructor", "Prepare students for IELTS exam", "Education"),
    ("University Lecturer", "Deliver undergraduate lectures", "Education"),
    ("Math Tutor", "Tutor high school mathematics", "Education"),
    ("Academic Coordinator", "Curriculum planning and teacher support", "Education"),
    ("Kindergarten Teacher", "Early childhood classroom teaching", "Education"),
    ("Curriculum Developer", "Design academic training syllabus", "Education"),
    ("Chinese Language Teacher", "Teach Mandarin classes", "Education"),
    ("គ្រូបង្រៀនភាសាអង់គ្លេស", "បង្រៀនសិស្សនៅសាលាអន្តរជាតិ", "Education"),
    ("សាស្ត្រាចារ្យ", "បង្រៀនថ្នាក់បរិញ្ញាបត្រ", "Education"),
    # Hospitality & Tourism (10)
    ("Hotel Front Desk Receptionist", "Guest check-in and concierge", "Hospitality & Tourism"),
    ("Executive Chef", "Manage hotel kitchen and menu", "Hospitality & Tourism"),
    ("Senior Barista", "Prepare specialty coffee drinks", "Hospitality & Tourism"),
    ("Housekeeping Supervisor", "Supervise resort room attendants", "Hospitality & Tourism"),
    ("Restaurant Waiter", "F&B table service at hotel", "Hospitality & Tourism"),
    ("Resort Duty Manager", "Manage boutique resort operations", "Hospitality & Tourism"),
    ("Tourism Operations Officer", "Plan Cambodia tour itineraries", "Hospitality & Tourism"),
    ("Room Attendant", "Hotel housekeeping and cleanliness", "Hospitality & Tourism"),
    ("ចុងភៅ", "ធ្វើម្ហូបនៅភោជនីយដ្ឋាន និងសណ្ឋាគារ", "Hospitality & Tourism"),
    ("បុគ្គលិកសណ្ឋាគារ", "ទទួលភ្ញៀវទេសចរណ៍", "Hospitality & Tourism"),
    # Engineering (10)
    ("Civil Engineer", "Design and supervise structural works", "Engineering"),
    ("Site Engineer", "Manage daily construction site progress", "Engineering"),
    ("Electrical Engineer", "MEP electrical installation design", "Engineering"),
    ("Mechanical Engineer", "Industrial machinery maintenance", "Engineering"),
    ("Quantity Surveyor (QS Engineer)", "Cost estimation and BOQ review", "Engineering"),
    ("Architect", "Architectural drawings in AutoCAD", "Engineering"),
    ("Production Manager", "Oversee factory manufacturing line", "Engineering"),
    ("Maintenance Technician", "Repair plant equipment and generators", "Engineering"),
    ("វិស្វករសំណង់", "ត្រួតពិនិត្យការដ្ឋានសំណង់", "Engineering"),
    ("ស្ថាបត្យករ", "គូរប្លង់ស្ថាបត្យកម្ម", "Engineering"),
    # Logistics & Supply Chain (10)
    ("Logistics Coordinator", "Manage freight forwarding and customs", "Logistics & Supply Chain"),
    ("Warehouse Supervisor", "Control stock inventory and dispatch", "Logistics & Supply Chain"),
    ("Procurement Officer", "Vendor sourcing and supply chain", "Logistics & Supply Chain"),
    ("Inventory Clerk", "Daily warehouse stock counting", "Logistics & Supply Chain"),
    ("Shipping Clerk", "Import/export shipping documentation", "Logistics & Supply Chain"),
    ("Delivery Driver", "Deliver parcels across Phnom Penh", "Logistics & Supply Chain"),
    ("Supply Chain Planner", "Demand forecasting and procurement", "Logistics & Supply Chain"),
    ("Order Picker", "Pack and prepare warehouse orders", "Logistics & Supply Chain"),
    ("បុគ្គលិកឃ្លាំង", "គ្រប់គ្រងស្តុកទំនិញក្នុងឃ្លាំង", "Logistics & Supply Chain"),
    ("អ្នកដឹកជញ្ជូន", "ដឹកទំនិញជូនអតិថិជន", "Logistics & Supply Chain"),
    # Marketing (10)
    ("Digital Marketing Specialist", "Facebook, TikTok, and Google Ads", "Marketing"),
    ("Social Media Executive", "Manage brand social media pages", "Marketing"),
    ("Graphic Designer", "Design posters and social visuals", "Marketing"),
    ("Content Creator", "Create marketing videos and reels", "Marketing"),
    ("SEO Specialist", "Optimize search engine rankings", "Marketing"),
    ("Brand Executive", "Execute brand marketing campaigns", "Marketing"),
    ("Copywriter", "Write advertising and brand copy", "Marketing"),
    ("Video Editor", "Edit promotional marketing videos", "Marketing"),
    ("បុគ្គលិកទីផ្សារ", "ផ្សព្វផ្សាយផលិតផលលើប្រព័ន្ធផ្សព្វផ្សាយ", "Marketing"),
    ("អ្នករចនាក្រាហ្វិក", "រចនាផ្ទាំងផ្សព្វផ្សាយទីផ្សារ", "Marketing"),
    # Sales (10)
    ("Sales Executive", "Meet monthly B2B sales targets", "Sales"),
    ("Outdoor Sales Representative", "Visit retail shops and close deals", "Sales"),
    ("Business Development Manager", "Grow enterprise client pipeline", "Sales"),
    ("Retail Sales Associate", "Assist showroom customers and sell", "Sales"),
    ("Account Executive", "Manage key commercial sales accounts", "Sales"),
    ("Online Sales Staff", "Convert inbox leads into orders", "Sales"),
    ("Corporate Sales Officer", "Pitch B2B solutions to clients", "Sales"),
    ("Store Operations Supervisor", "Supervise retail store sales team", "Sales"),
    ("បុគ្គលិកលក់", "ជម្រុញការលក់ និងស្វែងរកអតិថិជន", "Sales"),
    ("ផ្នែកលក់ប្រចាំហាង", "លក់ផលិតផលជូនអតិថិជន", "Sales"),
    # Human Resources (10)
    ("HR Officer", "Handle recruitment and employee records", "Human Resources"),
    ("HR Manager", "Lead human resources department", "Human Resources"),
    ("Talent Acquisition Specialist", "Source and interview candidates", "Human Resources"),
    ("Payroll Officer", "Process monthly staff payroll and NSSF", "Human Resources"),
    ("Recruitment Coordinator", "Schedule candidate interviews", "Human Resources"),
    ("HR Generalist", "Manage onboarding and HR compliance", "Human Resources"),
    ("HR Assistant", "Support HR administration tasks", "Human Resources"),
    ("Senior Recruiter", "Headhunt technical and corporate talent", "Human Resources"),
    ("បុគ្គលិកធនធានមនុស្ស", "គ្រប់គ្រងធនធានមនុស្ស និងប្រាក់បៀវត្ស", "Human Resources"),
    ("មន្ត្រីជ្រើសរើសបុគ្គលិក HR Officer", "សម្ភាសន៍បេក្ខជន", "Human Resources"),
    # Customer Service (10)
    ("Customer Service Officer", "Respond to customer inquiries politely", "Customer Service"),
    ("Call Center Agent", "Handle inbound customer support calls", "Customer Service"),
    ("Customer Support Representative", "Resolve client issues via chat", "Customer Service"),
    ("Client Care Executive", "Maintain high customer satisfaction", "Customer Service"),
    ("Call Center Supervisor", "Lead customer service hotline team", "Customer Service"),
    ("Customer Service Specialist", "Handle complaints and service desk", "Customer Service"),
    ("Client Care Officer", "Assist customers with account queries", "Customer Service"),
    ("Booth Assistant", "Assist visitors at exhibition booth", "Customer Service"),
    ("បុគ្គលិកសេវាអតិថិជន", "ឆ្លើយតបសំណួរអតិថិជន", "Customer Service"),
    ("ផ្នែកបម្រើអតិថិជន", "ជួយដោះស្រាយបញ្ហាអតិថិជន", "Customer Service"),
    # Administration (10)
    ("Admin Officer", "Manage office supplies and filing", "Administration"),
    ("Administrative Assistant", "Support daily office administration", "Administration"),
    ("Receptionist", "Greet office visitors and route calls", "Administration"),
    ("Executive Assistant", "Coordinate director schedule and memos", "Administration"),
    ("Chinese Translator", "Translate contracts between Chinese and Khmer", "Administration"),
    ("English Interpreter", "Provide meeting interpretation", "Administration"),
    ("Office Clerk", "Prepare office correspondence and records", "Administration"),
    ("Personal Assistant", "Support managing director daily tasks", "Administration"),
    ("បុគ្គលិករដ្ឋបាល", "គ្រប់គ្រងឯកសារការិយាល័យ", "Administration"),
    ("អ្នកបកប្រែភាសា", "បកប្រែឯកសារផ្លូវការ", "Administration"),
]


@pytest.mark.parametrize("title,description,expected_category", _INDUSTRY_ROLE_CASES)
def test_matrix_13_industries_130_cambodia_roles(title, description, expected_category):
    """Verify 130 distinct English & Khmer Cambodia job roles classify into the exact industry."""
    res = rule_based_classify(title=title, description=description, company="Cambodia Employer")
    assert res["job_category"] == expected_category
    assert res["classification_source"] == "rule"


# ─────────────────────────────────────────────────────────────────────────────
# 3. IT Subcategories Deep Matrix = 60 tests
# ─────────────────────────────────────────────────────────────────────────────

_IT_SUBCAT_CASES = [
    # Full Stack (5)
    ("Full Stack Developer", "React and Node.js", "Full Stack Development"),
    ("Full-Stack Engineer", "Vue and Laravel", "Full Stack Development"),
    ("Senior Full Stack Web Developer", "Next.js and FastAPI", "Full Stack Development"),
    ("Junior Fullstack Developer", "Angular and Django", "Full Stack Development"),
    ("Lead Full-Stack Developer", "TypeScript and PostgreSQL", "Full Stack Development"),
    # Frontend (6)
    ("Frontend Developer", "React and TypeScript", "Frontend Development"),
    ("Front-End Engineer", "Vue.js and Tailwind CSS", "Frontend Development"),
    ("Senior React Developer", "Redux and JavaScript UI", "Frontend Development"),
    ("Vue.js Developer", "Single page web UI", "Frontend Development"),
    ("Angular Developer", "HTML, CSS, TypeScript", "Frontend Development"),
    ("JavaScript UI Developer", "Modern frontend architecture", "Frontend Development"),
    # Backend (6)
    ("Backend Developer", "FastAPI and PostgreSQL", "Backend Development"),
    ("Back-End Engineer", "Node.js microservices", "Backend Development"),
    ("Java Spring Boot Developer", "Enterprise REST APIs", "Backend Development"),
    ("Golang Backend Developer", "High-throughput services", "Backend Development"),
    ("Laravel PHP Developer", "Server-side web APIs", "Backend Development"),
    ("Django Python Developer", "Backend web services", "Backend Development"),
    # Mobile (6)
    ("Flutter Developer", "Dart cross-platform apps", "Mobile Development"),
    ("Senior Android Developer", "Kotlin and Jetpack Compose", "Mobile Development"),
    ("iOS Swift Developer", "SwiftUI mobile apps", "Mobile Development"),
    ("React Native Developer", "Cross-platform mobile apps", "Mobile Development"),
    ("Mobile Application Developer", "Android and iOS engineering", "Mobile Development"),
    ("Junior Mobile App Engineer", "Flutter and Firebase", "Mobile Development"),
    # UI/UX (5)
    ("UI/UX Designer", "Figma prototypes", "UI/UX Design"),
    ("UX/UI Designer", "User research and wireframes", "UI/UX Design"),
    ("Senior UX Designer", "Usability testing", "UI/UX Design"),
    ("UI Designer", "Design systems in Figma", "UI/UX Design"),
    ("Figma Product UI/UX Designer", "Mobile app interfaces", "UI/UX Design"),
    # DevOps (6)
    ("DevOps Engineer", "CI/CD and Docker", "DevOps"),
    ("Cloud Infrastructure Engineer", "AWS and Terraform", "DevOps"),
    ("Kubernetes Platform Engineer", "Container orchestration", "DevOps"),
    ("AWS DevOps Specialist", "Cloud automation", "DevOps"),
    ("CI/CD Release Engineer", "GitHub Actions and Docker", "DevOps"),
    ("Docker & Cloud Engineer", "Production cloud ops", "DevOps"),
    # Data Science (5)
    ("Data Scientist", "Machine learning models", "Data Science"),
    ("Machine Learning Engineer", "Deep learning pipelines", "Data Science"),
    ("Senior Data Science Specialist", "Predictive analytics", "Data Science"),
    ("Deep Learning Engineer", "Neural network training", "Data Science"),
    ("Junior Data Scientist", "Statistical modeling", "Data Science"),
    # Data Analysis (6)
    ("Data Analyst", "SQL and dashboards", "Data Analysis"),
    ("BI Analyst", "Power BI reporting", "Data Analysis"),
    ("Data Warehouse Administration Officer", "Enterprise data warehouse", "Data Analysis"),
    ("Power BI Developer", "Business intelligence reports", "Data Analysis"),
    ("Tableau Data Analyst", "Executive KPI dashboards", "Data Analysis"),
    ("Data Engineer", "ETL data pipelines", "Data Analysis"),
    # Cybersecurity (5)
    ("Cybersecurity Analyst", "Threat monitoring", "Cybersecurity"),
    ("SOC Analyst", "Security incident response", "Cybersecurity"),
    ("Penetration Testing Engineer", "Vulnerability assessments", "Cybersecurity"),
    ("InfoSec Specialist", "Security compliance audits", "Cybersecurity"),
    ("Cyber Security Officer", "Protect enterprise infrastructure", "Cybersecurity"),
    # IT Support (5)
    ("IT Support Officer", "Office technical helpdesk", "IT Support"),
    ("IT Support Technician", "Desktop and printer support", "IT Support"),
    ("Helpdesk Support Engineer", "Resolve staff IT tickets", "IT Support"),
    ("Computer Technician", "Hardware repair and setup", "IT Support"),
    ("Hardware Support Specialist", "Workstation installation", "IT Support"),
    # Network Administration (5)
    ("Network Engineer", "Cisco routing and switching", "Network Administration"),
    ("Network Administrator", "LAN/WAN office network", "Network Administration"),
    ("System Administrator", "Linux server administration", "Network Administration"),
    ("SysAdmin", "Server and network maintenance", "Network Administration"),
    ("CCNA Network Security Engineer", "Firewall and Cisco switches", "Network Administration"),
]


@pytest.mark.parametrize("title,desc,expected_subcat", _IT_SUBCAT_CASES)
def test_matrix_60_it_subcategories(title, desc, expected_subcat):
    """Verify 60 realistic IT job titles map cleanly to all 11 IT subcategories."""
    res = rule_based_classify(title=title, description=desc, company="Cambodia Tech")
    assert res["job_category"] == "Information Technology"
    assert res["job_subcategory"] == expected_subcat


# ─────────────────────────────────────────────────────────────────────────────
# 4. Title Noise & 25-Province Suffix Cleaning Matrix = 100 tests
# ─────────────────────────────────────────────────────────────────────────────

_TITLE_CLEAN_CASES = []
for idx, (en_plain, _, _, _) in enumerate(_PROVINCE_SPECS):
    base = [
        "IT Supervisor",
        "Accountant",
        "Branch Manager",
        "Production Manager",
        "Sales Executive",
    ][idx % 5]
    _TITLE_CLEAN_CASES.append((f"{base} in {en_plain}", base))
    _TITLE_CLEAN_CASES.append((f"URGENT! {base} ( Urgent) in {en_plain}", base))
    _TITLE_CLEAN_CASES.append((f"[Urgent] 1. {base} (M/F)", base))
    _TITLE_CLEAN_CASES.append((f"We are hiring: {base} (2 positions)", base))


@pytest.mark.parametrize("dirty_title,expected_clean", _TITLE_CLEAN_CASES)
def test_matrix_100_dirty_title_cleanups(dirty_title, expected_clean):
    """Verify clean_job_title strips urgency tags, numbering, gender/headcount tags, and all 25 provinces."""
    assert clean_job_title(dirty_title) == expected_clean


# ─────────────────────────────────────────────────────────────────────────────
# 5. Bilingual Salary Parsing Matrix = 80 tests
# ─────────────────────────────────────────────────────────────────────────────

_SALARY_CASES = [
    # USD monthly ranges (20)
    ("Salary: $300 - $500 / month", 300.0, 500.0, "USD", "monthly", False),
    ("Salary: $400 - $600 per month", 400.0, 600.0, "USD", "monthly", False),
    ("Salary: $500-$800/month", 500.0, 800.0, "USD", "monthly", False),
    ("Salary: $600 - $900 monthly", 600.0, 900.0, "USD", "monthly", False),
    ("Salary: $700 - $1,000 / month", 700.0, 1000.0, "USD", "monthly", False),
    ("Salary: $800 - $1,200 per month", 800.0, 1200.0, "USD", "monthly", False),
    ("Salary: $900 - $1,400/month", 900.0, 1400.0, "USD", "monthly", False),
    ("Salary: $1,000 - $1,500 / month", 1000.0, 1500.0, "USD", "monthly", False),
    ("Salary: $1,200 - $1,800 per month", 1200.0, 1800.0, "USD", "monthly", False),
    ("Salary: $1,500 - $2,200 / month", 1500.0, 2200.0, "USD", "monthly", False),
    ("Salary: $2,000 - $3,000 / month", 2000.0, 3000.0, "USD", "monthly", False),
    ("Salary: $2,500 - $3,500 per month", 2500.0, 3500.0, "USD", "monthly", False),
    ("Salary: $350 - $450 / month", 350.0, 450.0, "USD", "monthly", False),
    ("Salary: $450 - $650 / month", 450.0, 650.0, "USD", "monthly", False),
    ("Salary: $550 - $750 / month", 550.0, 750.0, "USD", "monthly", False),
    ("ប្រាក់ខែ $300 - $450 / ខែ", 300.0, 450.0, "USD", "monthly", False),
    ("ប្រាក់ខែ $500 - $700 ក្នុងមួយខែ", 500.0, 700.0, "USD", "monthly", False),
    ("ប្រាក់ខែ ៤០០$ - ៦០០$ / ខែ", 400.0, 600.0, "USD", "monthly", False),
    ("ប្រាក់ខែ ៦០០$ - ៩០០$ / ខែ", 600.0, 900.0, "USD", "monthly", False),
    ("ប្រាក់ខែ ៨០០$ - ១,២០០$ / ខែ", 800.0, 1200.0, "USD", "monthly", False),
    # Exact single USD monthly (no 1.3x inflation) (15)
    ("Salary: $250 / month", 250.0, 250.0, "USD", "monthly", False),
    ("Salary: $300 / month", 300.0, 300.0, "USD", "monthly", False),
    ("Salary: $350 per month", 350.0, 350.0, "USD", "monthly", False),
    ("Salary: $400/month", 400.0, 400.0, "USD", "monthly", False),
    ("Salary: $450 USD / month", 450.0, 450.0, "USD", "monthly", False),
    ("Salary: $500 USD per month", 500.0, 500.0, "USD", "monthly", False),
    ("Salary: $600 / month", 600.0, 600.0, "USD", "monthly", False),
    ("Salary: $750 / month", 750.0, 750.0, "USD", "monthly", False),
    ("Salary: $900 / month", 900.0, 900.0, "USD", "monthly", False),
    ("Salary: $1,000 / month", 1000.0, 1000.0, "USD", "monthly", False),
    ("Salary: $1,200 / month", 1200.0, 1200.0, "USD", "monthly", False),
    ("Salary: $1,500 / month", 1500.0, 1500.0, "USD", "monthly", False),
    ("Salary: $1,800 / month", 1800.0, 1800.0, "USD", "monthly", False),
    ("Salary: $2,000 / month", 2000.0, 2000.0, "USD", "monthly", False),
    ("ប្រាក់ខែ ៥០០$ / ខែ", 500.0, 500.0, "USD", "monthly", False),
    # KHR monthly & daily (15)
    ("ប្រាក់ខែ ៨០០,០០០ រៀល / ខែ", 800000.0, 800000.0, "KHR", "monthly", False),
    ("ប្រាក់ខែ ១,០០០,០០០ រៀល / ខែ", 1000000.0, 1000000.0, "KHR", "monthly", False),
    ("ប្រាក់ខែ ១,២០០,០០០ រៀល / ខែ", 1200000.0, 1200000.0, "KHR", "monthly", False),
    ("ប្រាក់ខែ ១,៥០០,០០០ រៀល / ខែ", 1500000.0, 1500000.0, "KHR", "monthly", False),
    ("ប្រាក់ខែ ២,០០០,០០០ រៀល / ខែ", 2000000.0, 2000000.0, "KHR", "monthly", False),
    ("ប្រាក់ខែ ១,០០០,០០០ ដល់ ១,៥០០,០០០ រៀល / ខែ", 1000000.0, 1500000.0, "KHR", "monthly", False),
    ("ប្រាក់ខែ ១,២០០,០០០ ដល់ ២,០០០,០០០ រៀល / ខែ", 1200000.0, 2000000.0, "KHR", "monthly", False),
    ("ប្រាក់ខែ ១,៥០០,០០០ ដល់ ២,៥០០,០០០ រៀល / ខែ", 1500000.0, 2500000.0, "KHR", "monthly", False),
    ("Salary: 1,000,000 KHR / month", 1000000.0, 1000000.0, "KHR", "monthly", False),
    ("Salary: 1,200,000 - 1,800,000 KHR / month", 1200000.0, 1800000.0, "KHR", "monthly", False),
    ("ប្រាក់ឈ្នួល: ៣០,០០០ រៀល / ថ្ងៃ", 30000.0, 30000.0, "KHR", "daily", False),
    ("ប្រាក់ឈ្នួល: ៤០,០០០ រៀល / ថ្ងៃ", 40000.0, 40000.0, "KHR", "daily", False),
    ("ប្រាក់ឈ្នួល: ៥០,០០០ រៀល / ថ្ងៃ", 50000.0, 50000.0, "KHR", "daily", False),
    ("ប្រាក់ឈ្នួល: ៦០,០០០ រៀល / ថ្ងៃ", 60000.0, 60000.0, "KHR", "daily", False),
    ("ប្រាក់ឈ្នួល: ៤០,០០០ - ៦០,០០០ រៀល / ថ្ងៃ", 40000.0, 60000.0, "KHR", "daily", False),
    # Hourly & Daily USD (15)
    ("Rate: $1.50 / hour", 1.5, 1.5, "USD", "hourly", False),
    ("Rate: $2.00 / hour", 2.0, 2.0, "USD", "hourly", False),
    ("Rate: $2.50 - $3.50 / hour", 2.5, 3.5, "USD", "hourly", False),
    ("Rate: $5 - $8 / hour", 5.0, 8.0, "USD", "hourly", False),
    ("Tutor pay: $10 - $15 / hour", 10.0, 15.0, "USD", "hourly", False),
    ("Tutor pay: $15 - $25 / hour", 15.0, 25.0, "USD", "hourly", False),
    ("Part-time barista: $1.50 - $2.00 / hr", 1.5, 2.0, "USD", "hourly", False),
    ("Wage: $10 / day", 10.0, 10.0, "USD", "daily", False),
    ("Wage: $12 / day", 12.0, 12.0, "USD", "daily", False),
    ("Wage: $15 / day", 15.0, 15.0, "USD", "daily", False),
    ("Wage: $20 / day", 20.0, 20.0, "USD", "daily", False),
    ("Wage: $25 / day", 25.0, 25.0, "USD", "daily", False),
    ("Wage: $10 - $15 / day", 10.0, 15.0, "USD", "daily", False),
    ("Wage: $15 - $25 / day", 15.0, 25.0, "USD", "daily", False),
    ("Wage: $20 - $30 / day", 20.0, 30.0, "USD", "daily", False),
    # Negotiable & non-salary traps (15)
    ("Salary: Negotiable", None, None, "USD", "monthly", True),
    ("ប្រាក់ខែ: ចរចា", None, None, "USD", "monthly", True),
    ("Salary: Competitive & Negotiable", None, None, "USD", "monthly", True),
    ("Salary: $500 - $800 / month (Negotiable)", 500.0, 800.0, "USD", "monthly", True),
    ("Salary: $1,000 / month (ចរចា)", 1000.0, 1000.0, "USD", "monthly", True),
    ("No salary listed, send CV to hr@company.com", None, None, "USD", "monthly", False),
    ("Annual leave 18 days and public holidays", None, None, "USD", "monthly", False),
    ("Personal learning budget of USD 2,000 per year", None, None, "USD", "monthly", False),
    ("Working hours: 8am-5pm Monday to Friday", None, None, "USD", "monthly", False),
    ("Call 012 345 678 for interview", None, None, "USD", "monthly", False),
    ("Minimum 3 years experience required", None, None, "USD", "monthly", False),
    ("Office located at Street 271, Phnom Penh", None, None, "USD", "monthly", False),
    ("Training allowance negotiable upon interview", None, None, "USD", "monthly", True),
    ("Competitive package negotiable", None, None, "USD", "monthly", True),
    ("ប្រាក់ខែសមរម្យ និងអាចចរចាបាន", None, None, "USD", "monthly", True),
]


@pytest.mark.parametrize("raw_text,exp_min,exp_max,exp_curr,exp_period,exp_neg", _SALARY_CASES)
def test_matrix_80_bilingual_salary_parsing(raw_text, exp_min, exp_max, exp_curr, exp_period, exp_neg):
    """Verify 80 bilingual salary formats across USD, KHR, Khmer digits, periods, and non-salary traps."""
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(raw_text)
    assert s_min == exp_min
    assert s_max == exp_max
    assert s_curr == exp_curr
    assert s_period == exp_period
    assert is_neg is exp_neg


# ─────────────────────────────────────────────────────────────────────────────
# 6. Cambodia Phone Normalization Matrix = 60 tests
# ─────────────────────────────────────────────────────────────────────────────

_CAMBODIA_PREFIXES = [
    "010", "011", "012", "015", "016", "017", "069", "070", "077", "078",
    "081", "085", "086", "087", "089", "092", "093", "095", "096", "099",
]
_PHONE_CASES = []
for pfx in _CAMBODIA_PREFIXES:
    tail = "234567"
    expected_digits = f"{pfx}{tail}"
    _PHONE_CASES.append((f"{pfx} 234 567", expected_digits))
    _PHONE_CASES.append((f"+855 {pfx[1:]} 234 567", expected_digits))
    _PHONE_CASES.append((f"+855 (0){pfx[1:]}-234-567", expected_digits))


@pytest.mark.parametrize("raw_phone,expected_digits", _PHONE_CASES)
def test_matrix_60_cambodia_phone_normalization(raw_phone, expected_digits):
    """Verify 20 Cambodian carrier prefixes × 3 formatting variants normalize identically."""
    assert normalize_phone_digits(raw_phone) == expected_digits


# ─────────────────────────────────────────────────────────────────────────────
# 7. 20 Major Cambodian Employers × 3 Cleaning/Slug/Norm Checks = 60 tests
# ─────────────────────────────────────────────────────────────────────────────

_EMPLOYER_SPECS = [
    ("ABA Bank", "ABA Bank (Cambodia) Plc.", "aba bank", "aba-bank"),
    ("ACLEDA Bank", "ACLEDA Bank Plc.", "acleda bank", "acleda-bank"),
    ("Wing Bank", "Wing Bank (Cambodia) Plc.", "wing bank", "wing-bank"),
    ("Phillip Bank", "Phillip Bank Plc.", "phillip bank", "phillip-bank"),
    ("KB PRASAC Bank", "KB PRASAC Bank Plc.", "kb prasac bank", "kb-prasac-bank"),
    ("Canadia Bank", "Canadia Bank Plc.", "canadia bank", "canadia-bank"),
    ("Sathapana Bank", "Sathapana Bank Plc.", "sathapana bank", "sathapana-bank"),
    ("Hattha Bank", "Hattha Bank Plc.", "hattha bank", "hattha-bank"),
    ("Prince Bank", "Prince Bank Plc.", "prince bank", "prince-bank"),
    ("J Trust Royal Bank", "J Trust Royal Bank Plc.", "j trust royal bank", "j-trust-royal-bank"),
    ("Smart Axiata", "Smart Axiata Co., Ltd.", "smart axiata", "smart-axiata"),
    ("Cellcard", "Cellcard Cambodia Ltd.", "cellcard", "cellcard"),
    ("Metfone", "Metfone Co., Ltd.", "metfone", "metfone"),
    ("Ezecom", "Ezecom Co., Ltd.", "ezecom", "ezecom"),
    ("Chip Mong Group", "Chip Mong Group Co., Ltd.", "chip mong group", "chip-mong-group"),
    ("Khmer Beverages", "Khmer Beverages Co., Ltd.", "beverages", "khmer-beverages"),
    ("Makro Cambodia", "Makro Cambodia Co., Ltd.", "makro", "makro-cambodia"),
    ("Grab Cambodia", "Grab Cambodia Ltd.", "grab", "grab-cambodia"),
    ("Foodpanda Cambodia", "Foodpanda Cambodia Co., Ltd.", "foodpanda", "foodpanda-cambodia"),
    ("Nham24", "Nham24 Co., Ltd.", "nham24", "nham24"),
]


@pytest.mark.parametrize("clean_name,legal_name,norm_name,slug", _EMPLOYER_SPECS)
def test_matrix_20_employers_jobnet_suffix_cleaning(clean_name, legal_name, norm_name, slug):
    """Verify clean_company_name strips JobNet ', District | Province' suffix for 20 Cambodian employers."""
    assert clean_company_name(f"{clean_name}, Chamkar Mon | Phnom Penh") == clean_name


@pytest.mark.parametrize("clean_name,legal_name,norm_name,slug", _EMPLOYER_SPECS)
def test_matrix_20_employers_legal_suffix_normalization(clean_name, legal_name, norm_name, slug):
    """Verify normalize_company_name strips legal suffixes consistently for 20 Cambodian employers."""
    assert normalize_company_name(legal_name) == norm_name


@pytest.mark.parametrize("clean_name,legal_name,norm_name,slug", _EMPLOYER_SPECS)
def test_matrix_20_employers_slug_generation(clean_name, legal_name, norm_name, slug):
    """Verify generate_company_slug produces clean URL slugs for 20 Cambodian employers."""
    assert generate_company_slug(clean_name) == slug


# ─────────────────────────────────────────────────────────────────────────────
# 8. Seniority, Work Arrangement, Job Type & Quality Gate Matrix = 60 tests
# ─────────────────────────────────────────────────────────────────────────────

@pytest.mark.parametrize(
    "level_raw,title,expected",
    [
        ("Internship", "Software Intern", "internship"),
        (None, "អ្នកហាត់ការ IT", "internship"),
        (None, "Accounting Trainee", "internship"),
        ("Entry-level", "Fresh Graduate Engineer", "entry"),
        ("Entry", "Entry Level Accountant", "entry"),
        ("Junior", "Junior Flutter Developer", "junior"),
        (None, "Jr. Backend Engineer", "junior"),
        (None, "Associate Consultant", "junior"),
        (None, "Assistant to General Manager", "junior"),
        ("Mid-level", "Mid-level QA Engineer", "mid"),
        ("Senior", "Senior Python Developer", "senior"),
        (None, "Sr. Data Analyst", "senior"),
        (None, "Lead DevOps Engineer", "senior"),
        ("Manager", "Branch Manager", "manager"),
        ("Director", "Finance Director", "manager"),
    ],
)
def test_matrix_15_experience_level_canonicalization(level_raw, title, expected):
    """Verify 15 seniority labels & titles map cleanly to canonical lowercase API filter tokens."""
    assert canonicalize_experience_level(level_raw=level_raw, title=title) == expected


@pytest.mark.parametrize(
    "raw_val,title,text,expected",
    [
        ("remote", "Dev", "", "remote"),
        (None, "Remote Flutter Developer", "", "remote"),
        (None, "Engineer", "Work from home 100%", "remote"),
        (None, "Designer", "WFH available", "remote"),
        (None, "Developer", "អាចធ្វើការពីផ្ទះបាន", "remote"),
        ("hybrid", "Analyst", "", "hybrid"),
        (None, "Hybrid Product Manager", "", "hybrid"),
        (None, "Accountant", "Hybrid working schedule", "hybrid"),
        (None, "Staff", "ធ្វើការបែបចម្រុះ", "hybrid"),
        ("on-site", "Teller", "", "on-site"),
        (None, "Nurse", "On-site at Phnom Penh clinic", "on-site"),
        (None, "Chef", "Office-based full-time", "on-site"),
        (None, "Teacher", "In-office campus teaching", "on-site"),
        (None, "Clerk", "ធ្វើការនៅការិយាល័យ", "on-site"),
        (None, "Driver", "Deliver across Phnom Penh", "on-site"),
    ],
)
def test_matrix_15_work_arrangement_normalization(raw_val, title, text, expected):
    """Verify 15 English & Khmer work arrangement signals normalize cleanly."""
    assert normalize_work_arrangement(raw_val=raw_val, title=title, text=text) == expected


@pytest.mark.parametrize(
    "title,text,expected",
    [
        ("Backend Engineer", "Full-time permanent role", "full_time"),
        ("Senior Accountant", "Monday to Friday 8am-5pm", "full_time"),
        ("Internal Auditor", "Internal audit for International Bank", "full_time"),
        ("International Sales Officer", "Grow export sales", "full_time"),
        ("Part-time Barista", "Weekend shifts", "part_time"),
        ("English Tutor", "Part time evening classes", "part_time"),
        ("Cashier", "ធ្វើការក្រៅម៉ោង", "part_time"),
        ("Freelance Designer", "Remote freelance branding", "freelance"),
        ("Freelance Video Editor", "Per-project basis", "freelance"),
        ("Contract Site Engineer", "12-month contract", "contract"),
        ("Temporary Clerk", "3-month temporary replacement", "contract"),
        ("Driver", "កិច្ចសន្យា ៦ ខែ", "contract"),
        ("Flutter Intern", "3-month paid internship", "internship"),
        ("Accounting Trainee", "Student trainee placement", "internship"),
        ("អ្នកហាត់ការទីផ្សារ", "កម្មសិក្សាសម្រាប់និស្សិត", "internship"),
    ],
)
def test_matrix_15_job_type_normalization(title, text, expected):
    """Verify 15 English & Khmer job types normalize accurately without false intern matches."""
    assert normalize_job_type(title=title, text=text) == expected


@pytest.mark.parametrize(
    "title,company,desc,expected_rejected",
    [
        ("Volunteer Photographer", "Youth NGO", "Unpaid event volunteer.", True),
        ("Event Volunteers Needed", "Community Org", "Join as volunteer.", True),
        ("General Staff", "Local Shop", "Apply at office.", True),
        ("Staff", "Local Shop", "Apply at office.", True),
        ("Software Engineer", "Phnom", "Broken company name.", True),
        ("Accountant", "Siem", "Broken company name.", True),
        ("HR", "Valid Corp", "Too short title.", True),
        ("IT", "Valid Corp", "Too short title.", True),
        ("Senior Flutter Developer", "ABA Bank", "Build mobile banking app in Phnom Penh.", False),
        ("Branch Manager", "Phillip Bank", "Lead retail branch growth.", False),
        ("Tax Accountant", "KPMG Cambodia", "Monthly tax and financial reporting.", False),
        ("Production Manager", "K.P Cement", "Lead manufacturing plant operations.", False),
        ("Digital Marketing Officer", "Cellcard", "Manage digital ad campaigns.", False),
        ("Registered Nurse", "Calmette Hospital", "Provide clinical patient care.", False),
        ("English Teacher", "ACE Cambodia", "Teach academic English classes.", False),
    ],
)
def test_matrix_15_stage2_quality_gate(title, company, desc, expected_rejected):
    """Verify Stage 2 quality gate blocks non-jobs/volunteers/stubs and allows real vacancies."""
    rejected, _ = is_non_job_post(title, company, desc)
    assert rejected is expected_rejected
