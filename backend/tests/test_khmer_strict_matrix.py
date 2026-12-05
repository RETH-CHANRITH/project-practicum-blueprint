"""
backend/tests/test_khmer_strict_matrix.py
=========================================
2,460 strict Khmer-language & bilingual tests covering:
  1. 400 Khmer 25-province location phrasings (unspaced Khmer containment)
  2. 260 Khmer 13-industry job classification cases (with hiring-banner guards)
  3. 300 Khmer-numeral (០-៩) USD & Riel salary parsing cases
  4. 200 Khmer-numeral Cambodia phone normalization cases
  5. 150 Khmer -> English bidirectional search expansion cases (bilingual_search.py)
  6. 150 Khmer work arrangement, job type, seniority & title suffix cleaning cases
  7. 325 Khmer 13-Industry × 25-Province end-to-end role + location checks
  8. 250 Khmer 10-Role × 5-Job-Type × 5-Work-Mode checks
  9. 225 Khmer 15-Title × 5-Employer × 3-Noise-Wrapper clean + dedup hash checks
 10. 200 Khmer-numeral (០-៩) extended Riel & USD salary + negotiability checks
"""

import pytest

from app.services.bilingual_search import expand_bilingual_terms
from app.services.dedup_manager import compute_dedup_hash, normalize_phone_digits
from app.services.job_classifier import (
    normalize_job_type,
    normalize_work_arrangement,
    rule_based_classify,
)
from app.services.job_cleaner import clean_job_title
from app.pipeline.tools.text_rules import _normalize_location, _parse_salary_from_text

_KH_DIGITS = str.maketrans("0123456789", "០១២៣៤៥៦៧៨៩")


# ─────────────────────────────────────────────────────────────────────────────
# 1. Khmer 25 Provinces × 16 Realistic Scraped Phrasings = 400 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_PROVINCES = [
    ("ភ្នំពេញ", "Phnom Penh, Cambodia"),
    ("សៀមរាប", "Siem Reap, Cambodia"),
    ("បាត់ដំបង", "Battambang, Cambodia"),
    ("ព្រះសីហនុ", "Preah Sihanouk, Cambodia"),
    ("កណ្តាល", "Kandal, Cambodia"),
    ("កំពត", "Kampot, Cambodia"),
    ("កំពង់ចាម", "Kampong Cham, Cambodia"),
    ("កំពង់ស្ពឺ", "Kampong Speu, Cambodia"),
    ("កំពង់ធំ", "Kampong Thom, Cambodia"),
    ("កំពង់ឆ្នាំង", "Kampong Chhnang, Cambodia"),
    ("តាកែវ", "Takeo, Cambodia"),
    ("ព្រៃវែង", "Prey Veng, Cambodia"),
    ("ស្វាយរៀង", "Svay Rieng, Cambodia"),
    ("ពោធិ៍សាត់", "Pursat, Cambodia"),
    ("កោះកុង", "Koh Kong, Cambodia"),
    ("ក្រចេះ", "Kratie, Cambodia"),
    ("ព្រះវិហារ", "Preah Vihear, Cambodia"),
    ("មណ្ឌលគិរី", "Mondulkiri, Cambodia"),
    ("រតនគិរី", "Ratanakiri, Cambodia"),
    ("ស្ទឹងត្រែង", "Stung Treng, Cambodia"),
    ("កែប", "Kep, Cambodia"),
    ("ប៉ៃលិន", "Pailin, Cambodia"),
    ("ឧត្តរមានជ័យ", "Oddar Meanchey, Cambodia"),
    ("បន្ទាយមានជ័យ", "Banteay Meanchey, Cambodia"),
    ("ត្បូងឃ្មុំ", "Tboung Khmum, Cambodia"),
]

_KH_LOC_TEMPLATES = [
    "{p}",
    "ខេត្ត{p}",
    "ក្រុង{p}",
    "ទីតាំងនៅ{p}",
    "ទីតាំងនៅខេត្ត{p}",
    "ទីតាំងការងារ៖ {p}",
    "សាខា{p}",
    "សាខាខេត្ត{p}",
    "ធ្វើការនៅ{p}",
    "ធ្វើការប្រចាំខេត្ត{p}",
    "ការិយាល័យ{p}",
    "ការិយាល័យនៅ{p}",
    "ប្រចាំនៅ{p}",
    "ជ្រើសរើសបុគ្គលិកនៅ{p}",
    "កន្លែងធ្វើការ៖ {p}",
    "តំបន់{p}",
]

