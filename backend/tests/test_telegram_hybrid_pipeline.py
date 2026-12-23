"""
Tests for the upgraded Telegram Hybrid Pipeline:
  1. Stage 1 `image_url` extraction from Telegram photo wraps
  2. Strict rejection of non-job scholarships (CSC Type B Beijing) while allowing
     real paid roles like Scholarship Coordinator
  3. Bilingual Khmer + English parsing & honest NULL optional fields for real
     Telegram job posts (Cambodia Airports, Jobify, iSavePoint, Feynman, Golden
     Tower, VTECH)
  4. Hybrid Gemini Flash Vision rescue on poster-only / generic-headline Khmer
     flyers (LESSO Cambodia -> ផ្នែកលក់ប្រចាំខេត្ត + 6 openings; iSavePoint -> $100/mo)
  5. Promo bot handle exclusion (@FourpaidAppBot, @CamboJobchinese)
"""

from __future__ import annotations

from datetime import date
import importlib
from unittest.mock import patch

import pytest

from app.models.models import RawScrapedJob
from app.pipeline.normalize import normalize
from app.pipeline.parsed_post import NotAJob
from app.pipeline.sources.telegram import fetch as tg_fetch
from app.pipeline.sources.telegram import parse as tg_parse
from app.pipeline.validate import validate_job_values

tg_parse_mod = importlib.import_module("app.pipeline.sources.telegram.parse")


class _FakeResponse:
    def __init__(self, text: str) -> None:
        self.ok = True
        self.text = text
        self.stopped_by_rate_limit = False


class _FakeHttpClient:
    def __init__(self, html: str) -> None:
        self._html = html

    def get(self, url: str) -> _FakeResponse:
        return _FakeResponse(self._html)


def _make_raw(
    text: str,
    *,
    source_name: str = "@CBjobopportunity",
    ext_id: str = "20971",
    image_url: str | None = None,
    has_image: bool = False,
) -> RawScrapedJob:
    payload: dict = {"format": "text", "channel": source_name, "post_id": ext_id}
    if has_image or image_url:
        payload["has_image"] = True
    if image_url:
        payload["image_url"] = image_url
    return RawScrapedJob(
        source_platform="telegram",
        source_name=source_name,
        external_id=ext_id,
        source_url=f"https://t.me/{source_name.lstrip('@')}/{ext_id}",
        raw_text=text,
        raw_payload=payload,
        content_hash=f"hash_{ext_id}",
    )


def test_stage1_telegram_fetch_extracts_poster_image_url():
    html = """
    <div class="tgme_widget_message_wrap">
      <div class="tgme_widget_message" data-post="CBjobopportunity/20971">
        <a class="tgme_widget_message_photo_wrap"
           style="background-image:url('https://cdn4.cdn-telegram.org/file/lesso_poster.jpg')"></a>
        <div class="tgme_widget_message_text">📣LESSO CAMBODIA កំពុងជ្រើសរើសបុគ្គលិក 0969527515</div>
        <time datetime="2026-12-20T06:03:00+00:00"></time>
      </div>
    </div>
    """
    rows = list(
        tg_fetch(
            channels=["CBjobopportunity"],
            http_client=_FakeHttpClient(html),
            max_posts_per_channel=5,
        )
    )
    assert len(rows) == 1
    assert rows[0].raw_payload["has_image"] is True
    assert rows[0].raw_payload["image_url"] == "https://cdn4.cdn-telegram.org/file/lesso_poster.jpg"


def test_csc_beijing_scholarship_is_rejected():
    scholarship_text = """
[CSC Type B Scholarship: University of Science and Technology Beijing — Opportunity for Cambodia] 🚀

Engineering and science in Beijing, fully funded. ⚙️

University of Science and Technology Beijing offers Chinese Government Scholarships (CSC Type B) for master's and PhD programmes. Deadline: 10 March 2027 (closes early when places fill). 🎓

📌 What you get:
   • Full tuition and accommodation
   • RMB 3,000 (master's) or RMB 3,500 (PhD) a month
   • Medical insurance

🎯 Who can apply:
   • Cambodian nationals: master's under 35, PhD under 40
   • HSK 5, or IELTS 6.0 / TOEFL 80

📩 How to apply:
   • Apply directly (no agents) on the CSC portal (code 10008) and the USTB portal

🌐 https://opportunityforcambodia.com/opportunities/chinese-government-scholarship-csc-type-b-2027-2028
#OpportunityForCambodia #O4C #Cambodia #CSC #ChinaScholarship #USTB
"""
    raw = _make_raw(scholarship_text, source_name="@opportunityforcambodia", ext_id="9001")
    with pytest.raises(NotAJob) as exc:
        tg_parse(raw)
    assert exc.value.reason == "scholarship_not_a_job"


