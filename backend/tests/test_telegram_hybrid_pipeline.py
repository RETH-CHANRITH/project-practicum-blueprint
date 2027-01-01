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
        "[ACTSmart Incubation Cohort 3: Smart — Opportunity for Cambodia]\nStartup incubation program offering $8,000 seed grant in Phnom Penh. Apply: https://opportunityforcambodia.com/actsmart",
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
    tv.reset_gemini_vision_cooldowns()
    try:
        with (
            patch.object(tv.settings, "RAG_LLM_PROVIDER", "auto"),
            patch.object(tv.settings, "RAG_LLM_MODEL", "qwen/qwen3.8-27b"),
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
        tv.reset_gemini_vision_cooldowns()
        with (
            patch.object(tv.settings, "RAG_LLM_PROVIDER", "auto"),
            patch.object(tv.settings, "RAG_LLM_MODEL", "qwen/qwen3.8-27b"),
            patch.object(tv, "get_telegram_ai_mode", return_value="hybrid"),
            patch.object(tv, "is_openai_compatible_configured", return_value=True),
            patch.object(tv, "_download_image_b64", return_value=("image/jpeg", "ZmFrZQ==")),
            patch.object(tv, "generate_qwen_vision_json", return_value=None),
            patch.object(tv, "_call_gemini_vision", return_value=gemini_payload) as mock_gemini_fb,
        ):
            out_fb = tv.extract_telegram_job_with_vision("LESSO hiring", "https://cdn.example.com/lesso.jpg")
            assert out_fb == gemini_payload
            mock_gemini_fb.assert_called_once()
    finally:
        tv.reset_gemini_vision_cooldowns()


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


def test_docx_extractor_reads_real_jd_and_skips_blank_application_form():
    import io
    import zipfile
    from app.pipeline.tools.document_extractor import (
        extract_docx_bytes,
        is_blank_application_form,
    )

    def _make_docx(paragraphs: list[str]) -> bytes:
        body = "".join(
            f"<w:p><w:r><w:t>{p}</w:t></w:r></w:p>" for p in paragraphs
        )
        xml = (
            '<?xml version="1.0" encoding="UTF-8"?>'
            '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
            f"<w:body>{body}</w:body></w:document>"
        )
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w") as zf:
            zf.writestr("word/document.xml", xml.encode("utf-8"))
        return buf.getvalue()

    # 1. Real bilingual JD .docx -> extracted cleanly & NOT flagged as blank form
    jd_bytes = _make_docx([
        "Job Description: Software Engineer (Backend)",
        "Responsibilities: Build FastAPI microservices and PostgreSQL pipelines.",
        "Requirements: Bachelor degree in CS, 2+ years Python experience.",
        "Salary: $900 - $1,300 / month, Full-time, Phnom Penh.",
    ])
    jd_text = extract_docx_bytes(jd_bytes)
    assert "Build FastAPI microservices" in jd_text
    assert is_blank_application_form(jd_text, "https://example.com/jd.docx") is False

    # 2. Blank Khmer application form (like LOLC hrd-007-.docx) -> detected & skipped!
    blank_bytes = _make_docx([
        "ព្រះរាជាណាចក្រកម្ពុជា ពាក្យសុំចូលបម្រើការងារ",
        "ឈ្មោះ ៖ .................... ភេទ ៖ ............",
        "ថ្ងៃខែឆ្នាំកំណើត ៖ ......... ខែ............. ឆ្នាំ...........",
        "ទីកន្លែងកំណើត ៖ ភូមិ ............ ឃុំ ............",
    ])
    blank_text = extract_docx_bytes(blank_bytes)
    assert is_blank_application_form(blank_text, "https://www.lolc.com.kh/storage/documents/hrd-007-.docx") is True


def test_short_caption_with_title_and_poster_triggers_hybrid_vision_for_missing_details():
    """Post has a real title in caption, but requirements/salary live inside the poster image."""
    text = (
        "Position: Life Consultant\n"
        "Company: AIA Cambodia\n"
        "Apply now: hr@aia.com.kh"
    )
    raw = _make_raw(
        text,
        source_name="@JobNetCambodia",
        ext_id="9201",
        image_url="https://cdn.example.com/aia_poster.jpg",
    )
    mock_vision = {
        "is_job": True,
        "title": "Life Consultant",
        "company": "AIA Cambodia",
        "location": "Phnom Penh",
        "salary": "$600 - $1,000",
        "job_type": "full_time",
        "skills": ["Sales", "Customer Service"],
        "contacts": ["hr@aia.com.kh"],
        "extra_details": "Responsibilities: Advise clients on insurance plans. Requirements: Bachelor degree, strong communication.",
    }
    with (
        patch.object(tg_parse_mod, "get_telegram_ai_mode", return_value="hybrid"),
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(tg_parse_mod, "extract_telegram_job_with_vision", return_value=mock_vision) as mock_vis,
    ):
        parsed = tg_parse(raw)

    mock_vis.assert_called_once()
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert values["title"] == "Life Consultant"
    assert values["salary_min"] == 600.0
    assert "Phnom Penh" in values["location"]


def test_attached_google_doc_and_scanned_pdf_rescue_short_telegram_posts():
    # 1. Google Doc JD attached to short caption -> rescues full requirements & passes Stage 3c
    text_gdoc = (
        "Position: Career Center Intern\n"
        "Company: Svay Rieng University\n"
        "Read full JD: https://docs.google.com/document/d/1QpwuLpcCOroDyUe5VL0-OmXLxcCmdyggEPwgNqVnR54/edit\n"
        "Email: career@sru.edu.kh"
    )
    raw_gdoc = _make_raw(text_gdoc, source_name="@internshipscambodia", ext_id="9202")
    mock_doc_res = {
        "kind": "gdoc",
        "text": (
            "Career Center Internship Job Description\n"
            "Responsibilities: Assist students with CV preparation and career workshops.\n"
            "Requirements: Year 3 or Year 4 university student, strong Khmer and English.\n"
            "Location: Svay Rieng, Full-time internship."
        ),
        "pdf_b64": None,
        "skipped_reason": None,
    }
    with (
        patch.object(tg_parse_mod, "is_document_extraction_enabled", return_value=True),
        patch.object(tg_parse_mod, "extract_document_content", return_value=mock_doc_res),
    ):
        parsed = tg_parse(raw_gdoc)
    values = normalize(parsed, raw_gdoc)
    assert validate_job_values(values) is values
    assert "[Attached Job Document]" in values["description"]
    assert "Svay Rieng" in values["location"]

    # 2. Scanned PDF JD link -> falls back to Gemini native PDF Vision cleanly
    text_pdf = (
        "Company: Wing Bank\n"
        "Full job announcement PDF: https://wingbank.com.kh/jobs/devops_jd.pdf\n"
        "Email: jobs@wingbank.com.kh"
    )
    raw_pdf = _make_raw(text_pdf, source_name="@camhrjobs", ext_id="9203")
    mock_pdf_doc = {"kind": "pdf", "text": "", "pdf_b64": "JVBERi0xLjQ=", "skipped_reason": None}
    mock_pdf_vision = {
        "is_job": True,
        "title": "DevOps Engineer",
        "company": "Wing Bank",
        "location": "Phnom Penh",
        "salary": "$1,500 - $2,200",
        "job_type": "full_time",
        "skills": ["Docker", "Kubernetes", "Linux"],
        "contacts": ["jobs@wingbank.com.kh"],
        "extra_details": "Responsibilities: Maintain CI/CD pipelines. Requirements: 3+ years DevOps experience.",
    }
    with (
        patch.object(tg_parse_mod, "is_document_extraction_enabled", return_value=True),
        patch.object(tg_parse_mod, "extract_document_content", return_value=mock_pdf_doc),
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(tg_parse_mod, "extract_telegram_job_from_pdf_b64", return_value=mock_pdf_vision) as mock_pdf_fn,
    ):
        parsed_pdf = tg_parse(raw_pdf)
    mock_pdf_fn.assert_called_once()
    values_pdf = normalize(parsed_pdf, raw_pdf)
    assert validate_job_values(values_pdf) is values_pdf
    assert values_pdf["title"] == "DevOps Engineer"
    assert values_pdf["salary_min"] == 1500.0


def test_multi_slide_poster_carousel_falls_back_to_second_slide_and_ceremony_rejected():
    from app.pipeline.tools import telegram_vision as tv

    # 1. Multi-slide poster: slide #1 is cover banner (no title), slide #2 has actual role
    slide1 = {"is_job": True, "title": None, "company": "Chip Mong"}
    slide2 = {"is_job": True, "title": "Accountant", "company": "Chip Mong", "location": "Phnom Penh"}
    with (
        patch.object(tv, "is_telegram_vision_available", return_value=True),
        patch.object(tv, "_extract_single_poster", side_effect=[slide1, slide2]) as mock_single,
    ):
        out = tv.extract_telegram_job_with_vision(
            "WE'RE HIRING",
            image_urls=["https://cdn.example.com/slide1.jpg", "https://cdn.example.com/slide2.jpg"],
        )
    assert mock_single.call_count == 2
    assert out["title"] == "Accountant"

    # 2. Grand opening celebration album (no hiring signal, no contact) -> rejected immediately
    ceremony_raw = _make_raw(
        "🎉 អបអរសាទរក្នុងឱកាសដ៏វិសេសវិសាលនៃពិធីបើកសម្ពោធជាផ្លូវការផ្សារជីប ម៉ុង សាខាទី២០!",
        source_name="@cmsmcareers",
        ext_id="9204",
        image_url="https://cdn.example.com/opening.jpg",
    )
    with pytest.raises(NotAJob) as exc:
        tg_parse(ceremony_raw)
    assert exc.value.reason == "non_job_announcement"


def test_jobnet_khmer_inline_hiring_format_rescued_deterministically():
    text = (
        "True Money Cambodia កំពុងត្រូវការជ្រើស Lead Database Administrator "
        "ឱកាសការងារពេញម៉ោង ប្រាក់ខែល្អ លក្ខខណ្ឌ: បរិញ្ញាបត្រ IT និងបទពិសោធន៍ ៣ ឆ្នាំ។\n"
        "ទីតាំង: ភ្នំពេញ\n"
        "ដាក់ពាក្យតាមរយៈ: https://www.jobnet.com.kh/jobs/lead-database-administrator-12345"
    )
    raw = _make_raw(text, source_name="@JobNetCambodia", ext_id="2480")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert values["title"] == "Lead Database Administrator"
    assert values["company"] == "True Money Cambodia"
    assert "Phnom Penh" in values["location"]

    # Vorasak Trading inline Khmer staff hiring + specific role
    text2 = (
        "📣 Vorasak Trading កំពុងជ្រើសរើសបុគ្គលិក ផ្នែកលក់ខាងក្រៅ\n"
        "ប្រាក់ខែ: $350 - $500 / ខែ, ពេញម៉ោង\n"
        "ទីតាំង: ភ្នំពេញ\n"
        "តេលេក្រាម: 012 345 678"
    )
    raw2 = _make_raw(text2, source_name="@CBjobopportunity", ext_id="21010")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        parsed2 = tg_parse(raw2)
    values2 = normalize(parsed2, raw2)
    assert validate_job_values(values2) is values2
    assert values2["title"] == "ផ្នែកលក់ខាងក្រៅ"
    assert values2["company"] == "Vorasak Trading"
    assert "Phnom Penh" in values2["location"]


def test_o4c_bracket_header_extracts_role_and_company_and_rejects_youth_program():
    # 1. Real O4C internship post -> extracts role & company cleanly, never uses "Format: ..." as title
    real_o4c = (
        "[Field Communications & Multimedia Intern: WWF-Cambodia — Opportunity for Cambodia]\n"
        "Format: Part-Time Internship\n"
        "Location: Phnom Penh\n"
        "Responsibilities: Produce photo and video stories supporting conservation projects.\n"
        "Requirements: University student or fresh graduate in Media or Communications.\n"
        "Apply: https://opportunityforcambodia.com/opportunities/wwf-intern"
    )
    raw = _make_raw(real_o4c, source_name="@opportunityforcambodia", ext_id="213")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert values["title"] == "Field Communications & Multimedia Intern"
    assert values["company"] == "WWF-Cambodia"
    assert values["job_type"] == "internship"
    assert not values["title"].lower().startswith("format:")

    # 2. Youth Program format -> rejected cleanly
    youth_o4c = (
        "[Youth Leadership Fellowship: The NGO Forum on Cambodia — Opportunity for Cambodia]\n"
        "Format: Youth Program\n"
        "Location: Cambodia\n"
        "Apply: https://opportunityforcambodia.com/opportunities/ngo-youth"
    )
    raw_youth = _make_raw(youth_o4c, source_name="@opportunityforcambodia", ext_id="214")
    with pytest.raises(NotAJob) as exc_y:
        tg_parse(raw_youth)
    assert exc_y.value.reason == "non_job_opportunity"

    # 3. Category digest -> rejected cleanly
    digest_o4c = (
        "[Jobs With Impact — Opportunity for Cambodia]\n"
        "Weekly roundup of NGO roles across Cambodia.\n"
        "https://opportunityforcambodia.com/jobs"
    )
    raw_digest = _make_raw(digest_o4c, source_name="@opportunityforcambodia", ext_id="216")
    with pytest.raises(NotAJob) as exc_d:
        tg_parse(raw_digest)
    assert exc_d.value.reason == "non_job_opportunity"


def test_junk_titles_marketing_sentences_and_bogus_locations_are_cleaned():
    from app.pipeline.normalize import normalize_location_value

    # 1. Bare domain & Khmer attachment notice cannot become titles (both Stage 2 & Stage 3c)
    for bad_text in (
        "JobNet.com.kh\nApply via email: jobs@jobnet.com.kh\nFull-time, Bachelor degree, $500/month.",
        "សម្រាប់ព័ត៌មានលម្អិត សូមមើលឯកសារភ្ជាប់មកជាមួយ។\nApply: hr@example.com\nFull-time, $400/month, Bachelor degree.",
    ):
        raw = _make_raw(bad_text, source_name="@JobNetCambodia", ext_id="9300")
        with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
            with pytest.raises(NotAJob) as exc:
                tg_parse(raw)
            assert exc.value.reason == "missing_job_title"

    for bad_title in (
        "JobNet.com.kh",
        "Format: Internship",
        "សម្រាប់ព័ត៌មានលម្អិត សូមមើលឯកសារភ្ជាប់មកជាមួយ។",
        "ផ្តល់ជូននូវឱកាសការងារថ្មីៗទាំងអស់ នៅលើគេហទំព័រតែមួយ។",
        "សូមចុច Like និង Follow ផេក ដើម្បីទទួលបានព័ត៌មានអំពីឱកាសការងារនៅ អិលអូអិលស៊ី បានឆាប់រហ័ស",
    ):
        with pytest.raises(NotAJob) as exc_v:
            validate_job_values(
                {
                    "title": bad_title,
                    "company": "Acme Cambodia",
                    "description": "Full-time position in Phnom Penh. Requirements: Bachelor degree, 2 years experience. Salary $500.",
                    "apply_email": "hr@acme.com",
                }
            )
        assert exc_v.value.reason == "incomplete:invalid_title"

    # 2. Long marketing sentence "strong retail leaders who are passionate..." -> rejected without Vision
    marketing = (
        "Chip Mong Supermarket is looking for strong retail leaders who are passionate about "
        "operational excellence, team development, and driving business performance across multiple stores.\n"
        "Email: hr@chipmong.com"
    )
    raw_m = _make_raw(marketing, source_name="@cmsmcareers", ext_id="455", image_url="https://cdn.example.com/455.jpg")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc_m:
            tg_parse(raw_m)
        assert exc_m.value.reason == "missing_job_title"

    # 3. Pass 2 trims "to lead operations..." -> clean "General Manager"
    clean_gm = (
        "BYD Khiev Auto is seeking a General Manager to lead operations across our 3 showrooms in Phnom Penh.\n"
        "Requirements: 5+ years automotive management experience, Full-time.\n"
        "Apply: hr@bydkhiev.com"
    )
    raw_gm = _make_raw(clean_gm, source_name="@CBjobopportunity", ext_id="9301")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        parsed_gm = tg_parse(raw_gm)
    assert parsed_gm.title == "General Manager"
    assert parsed_gm.company == "BYD Khiev Auto"

    # 4. Bogus locations ("Google Maps", "Location: Cambodia", "Address: ...") cleaned properly
    assert normalize_location_value("Google Maps") == ("", None)
    assert normalize_location_value("https://maps.app.goo.gl/abc") == ("", None)
    assert normalize_location_value("Location: Cambodia") == ("Cambodia", "Cambodia")
    assert normalize_location_value("Address: BYD Cambodia, City Mall on Road 217 (1F)") == (
        "BYD Cambodia, City Mall on Road 217 (1F)",
        "BYD Cambodia, City Mall on Road 217 (1F)",
    )


def test_qwen_openai_compatible_429_activates_cooldown_circuit_breaker():
    from unittest.mock import MagicMock
    from app.services import rag_llm_client as rlc

    rlc.reset_openai_cooldown()
    resp_429 = MagicMock(status_code=429)
    try:
        with (
            patch.object(rlc, "_resolve_openai_compatible_url", return_value="https://api.groq.com/openai/v1/chat/completions"),
            patch("app.services.rag_llm_client.requests.post", return_value=resp_429) as mock_post,
        ):
            assert rlc.generate_qwen_vision_json("prompt", "caption", "ZmFrZQ==") is None
            assert rlc.generate_qwen_vision_json("prompt", "caption", "ZmFrZQ==") is None
            assert rlc.generate_qwen_json("prompt") is None
            assert mock_post.call_count == 1
    finally:
        rlc.reset_openai_cooldown()


def test_gemini_vision_rotates_to_fallback_model_on_429_and_caches_per_model_cooldown():
    from unittest.mock import MagicMock
    from app.pipeline.tools import telegram_vision as tv
    from app.services import gemini_client as gc

    tv.reset_gemini_vision_cooldowns()
    resp_429 = MagicMock(status_code=429)
    resp_200 = MagicMock(status_code=200)
    resp_200.json.return_value = {
        "candidates": [
            {"content": {"parts": [{"text": '{"is_job": true, "title": "Supervisor, Wholesale", "company": "Chip Mong Supermarket"}'}]}}
        ]
    }
    try:
        with (
            patch.object(tv, "_is_gemini_vision_ready", return_value=True),
            patch.object(gc, "get_gemini_config", return_value=(True, "fake-key", "gemini-3-flash-preview")),
            patch("requests.post", side_effect=[resp_429, resp_200, resp_200]) as mock_post,
        ):
            # Call 1: primary returns 429 -> automatically fails over to gemini-3.5-flash-lite and succeeds!
            res1 = tv._call_gemini_vision("WE'RE HIRING", ("image/jpeg", "ZmFrZQ=="), timeout=10)
            assert res1 is not None and res1["title"] == "Supervisor, Wholesale"
            assert mock_post.call_count == 2
            assert "gemini-3-flash-preview" in mock_post.call_args_list[0].args[0]
            assert "gemini-3.5-flash-lite" in mock_post.call_args_list[1].args[0]

            # Call 2: primary is skipped automatically (in cooldown), goes straight to gemini-3.5-flash-lite!
            res2 = tv._call_gemini_vision("WE'RE HIRING", ("image/jpeg", "ZmFrZQ=="), timeout=10)
            assert res2 is not None and res2["title"] == "Supervisor, Wholesale"
            assert mock_post.call_count == 3
            assert "gemini-3.5-flash-lite" in mock_post.call_args_list[2].args[0]
    finally:
        tv.reset_gemini_vision_cooldowns()


def test_ssrf_guard_blocks_internal_and_metadata_urls_and_allows_public_https():
    from app.pipeline.tools import document_extractor as de
    from app.pipeline.tools import telegram_vision as tv
    from app.pipeline.tools import url_safety as us

    blocked_urls = [
        "http://127.0.0.1:8000/api/v1/jobs",
        "http://localhost/admin",
        "http://[::1]/secret",
        "http://169.254.169.254/latest/meta-data/",
        "http://10.0.0.1/internal.pdf",
        "http://192.168.1.10/jd.docx",
        "http://172.16.0.5/poster.jpg",
        "http://metadata.google.internal/computeMetadata/v1/",
        "http://user:pass@example.com/jd.pdf",
        "file:///etc/passwd",
        "ftp://example.com/jd.pdf",
    ]
    for bad in blocked_urls:
        assert us.is_safe_public_url(bad) is False, f"Expected SSRF guard to block {bad}"

    # Document extractor & Vision image downloader refuse internal URLs without network calls
    doc_res = de.extract_document_content("http://169.254.169.254/latest/meta-data/iam.pdf")
    assert doc_res["skipped_reason"] == "blocked_unsafe_url"
    assert tv._download_image_b64("http://127.0.0.1:8000/poster.jpg", timeout=5) is None

    # Public hostname resolving to a real public IP passes (DNS mocked so test is 100% offline)
    fake_public_dns = [(2, 1, 6, "", ("149.154.167.99", 443))]
    with patch.object(us.socket, "getaddrinfo", return_value=fake_public_dns):
        assert us.is_safe_public_url("https://cdn4.cdn-telegram.org/file/poster.jpg") is True

    # DNS rebinding to a private IP is blocked too
    fake_private_dns = [(2, 1, 6, "", ("10.0.0.42", 443))]
    with patch.object(us.socket, "getaddrinfo", return_value=fake_private_dns):
        assert us.is_safe_public_url("https://rebind.example.com/poster.jpg") is False


def test_docx_extractor_preserves_paragraphs_and_table_rows_in_reading_order():
    import io
    import zipfile
    from app.pipeline.tools.document_extractor import extract_docx_bytes

    xml = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        "<w:body>"
        "<w:p><w:r><w:t>ABA Bank — Job Announcement</w:t></w:r></w:p>"
        "<w:tbl>"
        "<w:tr>"
        "<w:tc><w:p><w:r><w:t>Position</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>Location</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>Salary</w:t></w:r></w:p></w:tc>"
        "</w:tr>"
        "<w:tr>"
        "<w:tc><w:p><w:r><w:t>Senior Flutter Developer</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>ភ្នំពេញ (Phnom Penh)</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>$1,500 - $2,200</w:t></w:r></w:p></w:tc>"
        "</w:tr>"
        "</w:tbl>"
        "<w:p><w:r><w:t>Apply via email: careers@ababank.com</w:t></w:r></w:p>"
        "</w:body></w:document>"
    )
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        zf.writestr("word/document.xml", xml.encode("utf-8"))

    extracted = extract_docx_bytes(buf.getvalue())
    lines = extracted.splitlines()
    assert lines[0] == "ABA Bank — Job Announcement"
    assert lines[1] == "Position | Location | Salary"
    assert lines[2] == "Senior Flutter Developer | ភ្នំពេញ (Phnom Penh) | $1,500 - $2,200"
    assert lines[3] == "Apply via email: careers@ababank.com"