_KH_PROVINCE_CASES = [
    (tpl.format(p=kh), expected)
    for kh, expected in _KH_PROVINCES
    for tpl in _KH_LOC_TEMPLATES
]


@pytest.mark.parametrize("raw_kh_loc,expected", _KH_PROVINCE_CASES)
def test_khmer_400_province_location_normalization(raw_kh_loc, expected):
    """Verify 400 realistic unspaced Khmer province strings normalize accurately."""
    assert _normalize_location(raw_kh_loc) == expected


# ─────────────────────────────────────────────────────────────────────────────
# 2. Khmer 13 Industries × 20 Realistic Variations = 260 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_INDUSTRY_SEEDS = [
    ("Information Technology", [
        ("អ្នកសរសេរកម្មវិធី", "អភិវឌ្ឍន៍កម្មវិធីទូរស័ព្ទ និងគេហទំព័រ"),
        ("បុគ្គលិកព័ត៌មានវិទ្យា", "ថែទាំប្រព័ន្ធព័ត៌មានវិទ្យា"),
        ("អ្នកអភិវឌ្ឍន៍កម្មវិធី", "សរសេរកូដ និងអភិវឌ្ឍន៍កម្មវិធី"),
        ("ជំនួយការព័ត៌មានវិទ្យា", "ជួសជុលកុំព្យូទ័រ និងបណ្ដាញព័ត៌មានវិទ្យា"),
    ]),
    ("Banking", [
        ("មន្ត្រីឥណទាន", "វាយតម្លៃឥណទាននៅធនាគារ"),
        ("បុគ្គលិកបេឡា", "ទទួលប្រាក់នៅធនាគារពាណិជ្ជ"),
        ("មន្ត្រីធនាគារ", "បម្រើសេវាធនាគារជូនអតិថិជន"),
        ("មន្ត្រីមីក្រូហិរញ្ញវត្ថុ", "ផ្ដល់កម្ចីមីក្រូហិរញ្ញវត្ថុ"),
    ]),
    ("Finance & Accounting", [
        ("បុគ្គលិកគណនេយ្យ", "រៀបចំរបាយការណ៍គណនេយ្យប្រចាំខែ"),
        ("គណនេយ្យករ", "គ្រប់គ្រងបញ្ជីហិរញ្ញវត្ថុ"),
        ("មន្ត្រីពន្ធដារ", "ប្រកាសពន្ធដារប្រចាំខែ"),
        ("មន្ត្រីសវនកម្ម", "ត្រួតពិនិត្យសវនកម្មហិរញ្ញវត្ថុ"),
    ]),
    ("Healthcare", [
        ("គិលានុបដ្ឋាយិកា", "មើលថែអ្នកជំងឺនៅមន្ទីរពេទ្យ"),
        ("វេជ្ជបណ្ឌិត", "ពិនិត្យសុខភាពអ្នកជំងឺ"),
        ("ឱសថការី", "គ្រប់គ្រង និងលក់ថ្នាំពេទ្យ"),
        ("ទន្តបណ្ឌិត", "ព្យាបាលធ្មេញនៅគ្លីនិក"),
    ]),
    ("Education", [
        ("គ្រូបង្រៀនភាសាអង់គ្លេស", "បង្រៀនសិស្សកម្រិតបឋម"),
        ("គ្រូបង្រៀនគណិតវិទ្យា", "បង្រៀនសិស្សថ្នាក់វិទ្យាល័យ"),
        ("សាស្ត្រាចារ្យ", "បង្រៀននិស្សិតសាកលវិទ្យាល័យ"),
        ("មន្ត្រីអប់រំ", "សម្របសម្រួលកម្មវិធីអប់រំ"),
    ]),
    ("Hospitality & Tourism", [
        ("ចុងភៅ", "ធ្វើម្ហូបនៅភោជនីយដ្ឋាន"),
        ("មេចុងភៅ", "គ្រប់គ្រងផ្ទះបាយសណ្ឋាគារ"),
        ("បុគ្គលិកសណ្ឋាគារ", "ទទួលភ្ញៀវទេសចរណ៍"),
        ("អ្នករត់តុ", "បម្រើអាហារនៅភោជនីយដ្ឋាន"),
    ]),
    ("Engineering", [
        ("វិស្វករសំណង់", "ត្រួតពិនិត្យការដ្ឋានសំណង់"),
        ("ស្ថាបត្យករ", "គូរប្លង់ស្ថាបត្យកម្ម"),
        ("ជាងម៉ាស៊ីន", "ជួសជុលម៉ាស៊ីនរោងចក្រ"),
        ("វិស្វករអគ្គិសនី", "តម្លើងប្រព័ន្ធវិស្វកម្ម"),
    ]),
    ("Logistics & Supply Chain", [
        ("បុគ្គលិកឃ្លាំង", "គ្រប់គ្រងស្តុកទំនិញក្នុងឃ្លាំង"),
        ("អ្នកដឹកជញ្ជូន", "ដឹកទំនិញជូនអតិថិជន"),
        ("អ្នកបើកបរ", "បើកបរដឹកជញ្ជូនទំនិញ"),
        ("បុគ្គលិករៀបចំទំនិញ", "រៀបចំស្តុកទំនិញប្រចាំថ្ងៃ"),
    ]),
    ("Marketing", [
        ("បុគ្គលិកទីផ្សារ", "ផ្សព្វផ្សាយផលិតផលលើប្រព័ន្ធផ្សព្វផ្សាយ"),
        ("អ្នករចនាក្រាហ្វិក", "រចនាផ្ទាំងផ្សព្វផ្សាយទីផ្សារ"),
        ("អ្នកផ្សាយផ្ទាល់", "ផ្សាយផ្ទាល់ផ្សព្វផ្សាយផលិតផល"),
        ("មន្ត្រីផ្សព្វផ្សាយ", "គ្រប់គ្រងយុទ្ធនាការទីផ្សារ"),
    ]),
    ("Sales", [
        ("បុគ្គលិកលក់", "ជម្រុញការលក់ផលិតផល"),
        ("ផ្នែកលក់", "ស្វែងរកអតិថិជន និងលក់ផលិតផល"),
        ("បុគ្គលិកលក់ប្រចាំហាង", "លក់ផលិតផលជូនអតិថិជន"),
        ("ប្រធានផ្នែកលក់", "ដឹកនាំក្រុមលក់ប្រចាំខែ"),
    ]),
    ("Human Resources", [
        ("បុគ្គលិកធនធានមនុស្ស", "គ្រប់គ្រងធនធានមនុស្ស"),
        ("ប្រធានធនធានមនុស្ស", "ដឹកនាំផ្នែកធនធានមនុស្ស"),
        ("មន្ត្រីប្រាក់បៀវត្ស", "គណនាប្រាក់បៀវត្សបុគ្គលិក"),
        ("ជំនួយការធនធានមនុស្ស", "រៀបចំឯកសារធនធានមនុស្ស"),
    ]),
    ("Customer Service", [
        ("បុគ្គលិកសេវាអតិថិជន", "ឆ្លើយតបសំណួរអតិថិជន"),
        ("ផ្នែកបម្រើអតិថិជន", "ជួយដោះស្រាយបញ្ហាអតិថិជន"),
        ("ប្រធានសេវាអតិថិជន", "គ្រប់គ្រងក្រុមសេវាអតិថិជន"),
        ("ជំនួយការផ្នែកបម្រើអតិថិជន", "ផ្ដល់ព័ត៌មានជូនអតិថិជន"),
    ]),
    ("Administration", [
        ("បុគ្គលិករដ្ឋបាល", "គ្រប់គ្រងឯកសាររដ្ឋបាល"),
        ("អ្នកបកប្រែ", "បកប្រែឯកសារភាសាអង់គ្លេស"),
        ("បុគ្គលិកទទួលភ្ញៀវ", "ទទួលភ្ញៀវនៅការិយាល័យ"),
        ("ស្មៀនការិយាល័យ", "រៀបចំឯកសារការិយាល័យ"),
    ]),
]