def test_paid_scholarship_coordinator_job_is_not_falsely_rejected():
    text = """
Position: Scholarship Coordinator
Company: Cambodia Education Foundation
Location: Phnom Penh
Requirements: Bachelor's degree, 2 years experience in education programs, fluent English.
Salary: $700 - $900 / month, Full-time.
Apply via email: hr@cambodiaedu.org
"""
    raw = _make_raw(text, ext_id="9002")
    parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert "Scholarship Coordinator" in values["title"]


def test_cambodia_airports_structured_telegram_post_passes_with_null_salary():
    text = """
[Internship Opportunity]

Looking to gain hands-on experience in Human Resources and develop your professional skills? Here's an exciting opportunity to kick-start your career!

Cambodia Airports is recruiting 02 Training Project Support Interns to join its Human Resources Department at Techo International Airport (KTI).

🔹 Position: Training Project Support Intern (02 Positions)
📍 Location: Techo International Airport (KTI)
🕒 Working Schedule: Full-time
📅 Application Deadline: December 22, 2026

📩 How to Apply:
Email: kti.career@cambodia-airports.aero
Website: https://corp.cambodia-airports.aero/en/jobs-offers/phnom-penh
"""
    raw = _make_raw(text, source_name="@internshipscambodia", ext_id="9003")
    parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert "Training Project Support Intern" in values["title"]
    assert values["company"] == "Cambodia Airports"
    assert values["openings"] == 2
    assert values["deadline"] == date(2026, 12, 22)
    assert values["apply_email"] == "kti.career@cambodia-airports.aero"
    assert values["salary_min"] is None
    assert values["salary_max"] is None


def test_jobify_khmer_bilingual_frontend_developer_passes():
    text = """
📣 កំពុងជ្រើសរើស៖ Front-End Developer | ទួលគោក, ភ្នំពេញ 📍

🏢 ក្រុមហ៊ុនមួយក្នុងវិស័យ Medical & Health ដែលកំពុងរីកចម្រើននៅទួលគោក ភ្នំពេញ កំពុងស្វែងរក Front-End Developer (ប្រាក់ខែ: $400 - $600 / ខែ) 💵

✨ អ្វីដែលយើងត្រូវការ៖
✅ ជំនាញ Backend, Javascript, និង HTML
🔗 ដាក់ពាក្យតាមរយៈ Scan QR code លើរូប

ដាក់ពាក្យត្រឹម ២ នាទី ហើយបង្កើត CV ដោយឥតគិតថ្លៃលើ Jobify៖ https://jobify.works/cv-builder
"""
    raw = _make_raw(text, source_name="@jobifyworks", ext_id="9004")
    parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert values["title"] == "Front-End Developer"
    assert values["salary_min"] == 400.0
    assert values["salary_max"] == 600.0
    assert "Phnom Penh" in values["location"]
    assert values["deadline"] is None