def test_spec05_image_only_poster_rescued_by_vision_and_rejected_without_vision():
    raw = _make_raw(
        "[image only]",
        source_name="@CBjobopportunity",
        ext_id="9405",
        image_url="https://cdn.example.com/poster_only.jpg",
        has_image=True,
    )
    # 1. Without Vision -> strictly rejected with explicit "image only" reason
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc:
            tg_parse(raw)
        assert exc.value.reason == "image only"

    # 2. With Vision -> rescues full vacancy cleanly from poster image
    mock_vision = {
        "is_job": True,
        "title": "Graphic Designer",
        "company": "Brown Coffee Cambodia",
        "location": "Phnom Penh",
        "salary": "$500 - $700",
        "job_type": "full_time",
        "skills": ["Photoshop", "Illustrator"],
        "contacts": ["hr@browncoffee.com.kh"],
        "extra_details": "Responsibilities: Design marketing posters. Requirements: 1+ year experience.",
    }
    with (
        patch.object(tg_parse_mod, "get_telegram_ai_mode", return_value="hybrid"),
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(tg_parse_mod, "extract_telegram_job_with_vision", return_value=mock_vision),
    ):
        parsed = tg_parse(raw)
    values = normalize(parsed, raw)
    assert validate_job_values(values) is values
    assert values["title"] == "Graphic Designer"
    assert values["company"] == "Brown Coffee Cambodia"
    assert values["salary_min"] == 500.0


