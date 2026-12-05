import pytest
from app.pipeline.tools.text_rules import _normalize_location, _parse_salary_from_text
from app.services.job_classifier import rule_based_classify
from app.services.job_cleaner import clean_job_title, clean_company_name, clean_location
from app.services.matching_engine import normalize_skill
from app.services.dedup_manager import normalize_text_for_matching, normalize_phone_digits

def test_salary_normalization_khmer_and_riel():
    """Verify Khmer numeral parsing, KHR currency detection, and period detection."""
    # 1. Riel with Khmer numerals
    raw_riel = "ប្រាក់ខែ: ១,២០០,០០០ ដល់ ២,០០០,០០០ រៀល / ក្នុងមួយខែ (ចរចា)"
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(raw_riel)
    assert s_min == 1200000.0
    assert s_max == 2000000.0
    assert s_curr == "KHR"
    assert s_period == "monthly"
    assert is_neg is True

    # 2. Hourly salary detection (including decimal rate e.g. $1.50 - $2.50 / hour)
    raw_hourly = "Barista: $1.50 - $2.50 / hour, part-time"
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(raw_hourly)
    assert s_min == 1.5
    assert s_max == 2.5
    assert s_curr == "USD"
    assert s_period == "hourly"

    raw_hourly_int = "Private English Tutor: $10 - $20 / hour"
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(raw_hourly_int)
    assert s_min == 10.0
    assert s_max == 20.0
    assert s_curr == "USD"
    assert s_period == "hourly"

    # 3. Daily salary detection
    raw_daily = "Site Construction Supervisor: $15 - $25 / day"
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(raw_daily)
    assert s_min == 15.0
    assert s_max == 25.0
    assert s_period == "daily"

    # 4. Exact Single Salary (verify NO 1.3x artificial inflation)
    raw_single = "Accountant Salary: $600 USD per month"
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(raw_single)
    assert s_min == 600.0
    assert s_max == 600.0  # Exact match, not inflated to 780!


def test_salary_and_location_regression_guards():
    """Guard against /\\nh Telegram URL hourly bug, learning budget false salary, Sr. Siem Reap bug, and international intern bug."""
    from app.services.job_classifier import normalize_job_type

    # Monthly salary must NOT turn hourly just because Telegram handles use ' / \nhttps://...' or mention leave days
    tg_salary_post = (
        "ជ្រើសរើសផ្នែកដឹកជញ្ជូន(ម៉ូតូ)\n"
        "ប្រាក់សរុប $300-$500/ខែ\n"
        "ច្បាប់ឈប់សម្រាក១៨ថ្ងៃ\n"
        "តេលេក្រាម៖ https://t.me/CE_HR_EXPRESS / \nhttps://t.me/HRCEexpress"
    )
    s_min, s_max, s_curr, s_period, _ = _parse_salary_from_text(tg_salary_post)
    assert (s_min, s_max, s_curr, s_period) == (300.0, 500.0, "USD", "monthly")

    # Non-salary learning budget must NOT become $2000/daily salary
    budget_post = (
        "Changing the world on a daily basis.\n"
        "Personal learning and development budget of USD 2,000 per year\n"
        "Annual holiday leave"
    )
    s_min, s_max, _, s_period, _ = _parse_salary_from_text(budget_post)
    assert s_min is None and s_max is None and s_period == "monthly"

    # 'Sr. Engineer' must NOT match Siem Reap abbreviation 'sr'
    assert _normalize_location("Sr. Software Engineer") == "Phnom Penh, Cambodia"
    assert _normalize_location("Office in SR, Cambodia") == "Siem Reap, Cambodia"

    # 'International' company name must NOT misclassify Admin Staff as internship
    assert normalize_job_type(title="Admin Staff", text="CETIC International Hydropower Development is hiring.") == "full_time"
    assert normalize_job_type(title="Flutter Intern", text="Open internship position.") == "internship"

    # Daily KHR wage and Khmer coeng-D spelling variant ('កណ្ដាល' vs 'កណ្តាល')
    assert _parse_salary_from_text("កម្មករសំណង់: ៤០,០០០ រៀល / ថ្ងៃ")[:4] == (40000.0, 40000.0, "KHR", "daily")
    assert _parse_salary_from_text("Pay: $15 / day (working hours: 8am-5pm)")[:4] == (15.0, 15.0, "USD", "daily")
    assert _normalize_location("ការិយាល័យនៅខេត្តកណ្ដាល") == "Kandal, Cambodia"