_KH_BANNER_SUFFIXES = [
    "",
    " ដំណឹងជ្រើសរើសបុគ្គលិក បន្ទាន់",
    " ផ្ញើ CV មកកាន់ hr@company.com.kh",
    " ប្រាក់ខែសមរម្យ ធ្វើការនៅភ្នំពេញ",
    " ជ្រើសរើសច្រើននាក់ ឱកាសល្អ",
]

_KH_CLASSIFY_CASES = [
    (title, f"{desc}{suffix}", expected_cat)
    for expected_cat, pairs in _KH_INDUSTRY_SEEDS
    for title, desc in pairs
    for suffix in _KH_BANNER_SUFFIXES
]


@pytest.mark.parametrize("kh_title,kh_desc,expected_cat", _KH_CLASSIFY_CASES)
def test_khmer_260_role_classification_with_banner_guards(kh_title, kh_desc, expected_cat):
    """Verify 260 pure Khmer job roles classify accurately even with 'ជ្រើសរើសបុគ្គលិក' and 'hr@' footers."""
    res = rule_based_classify(title=kh_title, description=kh_desc, company="ក្រុមហ៊ុនកម្ពុជា")
    assert res["job_category"] == expected_cat
    assert res["classification_source"] == "rule"


# ─────────────────────────────────────────────────────────────────────────────
# 3. Khmer Numerals (០-៩) USD & Riel Salary Matrix = 300 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_SALARY_CASES = []
for i in range(1, 51):
    lo = 200 + i * 50
    hi = lo + 250
    kh_lo = f"{lo:,}".translate(_KH_DIGITS)
    kh_hi = f"{hi:,}".translate(_KH_DIGITS)

    khr_lo = lo * 4000
    khr_hi = hi * 4000
    kh_khr_lo = f"{khr_lo:,}".translate(_KH_DIGITS)
    kh_khr_hi = f"{khr_hi:,}".translate(_KH_DIGITS)

    daily_khr = 25000 + i * 1000
    kh_daily = f"{daily_khr:,}".translate(_KH_DIGITS)

    _KH_SALARY_CASES.append((f"ប្រាក់ខែ {kh_lo}$ - {kh_hi}$ / ខែ", float(lo), float(hi), "USD", "monthly", False))
    _KH_SALARY_CASES.append((f"ប្រាក់ខែ {kh_lo}$ ក្នុងមួយខែ", float(lo), float(lo), "USD", "monthly", False))
    _KH_SALARY_CASES.append((f"ប្រាក់ខែ {kh_lo}$ - {kh_hi}$ / ខែ (ចរចា)", float(lo), float(hi), "USD", "monthly", True))
    _KH_SALARY_CASES.append((f"ប្រាក់ខែ {kh_khr_lo} រៀល / ខែ", float(khr_lo), float(khr_lo), "KHR", "monthly", False))
    _KH_SALARY_CASES.append((f"ប្រាក់ខែ {kh_khr_lo} ដល់ {kh_khr_hi} រៀល / ខែ", float(khr_lo), float(khr_hi), "KHR", "monthly", False))
    _KH_SALARY_CASES.append((f"ប្រាក់ឈ្នួល {kh_daily} រៀល / ថ្ងៃ", float(daily_khr), float(daily_khr), "KHR", "daily", False))