def test_spec08_pdf_with_selectable_text_extracts_jd_and_skips_blank_pdf():
    from app.pipeline.tools import document_extractor as de

    fake_pdf = b"%PDF-1.4 fake selectable pdf bytes"
    jd_text = (
        "Job Title: Data Analyst\n"
        "Company: Smart Axiata\n"
        "Responsibilities: Build SQL dashboards and KPI reports.\n"
        "Requirements: Bachelor degree in Statistics or CS, 2 years SQL experience.\n"
        "Location: Phnom Penh, Full-time."
    )
    with (
        patch.object(de, "is_safe_public_url", return_value=True),
        patch.object(de, "_download_bytes", return_value=("application/pdf", fake_pdf)),
        patch.object(de, "extract_pdf_bytes_text", return_value=jd_text),
    ):
        res = de.extract_document_content("https://example.com/data_analyst_jd.pdf")
    assert res["kind"] == "pdf"
    assert "Build SQL dashboards" in res["text"]
    assert res["pdf_b64"] is None  # No Vision call needed when selectable text exists!
    assert res["skipped_reason"] is None

    # Blank PDF application form -> skipped cleanly
    blank_pdf_text = (
        "ពាក្យសុំចូលបម្រើការងារ\n"
        "ឈ្មោះ ៖ ................ ថ្ងៃខែឆ្នាំកំណើត ៖ ..........\n"
        "ទីកន្លែងកំណើត ៖ ............. លេខទូរសព្ទ ៖ ............"
    )
    with (
        patch.object(de, "is_safe_public_url", return_value=True),
        patch.object(de, "_download_bytes", return_value=("application/pdf", fake_pdf)),
        patch.object(de, "extract_pdf_bytes_text", return_value=blank_pdf_text),
    ):
        res_blank = de.extract_document_content("https://example.com/application_form.pdf")
    assert res_blank["text"] == ""
    assert res_blank["skipped_reason"] == "blank_application_form"