def test_location_normalization_25_provinces_bilingual():
    """Verify provincial mapping across Cambodia in both English and Khmer script."""
    # Major hubs
    assert _normalize_location("Office in Siem Reap, near Pub Street") == "Siem Reap, Cambodia"
    assert _normalize_location("ទីតាំងនៅខេត្តសៀមរាប") == "Siem Reap, Cambodia"
    
    assert _normalize_location("Branch in Sihanoukville port") == "Preah Sihanouk, Cambodia"
    assert _normalize_location("ធ្វើការនៅកំពង់សោម") == "Preah Sihanouk, Cambodia"
    
    assert _normalize_location("Battambang City Center") == "Battambang, Cambodia"
    assert _normalize_location("ការិយាល័យបាត់ដំបង") == "Battambang, Cambodia"

    # Previously missing provinces
    assert _normalize_location("Kampong Cham riverbank branch") == "Kampong Cham, Cambodia"
    assert _normalize_location("សាខាកំពង់ចាម") == "Kampong Cham, Cambodia"

    assert _normalize_location("Koh Kong eco resort") == "Koh Kong, Cambodia"
    assert _normalize_location("ទីតាំងនៅកោះកុង") == "Koh Kong, Cambodia"

    assert _normalize_location("Eco Lodge in Mondulkiri") == "Mondulkiri, Cambodia"
    assert _normalize_location("ខេត្តមណ្ឌលគិរី") == "Mondulkiri, Cambodia"

    assert _normalize_location("Factory in Bavet, Svay Rieng") == "Svay Rieng, Cambodia"
    assert _normalize_location("ក្រុងបាវិត ខេត្តស្វាយរៀង") == "Svay Rieng, Cambodia"

    assert _normalize_location("Casino resort in Poipet") == "Banteay Meanchey, Cambodia"
    assert _normalize_location("ក្រុងប៉ោយប៉ែត") == "Banteay Meanchey, Cambodia"


def test_khmer_and_multi_industry_classification():
    """Verify classification engine handles pure Khmer and multi-industry roles."""
    # 1. Pure Khmer Education Post
    khmer_edu = rule_based_classify(
        title="គ្រូបង្រៀនភាសាអង់គ្លេស",
        description="សាលាត្រូវការជ្រើសរើសគ្រូបង្រៀនកម្រិតបឋមសិក្សា បង្រៀនសិស្ស",
        company="សាលាអន្តរជាតិ"
    )
    assert khmer_edu["job_category"] == "Education"

    # 2. Pure Khmer Accounting Post
    khmer_acct = rule_based_classify(
        title="បុគ្គលិកគណនេយ្យ",
        description="ទទួលខុសត្រូវរៀបចំរបាយការណ៍ហិរញ្ញវត្ថុ និងគណនេយ្យប្រចាំខែ",
        company="ក្រុមហ៊ុនពាណិជ្ជកម្ម"
    )
    assert khmer_acct["job_category"] == "Finance & Accounting"

    # 3. Pure Khmer Healthcare Post
    khmer_health = rule_based_classify(
        title="គិលានុបដ្ឋាយិកា",
        description="មើលថែអ្នកជំងឺ និងជួយវេជ្ជបណ្ឌិតនៅក្នុងមន្ទីរពេទ្យ",
        company="មន្ទីរសម្រាកព្យាបាល"
    )
    assert khmer_health["job_category"] == "Healthcare"

    # 4. Pure Khmer Internship Seniority
    khmer_intern = rule_based_classify(
        title="អ្នកហាត់ការផ្នែកទីផ្សារ",
        description="ឱកាសកម្មសិក្សាសម្រាប់និស្សិតទើបបញ្ចប់ការសិក្សា",
        company="ក្រុមហ៊ុន"
    )
    assert khmer_intern["job_level"] == "Internship"
    assert khmer_intern["job_category"] == "Marketing"