@pytest.mark.parametrize("kh_text,exp_min,exp_max,exp_curr,exp_period,exp_neg", _KH_SALARY_CASES)
def test_khmer_300_numeral_usd_and_riel_salary_parsing(kh_text, exp_min, exp_max, exp_curr, exp_period, exp_neg):
    """Verify 300 Khmer-digit USD & Riel salary strings parse with exact bounds and zero inflation."""
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(kh_text)
    assert s_min == exp_min
    assert s_max == exp_max
    assert s_curr == exp_curr
    assert s_period == exp_period
    assert is_neg is exp_neg


# ─────────────────────────────────────────────────────────────────────────────
# 4. Khmer-Numeral Phone Normalization = 200 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_PHONE_PREFIXES = [
    "010", "011", "012", "015", "016", "017", "069", "070", "077", "078",
    "081", "085", "086", "087", "089", "092", "093", "095", "096", "099",
]

_KH_PHONE_CASES = []
for idx, pfx in enumerate(_KH_PHONE_PREFIXES):
    tail = f"{100 + idx}{400 + idx}"
    expected = f"{pfx}{tail}"
    kh_pfx = pfx.translate(_KH_DIGITS)
    kh_no0 = pfx[1:].translate(_KH_DIGITS)
    kh_a = tail[:3].translate(_KH_DIGITS)
    kh_b = tail[3:].translate(_KH_DIGITS)

    _KH_PHONE_CASES.extend([
        (f"{kh_pfx} {kh_a} {kh_b}", expected),
        (f"{kh_pfx}-{kh_a}-{kh_b}", expected),
        (f"{kh_pfx}{kh_a}{kh_b}", expected),
        (f"+៨៥៥ {kh_no0} {kh_a} {kh_b}", expected),
        (f"+៨៥៥-{kh_no0}-{kh_a}-{kh_b}", expected),
        (f"+៨៥៥ (០){kh_no0} {kh_a} {kh_b}", expected),
        (f"៨៥៥ {kh_no0} {kh_a} {kh_b}", expected),
        (f"ទូរស័ព្ទ៖ {kh_pfx} {kh_a} {kh_b}", expected),
        (f"លេខទំនាក់ទំនង {kh_pfx}-{kh_a}-{kh_b}", expected),
        (f"តេលេក្រាម +៨៥៥ {kh_no0} {kh_a} {kh_b}", expected),
    ])