def test_spec10_google_docs_private_or_inaccessible_link_handled_gracefully():
    from app.pipeline.tools import document_extractor as de

    # Google returns a text/html sign-in page for private/restricted Google Docs
    with (
        patch.object(de, "is_safe_public_url", return_value=True),
        patch.object(de, "_download_bytes", return_value=("text/html", b"<html>Sign in - Google Accounts</html>")),
    ):
        res = de.extract_document_content(
            "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOpQrStUvWxYz/edit"
        )
    assert res["kind"] == "gdoc"
    assert res["text"] == ""
    assert res["skipped_reason"] == "private_or_unavailable"


def test_spec11_document_with_multiple_job_vacancies_extracts_all_positions():
    import io
    import zipfile
    from app.pipeline.tools.document_extractor import extract_docx_bytes

    xml = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        "<w:body>"
        "<w:p><w:r><w:t>Wing Bank — Open IT Positions (Q4)</w:t></w:r></w:p>"
        "<w:tbl>"
        "<w:tr>"
        "<w:tc><w:p><w:r><w:t>1. Backend Python Developer</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>2 positions</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>Phnom Penh</w:t></w:r></w:p></w:tc>"
        "</w:tr>"
        "<w:tr>"
        "<w:tc><w:p><w:r><w:t>2. QA Automation Engineer</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>1 position</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>Phnom Penh</w:t></w:r></w:p></w:tc>"
        "</w:tr>"
        "<w:tr>"
        "<w:tc><w:p><w:r><w:t>3. DevOps Engineer</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>1 position</w:t></w:r></w:p></w:tc>"
        "<w:tc><w:p><w:r><w:t>Hybrid</w:t></w:r></w:p></w:tc>"
        "</w:tr>"
        "</w:tbl>"
        "</w:body></w:document>"
    )
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        zf.writestr("word/document.xml", xml.encode("utf-8"))

    extracted = extract_docx_bytes(buf.getvalue())
    assert "1. Backend Python Developer | 2 positions | Phnom Penh" in extracted
    assert "2. QA Automation Engineer | 1 position | Phnom Penh" in extracted
    assert "3. DevOps Engineer | 1 position | Hybrid" in extracted


def test_spec15_missing_application_contact_and_url_is_rejected():
    # Valid title + description, but ZERO email/phone/telegram AND ZERO application/source URL
    values = {
        "title": "Senior Accountant",
        "company": "Acme Cambodia",
        "location": "Phnom Penh",
        "normalized_location": "Phnom Penh, Cambodia",
        "description": (
            "Responsibilities: Prepare monthly financial statements and tax declarations. "
            "Requirements: Bachelor degree in Accounting, 3 years experience, Full-time."
        ),
        "apply_email": None,
        "apply_phone": None,
        "apply_telegram": None,
        "application_url": None,
        "source_url": "",
    }
    with pytest.raises(NotAJob) as exc:
        validate_job_values(values)
    assert exc.value.reason == "incomplete:no_apply_channel"