def test_isavepoint_khmer_short_caption_passes_and_skips_promo_bot():
    text = """
🤩 ឱកាសការងារហាត់ការពីក្រុមហ៊ុន iSavePoint

ពួកគេកំពុងជ្រើសរើសតួនាទី៖ Content Marketing

ចំពោះបេក្ខជនដែលមានចំណាប់អារម្មណ៍សូមធ្វើការដាក់ប្រវត្តិរូបសង្ខេប និងឯកសារនានាដែលពាក់ព័ន្ធទៅកាន់៖
✉️ menghongpor@gmail.com

====
តាមដានពួកយើងដើម្បីទទួលបានព័ត៌មានបន្ថែម៖ Linktree | Or visit: @FourpaidAppBot
"""
    raw = _make_raw(
        text,
        source_name="@internshipscambodia",
        ext_id="9005",
        image_url="https://cdn.example.com/isavepoint.jpg",
    )
    # 1. Pure rule mode (no Gemini Vision): passes cleanly with NULL salary/location and NO promo bot
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert values["title"] == "Content Marketing"
    assert values["company"] == "iSavePoint"
    assert values["job_type"] == "internship"
    assert values["apply_email"] == "menghongpor@gmail.com"
    assert values["apply_telegram"] is None  # @FourpaidAppBot excluded!
    assert values["salary_min"] is None

    # 2. ai_full Vision mode: enriches optional poster-only $100/month and Phnom Penh
    mock_vision = {
        "is_job": True,
        "title": "Content Marketing",
        "company": "iSavePoint",
        "location": "Phnom Penh, Cambodia",
        "salary": "$100/month",
        "job_type": "internship",
        "openings": None,
        "skills": ["Content Marketing"],
        "contacts": ["menghongpor@gmail.com"],
        "extra_details": "6 months internship in Phnom Penh, Cambodia ($100/month).",
    }
    with (
        patch.object(tg_parse_mod, "get_telegram_ai_mode", return_value="ai_full"),
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(tg_parse_mod, "extract_telegram_job_with_vision", return_value=mock_vision),
    ):
        parsed_v = tg_parse(raw)
    values_v = normalize(parsed_v, raw)
    assert validate_job_values(values_v) is values_v
    assert values_v["salary_min"] == 100.0
    assert "Phnom Penh" in values_v["location"]


def test_short_english_cbjobopportunity_real_jobs_are_rescued_with_null_optionals():
    posts = [
        (
            "525",
            "Feynman Cambodia is seeking an enthusiastic and qualified IELTS Teacher to join our team. "
            "APPLY NOW Tel: 017577105 Email: hr@feynmancambodia.com",
            "IELTS Teacher",
            "Feynman Cambodia",
        ),
        (
            "523",
            "Golden Tower urgently seeks a Chinese speaking Operations & Admin to join our growing team! "
            "Apply Now Tel: 0887021732 Email: hr@goldentower.com.kh",
            "Chinese speaking Operations & Admin",
            "Golden Tower",
        ),
        (
            "515",
            "VTECH Software Development is hiring an AI Script Editor to join our team! "
            "Apply Now Tel: 012345678 Email: jobs@vtech.com.kh",
            "AI Script Editor",
            "VTECH Software Development",
        ),
    ]
    for ext_id, text, expected_title, expected_company in posts:
        raw = _make_raw(text, ext_id=ext_id)
        with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
            parsed = tg_parse(raw)
        values = normalize(parsed, raw)
        assert validate_job_values(values) is values
        assert expected_title.lower() in values["title"].lower()
        assert values["company"] == expected_company
        assert values["salary_min"] is None
        assert values["deadline"] is None


def test_lesso_cambodia_generic_khmer_headline_rejected_in_rule_mode_and_rescued_by_hybrid_vision():
    lesso_text = """
📣LESSO CAMBODIA កំពុងជ្រើសរើសបុគ្គលិក

អត្ថប្រយោជន៍ទទួលបាន
✅បំណាច់ឆ្នាំ១៨ថ្ងៃ
✅លុយអតីតភាព៦ខែបើកម្ដង
✅រ៉ាប់រងគ្រោះថ្នាក់ការងារ(បសស)

📩ដាក់ពាក្យតាមរយៈ:
💬 តេលេក្រាម: 0969527515
📍 ទីតាំងរោងចក្រ: ផ្លូវជាតិលេខ៤ គីឡូម៉ែត្រលេខ២៣ ភូមិព្រៃរកា ឃុំឆក់ឈើនាង ស្រុកអង្គស្នួល ខេត្តកណ្ដាល
Chinese Channel: @CamboJobchinese | Explore Jobs: www.cambojob.com
"""
    raw = _make_raw(
        lesso_text,
        source_name="@CBjobopportunity",
        ext_id="20971",
        image_url="https://cdn.example.com/lesso_poster.jpg",
    )

    # 1. Without Vision (text-only): rejects generic headline because role title is ONLY in the poster image
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc:
            tg_parse(raw)
        assert exc.value.reason == "missing_job_title"

    # 2. With Hybrid Vision reading the Khmer poster image: rescues full structured job!
    mock_vision = {
        "is_job": True,
        "title": "ផ្នែកលក់ប្រចាំខេត្ត (Provincial Sales)",
        "company": "LESSO CAMBODIA",
        "location": "Kandal",
        "salary": None,
        "deadline": None,
        "job_type": "full_time",
        "openings": 6,
        "skills": ["Sales"],
        "contacts": ["0969527515"],
        "extra_details": (
            "ជ្រើសរើសសម្រាប់ខេត្ត៖ កំពង់ស្ពឺ ១នាក់, កំពង់ធំ ១នាក់, ត្បូងឃ្មុំ ១នាក់, "
            "កំពង់ចាម ១នាក់, ស្វាយរៀង ១នាក់, ក្រចេះ ១នាក់"
        ),
    }
    with (
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(tg_parse_mod, "extract_telegram_job_with_vision", return_value=mock_vision),
    ):
        parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert "ផ្នែកលក់ប្រចាំខេត្ត" in values["title"]
    assert values["company"] == "LESSO CAMBODIA"
    assert values["openings"] == 6
    assert values["apply_phone"] == "0969527515"
    assert values["apply_telegram"] is None  # @CamboJobchinese promo excluded!
    assert values["salary_min"] is None