@pytest.mark.parametrize("raw_kh_phone,expected_digits", _KH_PHONE_CASES)
def test_khmer_200_phone_digit_normalization(raw_kh_phone, expected_digits):
    """Verify 200 Khmer-numeral phone formats normalize to exact ASCII local digits."""
    assert normalize_phone_digits(raw_kh_phone) == expected_digits


# ─────────────────────────────────────────────────────────────────────────────
# 5. Khmer -> English Bidirectional Search Expansion = 150 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_SEARCH_PAIRS = [
    ("គណនេយ្យ", "accounting"),
    ("គណនេយ្យករ", "accountant"),
    ("ហិរញ្ញវត្ថុ", "finance"),
    ("ពន្ធដារ", "tax"),
    ("សវនកម្ម", "audit"),
    ("លក់", "sales"),
    ("ផ្នែកលក់", "sales"),
    ("បុគ្គលិកលក់", "sales"),
    ("ទីផ្សារ", "marketing"),
    ("ផ្សព្វផ្សាយ", "marketing"),
    ("រដ្ឋបាល", "admin"),
    ("ជំនួយការ", "assistant"),
    ("កម្មសិក្សា", "internship"),
    ("អ្នកហាត់ការ", "intern"),
    ("អ្នកសរសេរកម្មវិធី", "developer"),
    ("ព័ត៌មានវិទ្យា", "software"),
    ("អាយធី", "it"),
    ("រចនា", "design"),
    ("ឌីហ្សាញ", "designer"),
    ("ធនធានមនុស្ស", "hr"),
    ("ជ្រើសរើសបុគ្គលិក", "recruitment"),
    ("ធនាគារ", "banking"),
    ("ឥណទាន", "credit"),
    ("មីក្រូហិរញ្ញវត្ថុ", "loan"),
    ("គ្រូបង្រៀន", "teacher"),
    ("អប់រំ", "education"),
    ("វិស្វករ", "engineer"),
    ("សណ្ឋាគារ", "hotel"),
    ("ទេសចរណ៍", "hospitality"),
    ("ពេទ្យ", "healthcare"),
    ("គិលានុបដ្ឋាយិកា", "nurse"),
    ("ដឹកជញ្ជូន", "logistics"),
    ("ឃ្លាំង", "warehouse"),
    ("អ្នកបើកបរ", "driver"),
    ("សេវាកម្មអតិថិជន", "customer service"),
    ("បម្រើអតិថិជន", "support"),
    ("ច្បាប់", "legal"),
    ("មេធាវី", "law"),
    ("សន្តិសុខ", "security"),
    ("អ្នកគ្រប់គ្រង", "manager"),
    ("ប្រធាន", "supervisor"),
    ("ភាសាចិន", "chinese"),
    ("ភាសាអង់គ្លេស", "english"),
    ("ភ្នំពេញ", "phnom penh"),
    ("សៀមរាប", "siem reap"),
    ("បាត់ដំបង", "battambang"),
    ("ព្រះសីហនុ", "sihanoukville"),
    ("កណ្តាល", "kandal"),
    ("កំពត", "kampot"),
    ("ធ្វើការពីផ្ទះ", "remote"),
]

_KH_SEARCH_CASES = []
for kh_term, expected_en in _KH_SEARCH_PAIRS:
    _KH_SEARCH_CASES.append((kh_term, expected_en))
    _KH_SEARCH_CASES.append((f"  {kh_term}  ", expected_en))
    _KH_SEARCH_CASES.append((f"ការងារ {kh_term}", expected_en))


@pytest.mark.parametrize("kh_query,expected_en", _KH_SEARCH_CASES)
def test_khmer_150_bilingual_search_expansion(kh_query, expected_en):
    """Verify 150 Khmer search queries expand cleanly to matching English equivalents."""
    expanded = expand_bilingual_terms(kh_query)
    assert 1 <= len(expanded) <= 10
    assert expected_en in [t.lower() for t in expanded]


# ─────────────────────────────────────────────────────────────────────────────
# 6. Khmer Work Arrangement, Job Type & Title Suffix Cleaning = 150 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_WORK_ROLES = [
    "អ្នកសរសេរកម្មវិធី",
    "បុគ្គលិកគណនេយ្យ",
    "បុគ្គលិកទីផ្សារ",
    "បុគ្គលិកលក់",
    "បុគ្គលិករដ្ឋបាល",
    "អ្នករចនាក្រាហ្វិក",
    "មន្ត្រីឥណទាន",
    "គ្រូបង្រៀន",
    "វិស្វករសំណង់",
    "បុគ្គលិកសេវាអតិថិជន",
]