def test_spec16_ai_provider_total_failure_falls_back_gracefully_without_crash():
    # 1. Complete caption + poster where BOTH Qwen & Gemini return None -> rules still succeed!
    complete_text = (
        "Position: QA Engineer\n"
        "Company: Wing Bank\n"
        "Location: Phnom Penh\n"
        "Responsibilities: Write automated API and Flutter tests.\n"
        "Requirements: 2+ years QA experience, Bachelor degree, Full-time.\n"
        "Apply: jobs@wingbank.com.kh"
    )
    raw_ok = _make_raw(complete_text, ext_id="9416", image_url="https://cdn.example.com/qa.jpg")
    with (
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(tg_parse_mod, "extract_telegram_job_with_vision", return_value=None),
    ):
        parsed = tg_parse(raw_ok)
    values = normalize(parsed, raw_ok)
    assert validate_job_values(values) is values
    assert values["title"] == "QA Engineer"

    # 2. Poster-only banner where BOTH AI providers fail (return None) -> cleanly rejected, never crashes
    banner_raw = _make_raw(
        "📣 WE'RE HIRING | CHIP MONG SUPERMARKET\nSend CV: hr@chipmong.com",
        source_name="@cmsmcareers",
        ext_id="9417",
        image_url="https://cdn.example.com/banner.jpg",
    )
    with (
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(tg_parse_mod, "extract_telegram_job_with_vision", return_value=None),
    ):
        with pytest.raises(NotAJob) as exc:
            tg_parse(banner_raw)
        assert exc.value.reason == "missing_job_title"


def test_spec17_18_dedup_merges_duplicates_but_keeps_different_roles_at_same_company(test_db):
    from app.models.models import JobListing
    from app.pipeline.run import process_pending
    from app.pipeline.sources import telegram as tg_source

    # 1. Same vacancy posted twice (1st without salary, 2nd reposted WITH salary) -> 1 JobListing, gap-filled!
    r1 = _make_raw(
        "Position: Senior Security Architect\nCompany: ABA Bank\nLocation: Phnom Penh\n"
        "Responsibilities: Design cloud and AI security architecture.\n"
        "Requirements: 5+ years cybersecurity experience, Full-time.\n"
        "Apply: careers@ababank.com",
        source_name="@ababankcareer",
        ext_id="9501",
    )
    r2 = _make_raw(
        "Position: Senior Security Architect\nCompany: ABA Bank\nLocation: Phnom Penh\n"
        "Responsibilities: Design cloud and AI security architecture.\n"
        "Requirements: 5+ years cybersecurity experience, Full-time.\n"
        "Salary: $2,500 - $3,500 / month\n"
        "Apply: careers@ababank.com",
        source_name="@CBjobopportunity",
        ext_id="9502",
    )
    # 2. Different role at the SAME company (ABA Bank) -> MUST NOT merge!
    r3 = _make_raw(
        "Position: Small Business Loan Officer\nCompany: ABA Bank\nLocation: Phnom Penh\n"
        "Responsibilities: Acquire SME loan clients and perform credit assessment.\n"
        "Requirements: Bachelor degree in Finance, 1+ year banking sales, Full-time.\n"
        "Apply: careers@ababank.com",
        source_name="@ababankcareer",
        ext_id="9503",
    )
    test_db.add_all([r1, r2, r3])
    test_db.commit()

    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        res = process_pending(test_db, [tg_source], limit=10)

    assert res["processed"] == 2
    assert res["duplicates"] == 1
    assert res["failed"] == 0

    jobs = test_db.query(JobListing).order_by(JobListing.id.asc()).all()
    assert len(jobs) == 2
    titles = {j.title for j in jobs}
    assert "Senior Security Architect" in titles
    assert "Small Business Loan Officer" in titles
    sec_job = next(j for j in jobs if j.title == "Senior Security Architect")
    loan_job = next(j for j in jobs if j.title == "Small Business Loan Officer")
    # Same canonical company_id, two distinct job rows, and salary gap-filled from duplicate repost
    assert sec_job.company_id == loan_job.company_id
    assert float(sec_job.salary_min) == 2500.0


def test_spec19_worker_retry_and_recovery_preserves_immutable_raw_text(test_db):
    from app.models.models import JobListing
    from app.pipeline.run import process_pending, reset_to_pending
    from app.pipeline.sources import telegram as tg_source

    original_text = (
        "📣 WE'RE HIRING | CHIP MONG SUPERMARKET\n"
        "Send your CV to: hr@chipmong.com"
    )
    raw = _make_raw(
        original_text,
        source_name="@cmsmcareers",
        ext_id="9601",
        image_url="https://cdn.example.com/cmsm_retry.jpg",
    )
    test_db.add(raw)
    test_db.commit()

    # Pass 1: AI unavailable -> rejected cleanly with reason, raw_text untouched
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        res1 = process_pending(test_db, [tg_source], limit=10)
    assert res1["rejected"] == 1
    test_db.refresh(raw)
    assert raw.processing_status == "rejected"
    assert raw.raw_text == original_text

    # Pass 2: Worker resets rejected row back to pending and retries once Vision recovers
    reset_count = reset_to_pending(test_db, source_platform="telegram", include_rejected=True)
    assert reset_count == 1
    mock_vision = {
        "is_job": True,
        "title": "Store Supervisor",
        "company": "Chip Mong Supermarket",
        "location": "Phnom Penh",
        "job_type": "full_time",
        "contacts": ["hr@chipmong.com"],
        "extra_details": "Responsibilities: Supervise daily store operations. Requirements: 2+ years retail management.",
    }
    with (
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(tg_parse_mod, "extract_telegram_job_with_vision", return_value=mock_vision),
    ):
        res2 = process_pending(test_db, [tg_source], limit=10)

    assert res2["processed"] == 1
    assert res2["failed"] == 0
    test_db.refresh(raw)
    assert raw.processing_status == "processed"
    assert raw.raw_text == original_text  # Immutable!
    saved_job = test_db.query(JobListing).filter(JobListing.id == raw.processed_job_id).first()
    assert saved_job is not None and saved_job.title == "Store Supervisor"


def test_spec20_sse_event_published_only_after_database_commit(test_db):
    from unittest.mock import MagicMock
    from app.api import admin as admin_api
    from app.models.models import JobListing, User
    from app.schemas.schemas import ProcessRawJobsRequest

    raw = _make_raw(
        "Position: Flutter Developer\nCompany: Codingate\nLocation: Phnom Penh\n"
        "Responsibilities: Build cross-platform Flutter mobile apps.\n"
        "Requirements: 2+ years Dart/Flutter experience, Full-time.\n"
        "Apply: jobs@codingate.com",
        source_name="@jobifyworks",
        ext_id="9701",
    )
    test_db.add(raw)
    test_db.commit()

    observed_committed_jobs: list[int] = []

    def _capture_sse(**kwargs):
        # At the exact moment SSE fires, the new JobListing MUST ALREADY be committed in DB!
        observed_committed_jobs.append(test_db.query(JobListing).count())
        return kwargs

    fake_admin = MagicMock(spec=User)
    fake_admin.id = 1
    with (
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False),
        patch.object(admin_api, "publish_admin_event", side_effect=_capture_sse) as mock_sse,
    ):
        resp = admin_api.trigger_process_raw_jobs(
            request=ProcessRawJobsRequest(limit=10, source_platform="telegram"),
            admin=fake_admin,
            db=test_db,
        )

    assert resp.processed == 1
    mock_sse.assert_called_once()
    assert observed_committed_jobs == [1]  # Job was already committed BEFORE SSE event fired!