@pytest.mark.parametrize(
    "text",
    [
        "ASEAN Youth Exchange Program 2026 in Tokyo — Fully funded cultural exchange for Cambodian students. Deadline: May 15, 2026. Apply: https://opportunityforcambodia.com/exchange",
        "YSEALI Academic Fellowship 2026 — 5-week leadership fellowship in the United States. Who can apply: Cambodian youth 18-25. Apply: https://opportunityforcambodia.com/yseali",
        "National Business Plan Competition 2026 — Win $2,000 prize! Open to university teams. Deadline: June 1, 2026. Register: https://example.com/compete",
        "សិក្ខាសាលាឥតគិតថ្លៃ ២ ថ្ងៃ (Free 2-Day Workshop on Digital Marketing) — Register now via https://example.com/workshop",
    ],
)
def test_non_job_youth_opportunities_are_rejected(text):
    raw = _make_raw(text, source_name="@opportunityforcambodia", ext_id="9100")
    with pytest.raises(NotAJob) as exc:
        tg_parse(raw)
    assert exc.value.reason == "non_job_opportunity"


def test_real_workshop_technician_job_is_not_falsely_rejected():
    text = """
Position: Workshop Technician (Automotive)
Company: RMA Cambodia
Location: Phnom Penh
Requirements: 2+ years experience in vehicle maintenance, technical diploma.
Salary: $500 - $700 / month, Full-time.
Apply via email: hr@rmagroup.net or Tel: 012 888 999
"""
    raw = _make_raw(text, ext_id="9101")
    parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert "Workshop Technician" in values["title"]


def test_telegram_vision_prefers_qwen_27b_and_falls_back_to_gemini():
    from app.pipeline.tools import telegram_vision as tv

    qwen_payload = {
        "is_job": True,
        "title": "ផ្នែកលក់ប្រចាំខេត្ត",
        "company": "LESSO CAMBODIA",
        "openings": 6,
    }
    gemini_payload = {
        "is_job": True,
        "title": "Provincial Sales Executive",
        "company": "LESSO CAMBODIA",
        "openings": 6,
    }

    # 1. Qwen 27B primary succeeds -> Gemini is NOT called
    with (
        patch.object(tv, "get_telegram_ai_mode", return_value="hybrid"),
        patch.object(tv, "is_openai_compatible_configured", return_value=True),
        patch.object(tv, "_download_image_b64", return_value=("image/jpeg", "ZmFrZQ==")),
        patch.object(tv, "generate_qwen_vision_json", return_value=qwen_payload) as mock_qwen,
        patch.object(tv, "_call_gemini_vision", return_value=gemini_payload) as mock_gemini,
    ):
        out = tv.extract_telegram_job_with_vision("LESSO hiring", "https://cdn.example.com/lesso.jpg")
        assert out == qwen_payload
        mock_qwen.assert_called_once()
        mock_gemini.assert_not_called()

    # 2. Qwen 27B fails (None) -> automatically falls back to Gemini Flash Vision
    with (
        patch.object(tv, "get_telegram_ai_mode", return_value="hybrid"),
        patch.object(tv, "is_openai_compatible_configured", return_value=True),
        patch.object(tv, "_download_image_b64", return_value=("image/jpeg", "ZmFrZQ==")),
        patch.object(tv, "generate_qwen_vision_json", return_value=None),
        patch.object(tv, "_call_gemini_vision", return_value=gemini_payload) as mock_gemini_fb,
    ):
        out_fb = tv.extract_telegram_job_with_vision("LESSO hiring", "https://cdn.example.com/lesso.jpg")
        assert out_fb == gemini_payload
        mock_gemini_fb.assert_called_once()