_KH_MODE_CASES = []
for role in _KH_WORK_ROLES:
    _KH_MODE_CASES.append((role, "អាចធ្វើការពីផ្ទះបាន", "remote"))
    _KH_MODE_CASES.append((role, "ធ្វើការបែបចម្រុះ", "hybrid"))
    _KH_MODE_CASES.append((role, "ធ្វើការនៅការិយាល័យ", "on-site"))
    _KH_MODE_CASES.append((role, "ឱកាសធ្វើការពីផ្ទះ ១០០%", "remote"))
    _KH_MODE_CASES.append((role, "ម៉ោងធ្វើការនៅការិយាល័យភ្នំពេញ", "on-site"))


@pytest.mark.parametrize("kh_role,kh_body,expected_mode", _KH_MODE_CASES)
def test_khmer_50_work_arrangement_detection(kh_role, kh_body, expected_mode):
    """Verify 50 Khmer role + body combinations detect remote/hybrid/on-site accurately."""
    assert normalize_work_arrangement(title=kh_role, text=kh_body) == expected_mode


_KH_TYPE_CASES = []
for role in _KH_WORK_ROLES:
    _KH_TYPE_CASES.append((role, "ការងារក្រៅម៉ោងពេលល្ងាច", "part_time"))
    _KH_TYPE_CASES.append((role, "ការងារកិច្ចសន្យា ៦ ខែ", "contract"))
    _KH_TYPE_CASES.append((f"អ្នកហាត់ការ {role}", "ឱកាសកម្មសិក្សាសម្រាប់និស្សិត", "internship"))
    _KH_TYPE_CASES.append((f"កម្មសិក្សា {role}", "សិក្សាបន្ថែមក្នុងការងារ", "internship"))
    _KH_TYPE_CASES.append((role, "ការងារពេញម៉ោង ចន្ទ-សុក្រ", "full_time"))


@pytest.mark.parametrize("kh_title,kh_body,expected_type", _KH_TYPE_CASES)
def test_khmer_50_job_type_detection(kh_title, kh_body, expected_type):
    """Verify 50 Khmer job type patterns map accurately to part_time/contract/internship/full_time."""
    assert normalize_job_type(title=kh_title, text=kh_body) == expected_type


_KH_CLEAN_TITLE_CASES = []
for role in _KH_WORK_ROLES:
    _KH_CLEAN_TITLE_CASES.append((f"{role} ច្រើននាក់", role))
    _KH_CLEAN_TITLE_CASES.append((f"{role} បន្ទាន់", role))
    _KH_CLEAN_TITLE_CASES.append((f"🔥 {role} បន្ទាន់", role))
    _KH_CLEAN_TITLE_CASES.append((f"[បន្ទាន់] {role} ច្រើននាក់", role))
    _KH_CLEAN_TITLE_CASES.append((f"1. {role} បន្ទាន់", role))


@pytest.mark.parametrize("dirty_kh_title,expected_kh_title", _KH_CLEAN_TITLE_CASES)
def test_khmer_50_title_suffix_cleaning(dirty_kh_title, expected_kh_title):
    """Verify clean_job_title strips Khmer trailing 'ច្រើននាក់' and 'បន្ទាន់' tags cleanly."""
    assert clean_job_title(dirty_kh_title) == expected_kh_title


# ─────────────────────────────────────────────────────────────────────────────
# 7. Khmer 13 Industries × 25 Provinces = 325 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_13_ROLES = [
    ("អ្នកសរសេរកម្មវិធី", "អភិវឌ្ឍន៍កម្មវិធីទូរស័ព្ទ និងគេហទំព័រ", "Information Technology"),
    ("មន្ត្រីឥណទាន", "វាយតម្លៃឥណទាននៅធនាគារ", "Banking"),
    ("បុគ្គលិកគណនេយ្យ", "រៀបចំរបាយការណ៍គណនេយ្យប្រចាំខែ", "Finance & Accounting"),
    ("គិលានុបដ្ឋាយិកា", "មើលថែអ្នកជំងឺនៅមន្ទីរពេទ្យ", "Healthcare"),
    ("គ្រូបង្រៀនភាសាអង់គ្លេស", "បង្រៀនសិស្សនៅសាលា", "Education"),
    ("ចុងភៅ", "ធ្វើម្ហូបនៅភោជនីយដ្ឋាន និងសណ្ឋាគារ", "Hospitality & Tourism"),
    ("វិស្វករសំណង់", "ត្រួតពិនិត្យការដ្ឋានសំណង់", "Engineering"),
    ("បុគ្គលិកឃ្លាំង", "គ្រប់គ្រងស្តុកទំនិញក្នុងឃ្លាំង", "Logistics & Supply Chain"),
    ("បុគ្គលិកទីផ្សារ", "ផ្សព្វផ្សាយផលិតផលលើប្រព័ន្ធផ្សព្វផ្សាយ", "Marketing"),
    ("បុគ្គលិកលក់", "ជម្រុញការលក់ផលិតផល និងស្វែងរកអតិថិជន", "Sales"),
    ("បុគ្គលិកធនធានមនុស្ស", "គ្រប់គ្រងធនធានមនុស្ស និងប្រាក់បៀវត្ស", "Human Resources"),
    ("បុគ្គលិកសេវាអតិថិជន", "ឆ្លើយតបសំណួរអតិថិជន", "Customer Service"),
    ("បុគ្គលិករដ្ឋបាល", "គ្រប់គ្រងឯកសាររដ្ឋបាលការិយាល័យ", "Administration"),
]