def test_smart_vision_routing_prefers_personal_gemini_over_shared_free_and_caches_posters():
    from app.pipeline.tools import telegram_vision as tv

    tv.reset_gemini_vision_cooldowns()
    gemini_payload = {"is_job": True, "title": "Store Manager", "company": "Chip Mong Supermarket"}
    try:
        # 1. When RAG_LLM_MODEL points to a shared `:free` pool model and personal Gemini is ready,
        #    Vision skips the shared `:free` pool and calls personal Gemini FIRST!
        with (
            patch.object(tv.settings, "RAG_LLM_PROVIDER", "auto"),
            patch.object(tv.settings, "RAG_LLM_MODEL", "shared/model:free"),
            patch.object(tv, "_is_gemini_vision_ready", return_value=True),
            patch.object(tv, "is_openai_compatible_configured", return_value=True),
            patch.object(tv, "get_telegram_ai_mode", return_value="hybrid"),
            patch.object(tv, "_download_image_b64", return_value=("image/jpeg", "U0FNRV9JTUFHRQ==")),
            patch.object(tv, "_call_gemini_vision", return_value=gemini_payload) as mock_gem,
            patch.object(tv, "generate_qwen_vision_json", return_value=None) as mock_qwen,
        ):
            out1 = tv.extract_telegram_job_with_vision("WE'RE HIRING", "https://cdn.example.com/same_poster.jpg")
            assert out1 == gemini_payload
            mock_gem.assert_called_once()
            mock_qwen.assert_not_called()

            # 2. Second repost of the EXACT same poster image bytes -> served from in-memory cache (0 AI calls!)
            out2 = tv.extract_telegram_job_with_vision("WE'RE HIRING", "https://cdn.example.com/repost_same_poster.jpg")
            assert out2 == gemini_payload
            assert mock_gem.call_count == 1  # Still 1 — second call was a 0ms cache hit!
            mock_qwen.assert_not_called()
    finally:
        tv.reset_gemini_vision_cooldowns()


def test_camhr_english_colon_headers_numbered_roles_guillemets_and_khmer_urgent_headers():
    # 1. CamMed Medical Laboratory (#25954): English colon header + numbered multi-position list
    cammed = """📣 CamMed Medical Laboratory is urgently looking for:
1. Lab Technician / Senior
- Bachelor’s degree in Medical Laboratory Science, Pharmacy, Health Science or an equivalent qualification.
- Minimum 1 years of experience in a medical laboratory.
2. Sales Executive / Senior ( 2 Pax) «
- Bachelor’s degree in Business Administration, Marketing, Sales, Medical Science, or a related field.
- At least 1–2 years of experience in sales.
👉 Apply Now :
☎️ Tel: 099263626
Telegram: https://t.me/Thona_CAMMED
📩 Email : Admin@cammedlab.com
📬 Address: #150, St.271, Sangkat Boeng Salang, Khan Toul Kork, Phnom Penh.
==> More detail: https://www.camhr.com/a/company?employerId=10068896"""
    raw1 = _make_raw(cammed, source_name="@camhrjobs", ext_id="25954")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p1 = tg_parse(raw1)
    v1 = normalize(p1, raw1)
    assert validate_job_values(v1) is v1
    assert v1["company"] == "CamMed Medical Laboratory"
    assert v1["title"] == "Lab Technician / Senior & Sales Executive / Senior"
    assert v1["location"] == "Phnom Penh"
    assert v1["apply_email"] == "Admin@cammedlab.com"
    assert v1["apply_phone"] == "099263626"
    assert v1["openings"] == 2  # Parsed from "( 2 Pax)"!

    # 1b. Fetcher MUST NEVER treat channel avatar `tgme_widget_message_user_photo` as a poster image
    avatar_only_html = """
    <div class="tgme_widget_message_wrap">
      <div class="tgme_widget_message" data-post="Chanelnha/8168">
        <div class="tgme_widget_message_user">
          <a href="https://t.me/Chanelnha"><i class="tgme_widget_message_user_photo"><img src="https://cdn5.telesco.pe/file/channel_avatar.jpg"></i></a>
        </div>
        <div class="tgme_widget_message_text">ដំណឹងជ្រើសរើសបុគ្គលិក</div>
      </div>
    </div>
    """
    avatar_rows = list(
        tg_fetch(channels=["Chanelnha"], http_client=_FakeHttpClient(avatar_only_html), max_posts_per_channel=5)
    )
    assert len(avatar_rows) == 1
    assert avatar_rows[0].raw_payload.get("image_url") is None
    assert avatar_rows[0].raw_payload.get("has_image") is None

    # 1c. Multi-line "📍\nOffice:\n#Morgan\nTower No.388, Khan Chamkarmon" resolves to Phnom Penh (never "Office")
    starbucks = (
        "📣\nStarbucks Cambodia is Hiring!\n"
        "Position: Assistant Project Manager (Project & Construction Management)\n"
        "Requirements: 6-8 years experience, Bachelor's degree, Full-time.\n"
        "Email: toemdavin@coffee-concepts.com.kh\n"
        "📍\nOffice:\n#Morgan\nTower No.388, Sopheakmongkul Street, Sangkat Tonle Bassac, Khan Chamkarmon"
    )
    raw_sb = _make_raw(starbucks, source_name="@camhrjobs", ext_id="25952")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p_sb = tg_parse(raw_sb)
    v_sb = normalize(p_sb, raw_sb)
    assert validate_job_values(v_sb) is v_sb
    assert v_sb["location"] == "Phnom Penh"

    # 2. Guillemet-wrapped role with inline salary ("Atelier Design & Build is urgently hiring!\n» Architect $400 - $600 «")
    atelier = (
        "📣 Atelier Design & Build is urgently hiring!\n"
        "» Architect $400 - $600 «\n"
        "Requirements: Bachelor degree in Architecture, 2+ years experience, Full-time.\n"
        "Location: Phnom Penh\n"
        "Email: hr@atelierdesign.com"
    )
    raw2 = _make_raw(atelier, source_name="@camhrjobs", ext_id="25945")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p2 = tg_parse(raw2)
    v2 = normalize(p2, raw2)
    assert validate_job_values(v2) is v2
    assert v2["company"] == "Atelier Design & Build"
    assert v2["title"] == "Architect"
    assert v2["salary_min"] == 400.0 and v2["salary_max"] == 600.0

    # 3. Split-line company + "is urgent hiring for various positions as below:" + numbered roles
    botica = (
        "📣\nBotica (Cambodia) Co., Ltd\nis urgent hiring for various positions as below:\n"
        "1. Pharmacist\n2. Medical Representative\n3. Sales Supervisor\n"
        "Requirements: Bachelor degree, strong communication skills.\n"
        "Location: Phnom Penh\nEmail: hr@botica.com.kh"
    )
    raw3 = _make_raw(botica, source_name="@camhrjobs", ext_id="25953")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p3 = tg_parse(raw3)
    v3 = normalize(p3, raw3)
    assert validate_job_values(v3) is v3
    assert v3["company"] == "Botica (Cambodia) Co., Ltd"
    assert v3["title"] == "Pharmacist & 2 Other Positions"

    # 4. Khmer urgent hiring header ("ត្រូវការរើសបុគ្គលិកបន្ទាន់ ៖") + guillemet role
    borey = (
        "📣 Borey Chhveang Elite ត្រូវការរើសបុគ្គលិកបន្ទាន់ ៖\n"
        "» Sales Consultant «\n"
        "លក្ខខណ្ឌ: បរិញ្ញាបត្រ និងបទពិសោធន៍ ១ ឆ្នាំ ពេញម៉ោង\n"
        "ទីតាំង: ខេត្តកណ្ដាល\nTel: 012 888 777"
    )
    raw4 = _make_raw(borey, source_name="@camhrjobs", ext_id="25940")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p4 = tg_parse(raw4)
    v4 = normalize(p4, raw4)
    assert validate_job_values(v4) is v4
    assert v4["company"] == "Borey Chhveang Elite"
    assert v4["title"] == "Sales Consultant"
    assert v4["location"] == "Kandal"

    # 5. "We are looking for talented professionals for:" + guillemet/>> role
    we_hdr = (
        "📣 We are looking for talented professionals for:\n"
        "» Senior Accountant ( 1 Pax) «\n"
        "Requirements: Bachelor degree in Accounting, 3 years experience, Full-time.\n"
        "Location: Phnom Penh\nEmail: hr@example.com"
    )
    raw5 = _make_raw(we_hdr, source_name="@camhrjobs", ext_id="25939")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p5 = tg_parse(raw5)
    v5 = normalize(p5, raw5)
    assert validate_job_values(v5) is v5
    assert v5["title"] == "Senior Accountant"