def test_multi_industry_skills_normalization():
    """Verify skill canonicalization covers Healthcare, Hospitality, Construction, and Khmer."""
    # Healthcare
    assert normalize_skill("Nurse") == "nursing"
    assert normalize_skill("Pharmacist") == "pharmacy"
    assert normalize_skill("Patient Care") == "patient care"

    # Hospitality & F&B
    assert normalize_skill("Barista") == "barista operations"
    assert normalize_skill("Cooking") == "culinary arts"
    assert normalize_skill("Chef") == "culinary arts"
    assert normalize_skill("Front Desk") == "hotel front desk"

    # Construction & Engineering
    assert normalize_skill("AutoCAD") == "autocad"
    assert normalize_skill("Civil Engineering") == "civil engineering"
    assert normalize_skill("Site Safety") == "site safety supervision"

    # Khmer Skill Aliases
    assert normalize_skill("គណនេយ្យ") == "accounting"
    assert normalize_skill("ភាសាអង់គ្លេស") == "english communication"
    assert normalize_skill("សរសេរកូដ") == "software engineering"


def test_cross_industry_job_title_normalization():
    """Verify title standardization cleans abbreviations across industries and Khmer titles."""
    assert "accountant" in normalize_text_for_matching("Sr. Acct. Officer")
    assert "assistant" in normalize_text_for_matching("Exec. Asst. to Director")
    assert normalize_text_for_matching("Sr. Eng") == normalize_text_for_matching("Senior Engineer")
    assert normalize_text_for_matching("Jr. Dev") == normalize_text_for_matching("Junior Developer")
    assert "intern" in normalize_text_for_matching("អ្នកហាត់ការផ្នែកព័ត៌មានវិទ្យា")
    assert "teacher" in normalize_text_for_matching("គ្រូបង្រៀនភាសាខ្មែរ")
    assert normalize_phone_digits("០១២ ៣៤៥ ៦៧៨") == "012345678"
    assert normalize_phone_digits("+៨៥៥ ៧១៧ ៨៣១ ៨០០") == "0717831800"


@pytest.mark.parametrize(
    "raw_loc,expected",
    [
        ("Phnom Penh", "Phnom Penh, Cambodia"),
        ("រាជធានីភ្នំពេញ", "Phnom Penh, Cambodia"),
        ("Kandal Province", "Kandal, Cambodia"),
        ("ខេត្តកំពត", "Kampot, Cambodia"),
        ("Kampong Speu industrial zone", "Kampong Speu, Cambodia"),
        ("ខេត្តកំពង់ធំ", "Kampong Thom, Cambodia"),
        ("Kampong Chhnang branch", "Kampong Chhnang, Cambodia"),
        ("ខេត្តតាកែវ", "Takeo, Cambodia"),
        ("Prey Veng office", "Prey Veng, Cambodia"),
        ("ខេត្តពោធិ៍សាត់", "Pursat, Cambodia"),
        ("Kratie regional branch", "Kratie, Cambodia"),
        ("ខេត្តព្រះវិហារ", "Preah Vihear, Cambodia"),
        ("Ratanakiri project site", "Ratanakiri, Cambodia"),
        ("ខេត្តស្ទឹងត្រែង", "Stung Treng, Cambodia"),
        ("Kep coastal resort", "Kep, Cambodia"),
        ("Pailin border branch", "Pailin, Cambodia"),
        ("Oddar Meanchey office", "Oddar Meanchey, Cambodia"),
        ("Tboung Khmum branch", "Tboung Khmum, Cambodia"),
    ],
)
def test_cambodia_provinces_bilingual_matrix(raw_loc, expected):
    """Verify province-by-province bilingual normalization across Cambodia."""
    assert _normalize_location(raw_loc) == expected