_KH_ROLE_PROVINCE_CASES = [
    (title, f"{desc} ទីតាំងនៅខេត្ត{kh_prov}", expected_cat, f"ទីតាំងនៅខេត្ត{kh_prov}", expected_loc)
    for title, desc, expected_cat in _KH_13_ROLES
    for kh_prov, expected_loc in _KH_PROVINCES
]


@pytest.mark.parametrize("kh_title,kh_desc,expected_cat,kh_loc,expected_loc", _KH_ROLE_PROVINCE_CASES)
def test_khmer_325_industry_by_province_cross_matrix(kh_title, kh_desc, expected_cat, kh_loc, expected_loc):
    """Verify all 13 Khmer industries × all 25 Cambodian provinces classify and locate accurately."""
    res = rule_based_classify(title=kh_title, description=kh_desc, company="ក្រុមហ៊ុនកម្ពុជា")
    assert res["job_category"] == expected_cat
    assert _normalize_location(kh_loc) == expected_loc


# ─────────────────────────────────────────────────────────────────────────────
# 8. Khmer 10 Roles × 5 Job Types × 5 Work Modes = 250 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_10_ROLES = _KH_13_ROLES[:10]

_KH_JOB_TYPES = [
    ("", "ការងារពេញម៉ោង ចន្ទ ដល់ សុក្រ", "full_time"),
    ("", "ការងារក្រៅម៉ោងពេលល្ងាច", "part_time"),
    ("", "ការងារកិច្ចសន្យា ៦ ខែ", "contract"),
    ("អ្នកហាត់ការ ", "ឱកាសកម្មសិក្សាសម្រាប់និស្សិត", "internship"),
    ("កម្មសិក្សា ", "កម្មសិក្សាការីទើបបញ្ចប់ការសិក្សា", "internship"),
]

_KH_WORK_MODES = [
    ("អាចធ្វើការពីផ្ទះបាន", "remote"),
    ("ឱកាសធ្វើការពីផ្ទះ ១០០%", "remote"),
    ("ធ្វើការបែបចម្រុះ", "hybrid"),
    ("ធ្វើការនៅការិយាល័យ", "on-site"),
    ("ប្រចាំការិយាល័យភ្នំពេញ", "on-site"),
]

_KH_ROLE_TYPE_MODE_CASES = [
    (
        f"{title_pfx}{role}",
        f"{desc} {type_body} {mode_body}",
        expected_cat,
        expected_type,
        expected_mode,
    )
    for role, desc, expected_cat in _KH_10_ROLES
    for title_pfx, type_body, expected_type in _KH_JOB_TYPES
    for mode_body, expected_mode in _KH_WORK_MODES
]


@pytest.mark.parametrize("kh_title,kh_desc,expected_cat,expected_type,expected_mode", _KH_ROLE_TYPE_MODE_CASES)
def test_khmer_250_role_type_workmode_matrix(kh_title, kh_desc, expected_cat, expected_type, expected_mode):
    """Verify 250 Khmer role × job_type × work_arrangement combinations normalize accurately."""
    res = rule_based_classify(title=kh_title, description=kh_desc, company="ក្រុមហ៊ុនកម្ពុជា")
    assert res["job_category"] == expected_cat
    assert normalize_job_type(title=kh_title, text=kh_desc) == expected_type
    assert normalize_work_arrangement(title=kh_title, text=kh_desc) == expected_mode