def test_fetch_extracts_poster_image_inside_telegram_body_emoji_image_class():
    """Regression: Telegram puts `emoji_image` on <body>; fetch must NOT skip real posters."""
    from bs4 import BeautifulSoup
    from app.pipeline.sources.telegram.fetch import _extract_poster_image_urls

    html = """
    <html>
      <body class="widget_frame_base tgme_webpreview emoji_image thin_box_shadow">
        <div class="tgme_widget_message_wrap">
          <div class="tgme_widget_message">
            <i class="tgme_widget_message_user_photo"><img src="https://cdn5.telesco.pe/file/avatar.jpg"/></i>
            <a class="tgme_widget_message_photo_wrap"
               style="width:640px;background-image:url('https://cdn5.telesco.pe/file/real_poster_459.jpg')">
              <div class="tgme_widget_message_photo"></div>
            </a>
          </div>
        </div>
      </body>
    </html>
    """
    soup = BeautifulSoup(html, "html.parser")
    wrap = soup.find("div", class_="tgme_widget_message_wrap")
    urls = _extract_poster_image_urls(wrap)
    assert urls == ["https://cdn5.telesco.pe/file/real_poster_459.jpg"]


def test_telegram_fixes_split_company_comma_adjectives_o4c_header_and_join_banner():
    # 1. Multi-line split company ("The\nCIPL\nis looking for 1 Project Intern...")
    split_text = (
        "[Internship Opportunity]\n"
        "The\n"
        "Conserve Indigenous People Languages (CIPL)\n"
        "is looking for 1 Project Intern to support project activities.\n"
        "Location: Ratanakiri\n"
        "Tel: 095 448 010\n"
        "Hands-on experience in project implementation, budget management."
    )
    raw_s = _make_raw(split_text, source_name="@internshipscambodia", ext_id="8601")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p_s = tg_parse(raw_s)
    assert p_s.title == "Project Intern"
    assert p_s.company == "Conserve Indigenous People Languages (CIPL)"

    # 2. Comma-separated leading adjectives stripped cleanly
    adj_text = (
        "📣\n"
        "Spring Education Center seeks an enthusiastic, qualified Academic Assistant for the Chinese Department.\n"
        "Apply here: https://forms.gle/example\n"
        "Tel: 086401333\n"
        "Full-time position in Phnom Penh. Requirements: fluent Chinese & English."
    )
    raw_a = _make_raw(adj_text, source_name="@CBjobopportunity", ext_id="8600")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p_a = tg_parse(raw_a)
    assert p_a.company == "Spring Education Center"
    assert p_a.title == "Academic Assistant for the Chinese Department"

    # 3. O4C header without colon extracts real title (never rhetorical "?" question)
    o4c_text = (
        "[Green Climate Fund Internships 2027 in South Korea (US$1,600 per Month) — Opportunity for Cambodia]\n"
        "🚀\n"
        "Looking for real work experience?\n"
        "The Green Climate Fund offers about 30 internships at its headquarters in Incheon.\n"
        "Requirements: Bachelor or Master degree, fluent English. Apply: https://opportunityforcambodia.com/gcf"
    )
    raw_o = _make_raw(o4c_text, source_name="@opportunityforcambodia", ext_id="8598")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p_o = tg_parse(raw_o)
    assert p_o.title == "Green Climate Fund Internships 2027 in South Korea"
    assert not p_o.title.endswith("?")

    # 4. "Join Chip Mong Consumer Goods" / "creative and proactive" skipped so Vision rescues real title
    cmsm_text = (
        "Join Chip Mong Consumer Goods\n"
        "Chip Mong Supermarket is looking for creative and proactive individuals.\n"
        "Apply: hr@chipmong.com"
    )
    raw_c = _make_raw(cmsm_text, source_name="@cmsmcareers", ext_id="458", image_url="https://cdn5.telesco.pe/file/458.jpg")
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc_c:
            tg_parse(raw_c)
        assert exc_c.value.reason == "missing_job_title"


def test_retry_recovers_missing_poster_image_url_via_embed_for_legacy_rejected_rows():
    """Legacy rejected rows with has_image=True & no image_url recover poster via ?embed=1 on Retry."""
    raw = RawScrapedJob(
        source_platform="telegram",
        source_name="@cmsmcareers",
        external_id="459",
        source_url="https://t.me/cmsmcareers/459",
        raw_text="Join Chip Mong Consumer Goods\nApply: hr@chipmong.com",
        raw_payload={"has_image": True, "channel": "@cmsmcareers"},
        processing_status="pending",
    )
    fake_vision = {
        "is_job": True,
        "title": "Supervisor, Wholesale",
        "company": "Chip Mong Supermarket",
        "location": "Phnom Penh",
        "extra_details": "Requirements: Bachelor degree, 2+ years retail/wholesale experience. Full-time.",
    }
    with (
        patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=True),
        patch.object(
            tg_parse_mod,
            "_recover_poster_urls_from_embed",
            return_value=["https://cdn5.telesco.pe/file/recovered_459.jpg"],
        ) as mock_rec,
        patch.object(
            tg_parse_mod,
            "extract_telegram_job_with_vision",
            return_value=fake_vision,
        ) as mock_vis,
    ):
        parsed = tg_parse(raw)

    assert mock_rec.call_count == 1
    assert mock_vis.call_count == 1
    assert mock_vis.call_args.kwargs["image_url"] == "https://cdn5.telesco.pe/file/recovered_459.jpg"
    assert parsed.title == "Supervisor, Wholesale"
    assert parsed.company == "Chip Mong Supermarket"


def test_requeue_vision_eligible_rejects_rescues_once_per_channel():
    """Turning GEMINI_ENABLED=true rescues prior poster rejects for that channel ONCE."""
    from sqlalchemy import create_engine
    from sqlalchemy.orm import sessionmaker
    from app.core.database import Base
    from app.services.scrape_service import _requeue_vision_eligible_rejects

    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    db = sessionmaker(bind=engine)()
    try:
        aba_poster = RawScrapedJob(
            source_platform="telegram",
            source_name="@ababankcareer",
            external_id="801",
            source_url="https://t.me/ababankcareer/801",
            raw_text="[image only]",
            raw_payload={"has_image": True, "image_url": "https://cdn.example.com/801.jpg"},
            content_hash="h801",
            processing_status="rejected",
            rejection_reason="image only",
        )
        lolc_poster = RawScrapedJob(
            source_platform="telegram",
            source_name="@lolccareers",
            external_id="901",
            source_url="https://t.me/lolccareers/901",
            raw_text="[image only]",
            raw_payload={"has_image": True, "image_url": "https://cdn.example.com/901.jpg"},
            content_hash="h901",
            processing_status="rejected",
            rejection_reason="image only",
        )
        aba_promo = RawScrapedJob(
            source_platform="telegram",
            source_name="@ababankcareer",
            external_id="802",
            source_url="https://t.me/ababankcareer/802",
            raw_text="Happy Khmer New Year!",
            raw_payload={"has_image": True, "image_url": "https://cdn.example.com/802.jpg"},
            content_hash="h802",
            processing_status="rejected",
            rejection_reason="non_job_announcement",
        )
        db.add_all([aba_poster, lolc_poster, aba_promo])
        db.commit()

        # When Vision is disabled: nothing is re-queued
        with patch("app.pipeline.tools.telegram_vision.is_telegram_vision_available", return_value=False):
            assert _requeue_vision_eligible_rejects(db, source_name="@ababankcareer") == 0

        # When Vision is enabled: only @ababankcareer poster-starved row is rescued
        with patch("app.pipeline.tools.telegram_vision.is_telegram_vision_available", return_value=True):
            assert _requeue_vision_eligible_rejects(db, source_name="@ababankcareer") == 1
            db.refresh(aba_poster)
            db.refresh(lolc_poster)
            db.refresh(aba_promo)
            assert aba_poster.processing_status == "pending"
            assert aba_poster.raw_payload.get("vision_rescue_attempted") is True
            assert lolc_poster.processing_status == "rejected"
            assert aba_promo.processing_status == "rejected"

            # If rejected again after Vision ran, it must NOT be re-queued a second time
            aba_poster.processing_status = "rejected"
            aba_poster.rejection_reason = "image only"
            db.commit()
            assert _requeue_vision_eligible_rejects(db, source_name="@ababankcareer") == 0
    finally:
        db.close()