def test_chip_mong_generic_hiring_banner_triggers_hybrid_vision_and_rejects_without_vision():
    text = """
📣 WE'RE HIRING | CHIP MONG SUPERMARKET
Ready for a new career opportunity? Join our growing team and make an impact with Chip Mong Supermarket!
📩 Send your CV to:
📱 Email: khengchong.tho@chipmong.com
📲 Telegram: 096 806 0530 / https://t.me/kheng_chong
🔔 Channel: https://t.me/cmsmcareers
💼 LinkedIn: https://shorturl.at/fot1X
"""
    raw = _make_raw(
        text,
        source_name="@cmsmcareers",
        ext_id="454",
        image_url="https://cdn.example.com/cmsm_454.jpg",
    )

    # 1. Without Vision (rule/offline mode): must NOT pick "WE'RE HIRING | CHIP MONG SUPERMARKET" as a fake title
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc:
            tg_parse(raw)
        assert exc.value.reason == "missing_job_title"

    # 2. With Hybrid Vision enabled: triggers Vision automatically and extracts real roles from the poster
    mock_vision = {
        "is_job": True,
        "title": "Supervisor, Wholesale & 5 Other Positions",
        "company": "Chip Mong Supermarket",
        "location": None,
        "salary": None,
        "contacts": ["khengchong.tho@chipmong.com", "096 806 0530"],
        "extra_details": (
            "Open Positions: 1. Supervisor, Wholesale; 2. Buyer, Merchandise; "
            "3. Specialist, Branding & Event; 4. Specialist, Digital Marketing; "
            "5. Officer, Performance & Incentive; 6. Officer, Quality Assurance."
        ),
    }
    with (
        patch.object(tg_parse_mod, "get_telegram_ai_mode", return_value="hybrid"),
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(
            tg_parse_mod,
            "extract_telegram_job_with_vision",
            return_value=mock_vision,
        ) as mock_vis,
    ):
        parsed = tg_parse(raw)

    mock_vis.assert_called_once()
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert values["title"] == "Supervisor, Wholesale & 5 Other Positions"
    assert values["company"] == "Chip Mong Supermarket"
    assert values["apply_email"] == "khengchong.tho@chipmong.com"
    assert "Officer, Quality Assurance" in values["description"]


def test_generic_hr_teasers_and_social_follow_captions_never_become_fake_titles():
    cases = [
        (
            "@cmsmcareers",
            "450",
            "💜 YOUR NEXT CAREER OPPORTUNITY STARTS HERE!\n"
            "Chip Mong Consumer Goods is looking for passionate and driven professionals to join our Trade Marketing team!\n"
            "Email: youkhim.tea@chipmong.com",
        ),
        (
            "@cmsmcareers",
            "451",
            "📢 WE'RE HIRING | CHIP MONG SUPERMARKET\n"
            "Ready to take the next step in your career? Join our team and grow with Chip Mong Supermarket!\n"
            "Email: khengchong.tho@chipmong.com",
        ),
        (
            "@lolccareers",
            "846",
            "Job Opportunities at LOLC (Cambodia) Plc.\n"
            "Follow LOLC Careers on our official social media channels to stay updated on the latest job opportunities.\n"
            "🔹 Website: https://www.lolc.com.kh",
        ),
    ]
    for channel, ext_id, text in cases:
        raw = _make_raw(
            text,
            source_name=channel,
            ext_id=ext_id,
            image_url=f"https://cdn.example.com/{ext_id}.jpg",
        )
        # Without Vision: strictly rejected (never leaks "Driven Professionals" or "Ready to take the next step...")
        with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
            with pytest.raises(NotAJob) as exc:
                tg_parse(raw)
            assert exc.value.reason == "missing_job_title"