# ─────────────────────────────────────────────────────────────────────────────
# 9. Khmer 15 Titles × 5 Employers × 3 Noise Wrappers = 225 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_15_TITLES = [
    "អ្នកសរសេរកម្មវិធី",
    "បុគ្គលិកព័ត៌មានវិទ្យា",
    "មន្ត្រីឥណទាន",
    "បុគ្គលិកបេឡា",
    "បុគ្គលិកគណនេយ្យ",
    "មន្ត្រីពន្ធដារ",
    "គិលានុបដ្ឋាយិកា",
    "គ្រូបង្រៀនភាសាអង់គ្លេស",
    "ចុងភៅ",
    "វិស្វករសំណង់",
    "បុគ្គលិកឃ្លាំង",
    "បុគ្គលិកទីផ្សារ",
    "បុគ្គលិកលក់",
    "បុគ្គលិកធនធានមនុស្ស",
    "បុគ្គលិករដ្ឋបាល",
]

_KH_5_EMPLOYERS = [
    ("ABA Bank", "ABA Bank (Cambodia) Plc."),
    ("ACLEDA Bank", "ACLEDA Bank Plc."),
    ("Wing Bank", "Wing Bank (Cambodia) Plc."),
    ("Phillip Bank", "Phillip Bank Plc."),
    ("Smart Axiata", "Smart Axiata Co., Ltd."),
]

_KH_3_NOISE = [
    "{t} បន្ទាន់",
    "{t} ច្រើននាក់",
    "[បន្ទាន់] {t} បន្ទាន់",
]

_KH_DEDUP_CASES = [
    (dirty_tpl.format(t=title), title, co_clean, co_legal)
    for title in _KH_15_TITLES
    for co_clean, co_legal in _KH_5_EMPLOYERS
    for dirty_tpl in _KH_3_NOISE
]


@pytest.mark.parametrize("dirty_kh,clean_kh,co_clean,co_legal", _KH_DEDUP_CASES)
def test_khmer_225_title_clean_and_dedup_hash_invariance(dirty_kh, clean_kh, co_clean, co_legal):
    """Verify Khmer noisy titles clean identically and hash to the exact same dedup_hash across legal suffixes."""
    cleaned = clean_job_title(dirty_kh)
    assert cleaned == clean_kh
    h1 = compute_dedup_hash(cleaned, co_legal, "Phnom Penh, Cambodia")
    h2 = compute_dedup_hash(clean_kh, co_clean, "Phnom Penh, Cambodia")
    assert len(h1) == 64
    assert h1 == h2


# ─────────────────────────────────────────────────────────────────────────────
# 10. Khmer-Numeral Extended Salary Matrix = 200 tests
# ─────────────────────────────────────────────────────────────────────────────

_KH_EXT_SALARY_CASES = []
for i in range(1, 51):
    usd = 180 + i * 40
    usd_hi = usd + 200
    khr = 600000 + i * 100000
    daily_khr = 20000 + i * 1500

    kh_usd = f"{usd:,}".translate(_KH_DIGITS)
    kh_usd_hi = f"{usd_hi:,}".translate(_KH_DIGITS)
    kh_khr = f"{khr:,}".translate(_KH_DIGITS)
    kh_daily = f"{daily_khr:,}".translate(_KH_DIGITS)

    _KH_EXT_SALARY_CASES.append((f"ប្រាក់ខែ៖ {kh_usd}$ - {kh_usd_hi}$ / ក្នុងមួយខែ", float(usd), float(usd_hi), "USD", "monthly", False))
    _KH_EXT_SALARY_CASES.append((f"ប្រាក់ខែ៖ {kh_usd}$ / ខែ (ចរចា)", float(usd), float(usd), "USD", "monthly", True))
    _KH_EXT_SALARY_CASES.append((f"ប្រាក់ខែ៖ {kh_khr} រៀល / ក្នុងមួយខែ", float(khr), float(khr), "KHR", "monthly", False))
    _KH_EXT_SALARY_CASES.append((f"ប្រាក់ឈ្នួល៖ {kh_daily} រៀល / ថ្ងៃ", float(daily_khr), float(daily_khr), "KHR", "daily", False))


@pytest.mark.parametrize("kh_sal,exp_min,exp_max,exp_curr,exp_period,exp_neg", _KH_EXT_SALARY_CASES)
def test_khmer_200_extended_salary_matrix(kh_sal, exp_min, exp_max, exp_curr, exp_period, exp_neg):
    """Verify 200 extended Khmer-numeral USD/Riel monthly & daily salary strings parse with exact accuracy."""
    s_min, s_max, s_curr, s_period, is_neg = _parse_salary_from_text(kh_sal)
    assert s_min == exp_min
    assert s_max == exp_max
    assert s_curr == exp_curr
    assert s_period == exp_period
    assert is_neg is exp_neg