@pytest.mark.parametrize(
    "raw_text,exp_min,exp_max,exp_curr,exp_period,exp_neg",
    [
        ("Salary: $450 - $700 / month", 450.0, 700.0, "USD", "monthly", False),
        ("Salary: $1,200 - $1,800 per month", 1200.0, 1800.0, "USD", "monthly", False),
        ("Salary: $800/month", 800.0, 800.0, "USD", "monthly", False),
        ("ប្រាក់ខែ ៥០០$ - ៨០០$ ក្នុងមួយខែ", 500.0, 800.0, "USD", "monthly", False),
        ("ប្រាក់ខែ: ១,០០០,០០០ រៀល / ខែ", 1000000.0, 1000000.0, "KHR", "monthly", False),
        ("Wage: $2.00 - $3.50 / hr", 2.0, 3.5, "USD", "hourly", False),
        ("Daily allowance: $20 / day", 20.0, 20.0, "USD", "daily", False),
        ("Salary: Negotiable (ចរចា)", None, None, "USD", "monthly", True),
    ],
)
def test_salary_parsing_bilingual_matrix(raw_text, exp_min, exp_max, exp_curr, exp_period, exp_neg):
    """Verify exact salary bounds, currency, period, and negotiability across formats."""
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(raw_text)
    assert s_min == exp_min
    assert s_max == exp_max
    assert s_curr == exp_curr
    assert s_period == exp_period
    assert is_neg is exp_neg


@pytest.mark.parametrize(
    "raw_title,expected",
    [
        ("URGENT! Senior Flutter Developer", "Senior Flutter Developer"),
        ("[Phnom Penh] Backend Python Engineer", "Backend Python Engineer"),
        ("IT Supervisor ( Urgent) in Kratie", "IT Supervisor"),
        ("Production Manager in Svay Rieng", "Production Manager"),
        ("Bid Manager (M/F)", "Bid Manager"),
        ("1. Marketing Executive (2 positions)", "Marketing Executive"),
        ("We are hiring: Accountant in Battambang", "Accountant"),
    ],
)
def test_clean_job_title_noise_stripping(raw_title, expected):
    """Verify title cleaner removes urgency banners, numbering, headcount, and province suffixes."""
    assert clean_job_title(raw_title) == expected


@pytest.mark.parametrize(
    "raw_company,expected",
    [
        ("Phillip Bank, Doun Penh | Phnom Penh", "Phillip Bank"),
        ("KB PRASAC Bank, Chamkar Mon | Phnom Penh", "KB PRASAC Bank"),
        ("ABA Bank,\r\n ", "ABA Bank"),
        ("K.P CEMENT INDUSTRY CO., LTD", "K.P CEMENT INDUSTRY CO., LTD"),
        ("", "Cambodia Hiring Organization"),
    ],
)
def test_clean_company_name_normalization(raw_company, expected):
    """Verify employer name cleaner strips CR/LF, trailing punctuation, and JobNet location suffixes."""
    assert clean_company_name(raw_company) == expected


@pytest.mark.parametrize(
    "raw_loc,expected",
    [
        ("Phnom Penh, Phnom Penh, Cambodia", "Phnom Penh, Cambodia"),
        ("Siem Reap, Cambodia", "Siem Reap, Cambodia"),
        ("", "Phnom Penh, Cambodia"),
    ],
)
def test_clean_location_deduplication(raw_loc, expected):
    """Verify clean_location deduplicates repeated city segments cleanly."""
    assert clean_location(raw_loc) == expected