def test_process_pending_scopes_by_source_name():
    """process_pending(..., source_name='@lolccareers') only touches that channel."""
    from sqlalchemy import create_engine
    from sqlalchemy.orm import sessionmaker
    from app.core.database import Base
    from app.pipeline.run import process_pending
    from app.pipeline.sources import telegram as tg_source

    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    db = sessionmaker(bind=engine)()
    try:
        db.add_all([
            RawScrapedJob(
                source_platform="telegram",
                source_name="@ababankcareer",
                external_id="a1",
                source_url="https://t.me/ababankcareer/a1",
                raw_text="Happy holiday!",
                raw_payload={},
                content_hash="ha1",
                processing_status="pending",
            ),
            RawScrapedJob(
                source_platform="telegram",
                source_name="@lolccareers",
                external_id="l1",
                source_url="https://t.me/lolccareers/l1",
                raw_text="Happy holiday!",
                raw_payload={},
                content_hash="hl1",
                processing_status="pending",
            ),
        ])
        db.commit()

        summary = process_pending(
            db,
            sources=[tg_source],
            source_platform="telegram",
            source_name="@lolccareers",
        )
        assert summary["scanned"] == 1
        aba_row = db.query(RawScrapedJob).filter_by(external_id="a1").one()
        lolc_row = db.query(RawScrapedJob).filter_by(external_id="l1").one()
        assert aba_row.processing_status == "pending"
        assert lolc_row.processing_status == "rejected"
    finally:
        db.close()


def test_khmer_zwsp_in_company_name_and_standalone_position_header():
    """Zero-width spaces inside Khmer company headers and standalone 'Position:' lines parse cleanly."""
    # 1. Live @camhrjobs #26087 pattern: invisible \u200b inside company name
    raw_cbvh = _make_raw(
        "📣\n"
        "CBVH \u200b\u200b( CHEANG BAK VAN HONG ) ត្រូវការជ្រើសរើសបុគ្គលិកបន្ទាន់ ៖\n"
        "1. អ្នកលក់\n"
        "2. អ្នកដឹកជញ្ជូន\n"
        "☎️ Phone: 012 345 678\n"
        "📍 Phnom Penh",
        source_name="@camhrjobs",
        ext_id="26087",
    )
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        parsed_cbvh = tg_parse(raw_cbvh)
    assert parsed_cbvh.company == "CBVH ( CHEANG BAK VAN HONG )"
    assert "អ្នកលក់" in parsed_cbvh.title

    # 2. Live @camhrjobs #26097 pattern: standalone "Position:" line followed by role on next line
    raw_pos = _make_raw(
        "📣\n"
        "STRONGHOLD TRUSTEE CO., LTD is urgently hiring!\n"
        "Position:\n"
        "Sales & Client Relations Officer\n"
        "Email: hr@stronghold.com.kh\n"
        "Location: Phnom Penh",
        source_name="@camhrjobs",
        ext_id="26097",
    )
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        parsed_pos = tg_parse(raw_pos)
    assert parsed_pos.company == "STRONGHOLD TRUSTEE CO., LTD"
    assert parsed_pos.title == "Sales & Client Relations Officer"


def test_live_stress_test_edge_cases_locations_studytour_training_roundup():
    """Verify 5 live edge cases caught in 80-post multi-channel stress test."""
    # 1. Plural "Work Locations:" header must NOT become location (falls back to real province)
    raw_loc = _make_raw(
        "📌\nPosition: Youth Apprentice\n"
        "📍\nWork Locations:\n• Siem Reap: 2 positions\n• Battambang: 8 positions\n"
        "Apply: careers@cpsa-growasia.org",
        source_name="@internshipscambodia",
        ext_id="695",
    )
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        p_loc = tg_parse(raw_loc)
    assert p_loc.title == "Youth Apprentice"
    assert (p_loc.location or "").lower() != "work locations"

    # 2. Format: Training symposium rejected cleanly
    raw_tr = _make_raw(
        "[Singapore Symposium 2027 at NTU Singapore: Call for RUPP Students — Opportunity for Cambodia]\n"
        "📍\nLocation: Singapore\n💼\nFormat: Training\n⏰\nDeadline: 11 January 2027",
        source_name="@opportunityforcambodia",
        ext_id="301",
    )
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc_tr:
            tg_parse(raw_tr)
        assert exc_tr.value.reason == "non_job_opportunity"

    # 3. Multi-org roundup digest rejected cleanly
    raw_dig = _make_raw(
        "ស្ថាប័ន អន្តរជាតិ\n"
        "១. National Internship at GIZ Cambodia\n👉\nព័ត៌មានលម្អិត និងរបៀបដាក់ពាក្យ\n"
        "២. Communication Interns at the ECCC\n👉\nព័ត៌មានលម្អិត និងរបៀបដាក់ពាក្យ",
        source_name="@opportunityforcambodia",
        ext_id="297",
    )
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc_dig:
            tg_parse(raw_dig)
        assert exc_dig.value.reason == "non_job_opportunity"

    # 4. ABA #StudyTour event reminder rejected cleanly
    raw_tour = _make_raw(
        "ជួបគ្នាថ្ងៃស្អែក!\n"
        "នេះជាឱកាសល្អក្នុងការស្វែងយល់ពីតួនាទី\nSmall Business Loan\n"
        "📍\nទីតាំង: ABA Mittapheap Branch\n#ababankcareer #StudyTour",
        source_name="@ababankcareer",
        ext_id="769",
    )
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc_tour:
            tg_parse(raw_tour)
        assert exc_tour.value.reason == "non_job_announcement"

    # 5. Adjective student description does NOT become fake job title
    raw_stu = _make_raw(
        "[Internship Opportunity]\n"
        "Scholar Book Center is currently seeking active, motivated, and book-loving students or recent graduates.\n"
        "Email: scholarbookkh@gmail.com",
        source_name="@internshipscambodia",
        ext_id="692",
        image_url="https://cdn.example.com/692.jpg",
    )
    with patch.object(tg_parse_mod, "is_telegram_vision_available", return_value=False):
        with pytest.raises(NotAJob) as exc_stu:
            tg_parse(raw_stu)
        assert exc_stu.value.reason == "missing_job_title"















