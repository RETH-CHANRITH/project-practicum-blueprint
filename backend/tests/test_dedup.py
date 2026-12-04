import pytest
from datetime import date, timedelta
from app.core.database import SessionLocal
from app.models.models import JobListing, RawScrapedJob
from app.services.dedup_manager import save_job_with_dedup, compute_dedup_hash, normalize_text_for_matching
from fastapi.testclient import TestClient
from main import app

client = TestClient(app)

@pytest.fixture(autouse=True)
def cleanup_test_jobs():
    """Clean up test records before and after each test."""
    db = SessionLocal()
    try:
        db.query(RawScrapedJob).filter(RawScrapedJob.raw_company.ilike("%TestCorp%")).delete(synchronize_session=False)
        db.query(JobListing).filter(JobListing.company.ilike("%TestCorp%")).delete()
        db.query(JobListing).filter(JobListing.source_post_id.in_(["generic_real_1", "generic_real_2"])).delete(synchronize_session=False)
        db.commit()
    finally:
        db.close()
    yield
    db = SessionLocal()
    try:
        db.query(RawScrapedJob).filter(RawScrapedJob.raw_company.ilike("%TestCorp%")).delete(synchronize_session=False)
        db.query(JobListing).filter(JobListing.company.ilike("%TestCorp%")).delete()
        db.query(JobListing).filter(JobListing.source_post_id.in_(["generic_real_1", "generic_real_2"])).delete(synchronize_session=False)
        db.commit()
    finally:
        db.close()


def test_telegram_first_then_website_merges_salary():
    """
    Test 1: Telegram first, then website with the same job
    -> 1 visible job via API, 2 total rows in job_listings, website salary merged in.
    """
    db = SessionLocal()
    try:
        # Step 1: Telegram job arrives without salary
        tg_job = {
            "title": "Flutter Developer",
            "company": "TestCorp Bank",
            "location": "Phnom Penh",
            "normalized_location": "Phnom Penh, Cambodia",
            "description": "Telegram posting text",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/101",
            "source_post_id": "101",
            "apply_telegram": "@testcorp_hr",
            "posted_at": date.today() - timedelta(days=2),
            "salary_min": None,
            "salary_max": None,
        }
        main_row, is_new, dup_of = save_job_with_dedup(db, tg_job)
        db.commit()
        assert dup_of is None
        assert main_row.salary_min is None

        # Step 2: Website job arrives with salary
        web_job = {
            "title": "Flutter Developer",
            "company": "TestCorp Bank Co., Ltd",
            "location": "Phnom Penh",
            "normalized_location": "Phnom Penh, Cambodia",
            "description": "Comprehensive BongThom announcement text for Flutter Developer position",
            "source": "BongThom",
            "source_url": "https://bongthom.com/job/testcorp-flutter-101",
            "source_post_id": "bongthom_101",
            "company_logo_url": "https://testcorp.com/logo.png",
            "salary_min": 1200.0,
            "salary_max": 2000.0,
            "posted_at": date.today() - timedelta(days=1),
        }
        second_row, is_new2, dup_of2 = save_job_with_dedup(db, web_job)
        db.commit()

        # Database checks: 2 rows stored, second is duplicate_of first
        all_rows = db.query(JobListing).filter(JobListing.company.ilike("%TestCorp%")).all()
        assert len(all_rows) == 2, f"Expected 2 rows in DB, got {len(all_rows)}"
        assert second_row.duplicate_of == main_row.id

        # Verify salary merged into main row
        db.refresh(main_row)
        assert float(main_row.salary_min) == 1200.0
        assert float(main_row.salary_max) == 2000.0
        assert main_row.company_logo_url == "https://testcorp.com/logo.png"

        # API check: GET /jobs returns only 1 visible job
        res = client.get("/api/v1/jobs?search=TestCorp")
        assert res.status_code == 200
        data = res.json()
        assert data["total"] == 1
        assert len(data["jobs"]) == 1
        assert data["jobs"][0]["id"] == main_row.id
        assert data["jobs"][0]["salary_min"] == 1200.0
    finally:
        db.close()


def test_website_first_then_telegram_same_result():
    """
    Test 2: Website first, then Telegram -> same result (order independent).
    """
    db = SessionLocal()
    try:
        # Step 1: Website job arrives with salary
        web_job = {
            "title": "Flutter Developer",
            "company": "TestCorp Bank Co., Ltd",
            "location": "Phnom Penh",
            "normalized_location": "Phnom Penh, Cambodia",
            "description": "Comprehensive BongThom announcement text for Flutter Developer position",
            "source": "BongThom",
            "source_url": "https://bongthom.com/job/testcorp-flutter-202",
            "source_post_id": "bongthom_202",
            "company_logo_url": "https://testcorp.com/logo.png",
            "salary_min": 1200.0,
            "salary_max": 2000.0,
            "posted_at": date.today() - timedelta(days=3),
        }
        main_row, is_new, dup_of = save_job_with_dedup(db, web_job)
        db.commit()
        assert dup_of is None

        # Step 2: Telegram job arrives with telegram contact
        tg_job = {
            "title": "Flutter Developer",
            "company": "TestCorp Bank",
            "location": "Phnom Penh",
            "normalized_location": "Phnom Penh, Cambodia",
            "description": "Telegram posting text",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/202",
            "source_post_id": "202",
            "apply_telegram": "@testcorp_hr",
            "posted_at": date.today() - timedelta(days=1),
            "salary_min": None,
            "salary_max": None,
        }
        second_row, is_new2, dup_of2 = save_job_with_dedup(db, tg_job)
        db.commit()

        # Database checks: 2 rows stored, second is duplicate_of first
        all_rows = db.query(JobListing).filter(JobListing.company.ilike("%TestCorp%")).all()
        assert len(all_rows) == 2
        assert second_row.duplicate_of == main_row.id

        # Verify main row's contacts stay unchanged (empty) to prevent scam/phishing pollution
        db.refresh(main_row)
        assert float(main_row.salary_min) == 1200.0
        assert main_row.apply_telegram is None  # Remains unchanged!
        # Duplicate row still preserves its own contacts
        db.refresh(second_row)
        assert second_row.apply_telegram == "@testcorp_hr"

        # API check: GET /jobs returns only 1 visible job
        res = client.get("/api/v1/jobs?search=TestCorp")
        assert res.status_code == 200
        data = res.json()
        assert data["total"] == 1
        assert len(data["jobs"]) == 1
        assert data["jobs"][0]["id"] == main_row.id
    finally:
        db.close()


def test_same_telegram_message_scraped_twice_results_in_one_row():
    """
    Test 3: Same Telegram message scraped twice -> 1 row (updated, not duplicated).
    """
    db = SessionLocal()
    try:
        tg_job = {
            "title": "Backend Python Engineer",
            "company": "TestCorp Tech",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/303",
            "source_post_id": "303",
            "posted_at": date.today(),
        }
        row1, is_new1, _ = save_job_with_dedup(db, tg_job)
        db.commit()
        assert is_new1 is True

        # Second scrape of the exact same message
        row2, is_new2, _ = save_job_with_dedup(db, tg_job)
        db.commit()
        assert is_new2 is False
        assert row1.id == row2.id

        # Total rows must be 1
        count = db.query(JobListing).filter(
            JobListing.source == "Telegram",
            JobListing.source_post_id == "303"
        ).count()
        assert count == 1
    finally:
        db.close()


def test_two_different_jobs_at_same_company_not_merged():
    """
    Test 4: Two different jobs at the same company -> NOT merged.
    """
    db = SessionLocal()
    try:
        job_dev = {
            "title": "Senior Flutter Developer",
            "company": "TestCorp Global",
            "location": "Phnom Penh",
            "source": "Website",
            "source_url": "https://testcorp.com/job/flutter-1",
            "source_post_id": "dev_1",
            "posted_at": date.today(),
        }
        job_hr = {
            "title": "Senior Accountant",
            "company": "TestCorp Global",
            "location": "Phnom Penh",
            "source": "Website",
            "source_url": "https://testcorp.com/job/accountant-1",
            "source_post_id": "acc_1",
            "posted_at": date.today(),
        }
        row1, is_new1, dup1 = save_job_with_dedup(db, job_dev)
        row2, is_new2, dup2 = save_job_with_dedup(db, job_hr)
        db.commit()

        assert dup1 is None
        assert dup2 is None
        assert row1.id != row2.id
        assert row2.duplicate_of is None

        # Both must be visible in API
        res = client.get("/api/v1/jobs?search=TestCorp")
        assert res.status_code == 200
        assert res.json()["total"] == 2
    finally:
        db.close()


def test_urgent_noise_title_matches_clean_title():
    """
    Test 5: Title "[URGENT] Mobile App Dev!!" matches "Mobile App Developer".
    """
    db = SessionLocal()
    try:
        job_clean = {
            "title": "Mobile App Developer",
            "company": "TestCorp Fintech",
            "location": "Phnom Penh",
            "source": "Website",
            "source_url": "https://testcorp.com/job/mobile-app-developer",
            "source_post_id": "fintech_1",
            "salary_min": 1500.0,
            "posted_at": date.today() - timedelta(days=2),
        }
        main_row, _, _ = save_job_with_dedup(db, job_clean)
        db.commit()

        job_urgent = {
            "title": "[URGENT] Mobile App Dev!!",
            "company": "TestCorp Fintech",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/urgent-app-dev",
            "source_post_id": "tg_urgent_1",
            "posted_at": date.today(),
        }
        second_row, is_new, dup_of = save_job_with_dedup(db, job_urgent)
        db.commit()

        # Must be detected as duplicate of main_row
        assert dup_of == main_row.id
        assert second_row.duplicate_of == main_row.id

        # Only 1 job visible in the API
        res = client.get("/api/v1/jobs?search=TestCorp")
        assert res.status_code == 200
        assert res.json()["total"] == 1
    finally:
        db.close()


def test_last_seen_at_updated_on_rescrape():
    """
    Test 6: Always update last_seen_at on re-scrape, even when nothing else changes.
    """
    from datetime import datetime, timezone
    import time

    db = SessionLocal()
    try:
        job = {
            "title": "DevOps Engineer",
            "company": "TestCorp Cloud",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/devops-1",
            "source_post_id": "devops_1",
            "posted_at": date.today(),
        }
        row, _, _ = save_job_with_dedup(db, job)
        db.commit()

        initial_seen = row.last_seen_at
        time.sleep(0.05)

        # Re-scrape exact same job
        row2, is_new, _ = save_job_with_dedup(db, job)
        db.commit()
        db.refresh(row)

        assert is_new is False
        assert row.last_seen_at > initial_seen
    finally:
        db.close()


def test_since_filter_in_list_jobs():
    """
    Test 7: since= filter in GET /api/v1/jobs returns only jobs created/updated since timestamp.
    """
    from datetime import datetime, timezone
    db = SessionLocal()
    try:
        # Create a job with past created_at
        job_old = JobListing(
            title="Old Job",
            company="TestCorp Old",
            location="Phnom Penh",
            description="Old listing",
            source="Test",
            source_url="https://testcorp.com/old-job-1",
            created_at=datetime(2025, 1, 1, 0, 0, 0, tzinfo=timezone.utc),
            is_active=True
        )
        job_new = JobListing(
            title="New Job",
            company="TestCorp New",
            location="Phnom Penh",
            description="New listing",
            source="Test",
            source_url="https://testcorp.com/new-job-1",
            created_at=datetime.now(timezone.utc),
            is_active=True
        )
        db.add(job_old)
        db.add(job_new)
        db.commit()

        # Query since yesterday
        yesterday_iso = (datetime.now(timezone.utc) - timedelta(days=1)).isoformat()
        res = client.get(f"/api/v1/jobs?search=TestCorp&since={yesterday_iso}")
        assert res.status_code == 200
        data = res.json()
        assert data["total"] == 1
        assert data["jobs"][0]["title"] == "New Job"
    finally:
        db.close()


def test_fake_post_different_contact_does_not_pollute_real_job():
    """
    Test 8: A fake/phishing post with the same title/company but a different contact
    does NOT overwrite or pollute the real job's contacts.
    """
    db = SessionLocal()
    try:
        real_job = {
            "title": "Senior Mobile Developer",
            "company": "TestCorp Official",
            "location": "Phnom Penh",
            "source": "Website",
            "source_url": "https://testcorp.com/careers/mobile-dev",
            "source_post_id": "official_1",
            "apply_email": "careers@testcorp.com",
            "apply_phone": "+85512345678",
            "posted_at": date.today() - timedelta(days=2),
        }
        main_row, _, _ = save_job_with_dedup(db, real_job)
        db.commit()

        fake_phishing_job = {
            "title": "Senior Mobile Developer",
            "company": "TestCorp Official",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/scamchannel/999",
            "source_post_id": "scam_999",
            "apply_email": "scammer@fake-mail.com",
            "apply_phone": "+85599999999",
            "apply_telegram": "@phishing_scammer",
            "posted_at": date.today(),
        }
        dup_row, is_new, dup_of = save_job_with_dedup(db, fake_phishing_job)
        db.commit()

        # The fake post is linked as duplicate_of main_row
        assert dup_of == main_row.id

        # The real job's contacts MUST remain 100% authentic and unpolluted!
        db.refresh(main_row)
        assert main_row.apply_email == "careers@testcorp.com"
        assert main_row.apply_phone == "+85512345678"
        assert main_row.apply_telegram is None  # Not polluted by the duplicate!

        # The duplicate row still stores the scammer info for audit/investigation
        db.refresh(dup_row)
        assert dup_row.apply_email == "scammer@fake-mail.com"
        assert dup_row.apply_telegram == "@phishing_scammer"
    finally:
        db.close()


def test_generic_fallback_jobs_not_falsely_merged():
    """
    Two unrelated generic fallback posts ('General Staff' @ 'Cambodia Hiring Organization')
    with different contacts must NOT merge under Tier 1 or Tier 3.
    """
    db = SessionLocal()
    try:
        j1, _, dup1 = save_job_with_dedup(db, {
            "title": "General Staff",
            "company": "TestCorp Generic Fallback",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/gen1",
            "source_post_id": "gen_1",
            "apply_phone": "+85511111111",
            "posted_at": date.today(),
        })
        # Use exact generic fallback strings for both jobs
        g1, _, gd1 = save_job_with_dedup(db, {
            "title": "General Staff",
            "company": "Cambodia Hiring Organization",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/generic_real_1",
            "source_post_id": "generic_real_1",
            "apply_phone": "+85512000111",
            "posted_at": date.today(),
        })
        g2, _, gd2 = save_job_with_dedup(db, {
            "title": "General Staff",
            "company": "Cambodia Hiring Organization",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/generic_real_2",
            "source_post_id": "generic_real_2",
            "apply_phone": "+85598000222",
            "posted_at": date.today(),
        })
        db.commit()

        assert gd1 is None
        assert gd2 is None
        assert g1.id != g2.id
        # Clean up synthetic generic rows before exit
        db.query(JobListing).filter(JobListing.source_post_id.in_(["generic_real_1", "generic_real_2"])).delete(synchronize_session=False)
        db.commit()
    finally:
        db.close()


def test_distinct_assistant_roles_at_same_company_not_falsely_merged():
    """
    Distinct roles sharing prefixes (e.g. Personal Assistant vs Operations Assistant)
    even with the exact same HR recruiter contact MUST remain separate active vacancies.
    """
    db = SessionLocal()
    try:
        r1, _, d1 = save_job_with_dedup(db, {
            "title": "Chinese-speaking Personal Assistant",
            "company": "TestCorp Tower",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/pa_1",
            "source_post_id": "pa_1",
            "apply_email": "hr@testcorptower.com",
            "apply_phone": "+85512999888",
            "posted_at": date.today(),
        })
        r2, _, d2 = save_job_with_dedup(db, {
            "title": "Chinese-speaking Operations Assistant",
            "company": "TestCorp Tower",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/oa_1",
            "source_post_id": "oa_1",
            "apply_email": "hr@testcorptower.com",
            "apply_phone": "+85512999888",
            "posted_at": date.today(),
        })
        db.commit()
        assert d1 is None
        assert d2 is None
        assert r1.id != r2.id
    finally:
        db.close()


def test_parse_telegram_contacts_never_extracts_email_domain_as_handle():
    """Emails like user@gmail.com must NEVER pollute apply_telegram with '@gmail'."""
    from app.services.scraper import _parse_telegram_contacts
    tg, em, ph = _parse_telegram_contacts("Send CV to hr_team@gmail.com or call 088 702 1732")
    assert em == "hr_team@gmail.com"
    assert tg is None
    assert ph is not None

    tg2, em2, _ = _parse_telegram_contacts("Contact @recruiter_hr or apply@company.com")
    assert tg2 == "@recruiter_hr"
    assert em2 == "apply@company.com"


def test_scraper_hash_matches_dedup_manager_hash():
    """Verify scraper.make_dedup_hash delegates cleanly to dedup_manager.compute_dedup_hash."""
    from app.services.scraper import make_dedup_hash
    assert make_dedup_hash("[URGENT] Mobile Dev", "ABA Bank Co., Ltd", "Phnom Penh, Cambodia") == compute_dedup_hash(
        "[URGENT] Mobile Dev", "ABA Bank Co., Ltd", "Phnom Penh, Cambodia"
    )


def test_parse_telegram_contacts_extracts_tme_recruiter_links_skips_channel_footers():
    """Recruiter links formatted as https://t.me/<username> must extract cleanly while ignoring channel footers."""
    from app.services.scraper import _parse_telegram_contacts
    raw = (
        "ដំណឹងជ្រើសរើសបុគ្គលិក ផ្នែករៀបចំទំនិញ\n"
        "💬 តេលេក្រាម: https://t.me/hrvts\n"
        "🔗 Chinese Channel: @CamboJobchinese | 🌐 www.cambojob.com"
    )
    tg, em, ph = _parse_telegram_contacts(raw)
    assert tg == "@hrvts"
    assert em is None
    assert ph is None


def test_phone_normalization_matches_across_spacing_and_country_code():
    """Formatted phone variations ('0717 831 800' vs '+855 717 831 800') must match on Tier 2."""
    db = SessionLocal()
    try:
        j1, _, d1 = save_job_with_dedup(db, {
            "title": "TestCorp Logistics Driver",
            "company": "TestCorp Express",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/drv_1",
            "source_post_id": "drv_1",
            "apply_phone": "0717 831 800",
            "posted_at": date.today(),
        })
        j2, _, d2 = save_job_with_dedup(db, {
            "title": "TestCorp Logistics Driver",
            "company": "TestCorp Express Co., Ltd",
            "location": "Phnom Penh",
            "source": "CamboJob",
            "source_url": "https://cambojob.com/jobs/drv_1",
            "source_post_id": "drv_2",
            "apply_phone": "+855 717 831 800",
            "posted_at": date.today(),
        })
        db.commit()
        assert d1 is None
        assert d2 == j1.id
    finally:
        db.close()


def test_telegram_schedule_lines_and_khmer_roles_extracted_cleanly():
    """Ensure schedules ('8:00 AM- 5:00 PM') never become job titles and Khmer role titles extract cleanly."""
    from app.services.scraper import _extract_telegram_title_and_company

    sched_text = "📣\nGARMIN CAMBODIA is looking for talented candidates to join our team.\n🕑\n8:00 AM- 5:00 PM\n🗓\nMonday - Saturday"
    t1, _, c1 = _extract_telegram_title_and_company([l.strip() for l in sched_text.splitlines() if l.strip()], sched_text)
    assert t1 == "General Staff"
    assert c1 == "GARMIN CAMBODIA"

    kh_text = "📣\nVorasak Trading កំពុងជ្រើសរើសបុគ្គលិក ជំនួយការគណនេយ្យ\n🗓 ច័ន្ទ - សៅរ៍\n⏰ 7:30 ព្រឹក - 5:00 ល្ងាច"
    t2, _, c2 = _extract_telegram_title_and_company([l.strip() for l in kh_text.splitlines() if l.strip()], kh_text)
    assert c2 == "Vorasak Trading"
    assert "ជំនួយការគណនេយ្យ" in t2

    # Ensure Google Forms URLs never leak as job title, and multi-sentence teasers / headcounts are stripped
    moore_text = "[Internship Opportunity]\nMoore Cambodia is looking for 2 Tax & Accounting Interns!\nAs part of our Moore Pathways Program, we are committed."
    t3, _, c3 = _extract_telegram_title_and_company([l.strip() for l in moore_text.splitlines() if l.strip()], moore_text)
    assert t3 == "Tax & Accounting Interns"
    assert c3 == "Moore Cambodia"

    wwf_text = "[Internship Opportunity]\nWWF-Cambodia\nis seeking a motivated and enthusiastic intern to join its team as:\n🔹\nEnergizing Communities and Conservation (ECCo) Intern\n📍Location: Phnom Penh"
    t4, _, c4 = _extract_telegram_title_and_company([l.strip() for l in wwf_text.splitlines() if l.strip()], wwf_text)
    assert "ECCo" in t4 and c4 == "WWF-Cambodia"


def test_bilingual_khmer_english_duplicate_with_shared_url_merges_cleanly():
    """Bilingual title ('បុគ្គលិកការិយាល័យ Office Clerk') vs ('Office Clerk') sharing same job URL/contact must merge."""
    db = SessionLocal()
    try:
        r1, _, d1 = save_job_with_dedup(db, {
            "title": "បុគ្គលិកការិយាល័យ Office Clerk",
            "company": "TestCorp Bun World",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/clerk_1",
            "source_post_id": "clerk_1",
            "apply_telegram": "@testcorp_clerk",
            "application_url": "https://www.cambojob.com/jobs/jobs-show-99999-.htm",
            "posted_at": date.today(),
        })
        r2, _, d2 = save_job_with_dedup(db, {
            "title": "Office Clerk",
            "company": "Cambodia Hiring Organization",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/clerk_2",
            "source_post_id": "clerk_2",
            "apply_telegram": "@testcorp_clerk",
            "application_url": "https://www.cambojob.com/jobs/jobs-show-99999-.htm",
            "posted_at": date.today(),
        })
        db.commit()
        assert d1 is None
        assert d2 == r1.id
    finally:
        db.query(JobListing).filter(JobListing.apply_telegram == "@testcorp_clerk").delete()
        db.commit()
        db.close()


def test_generic_company_specific_title_conflicting_contacts_not_merged():
    """Two different unknown employers ('Cambodia Hiring Organization') hiring 'Sales Executive' with different contacts stay separate."""
    db = SessionLocal()
    try:
        j1, _, d1 = save_job_with_dedup(db, {
            "title": "Sales Executive",
            "company": "Cambodia Hiring Organization",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/anon_sales_1",
            "source_post_id": "anon_sales_1",
            "apply_phone": "012111111",
            "description": "Company A in Phnom Penh looking for energetic Sales Executive with B2B experience and driving license.",
            "posted_at": date.today(),
        })
        j2, _, d2 = save_job_with_dedup(db, {
            "title": "Sales Executive",
            "company": "Cambodia Hiring Organization",
            "location": "Phnom Penh",
            "source": "Telegram",
            "source_url": "https://t.me/testcorp/anon_sales_2",
            "source_post_id": "anon_sales_2",
            "apply_phone": "099888777",
            "description": "Retail showroom seeking Sales Executive for weekend shifts, fluent Khmer and English, call 099888777.",
            "posted_at": date.today(),
        })
        db.commit()
        assert d1 is None
        assert d2 is None
        assert j1.id != j2.id
    finally:
        db.query(JobListing).filter(JobListing.source_post_id.in_(["anon_sales_1", "anon_sales_2"])).delete(synchronize_session=False)
        db.commit()
        db.close()


def test_historical_repost_respects_incoming_posted_at_window():
    """Tier 3 fuzzy matching uses incoming posted_at +/- 30 days rather than blocking historical archive pairs."""
    db = SessionLocal()
    try:
        old_date = date.today() - timedelta(days=90)
        p1, _, d1 = save_job_with_dedup(db, {
            "title": "Senior Backend Developer",
            "company": "TestCorp ArchiveBank",
            "location": "Siem Reap",
            "source": "BongThom",
            "source_url": "https://bongthom.com/job/testcorp-archive-1",
            "source_post_id": "archive_1",
            "posted_at": old_date,
        })
        p2, _, d2 = save_job_with_dedup(db, {
            "title": "Senior Backend Developers",
            "company": "TestCorp ArchiveBank",
            "location": "Phnom Penh",
            "source": "JobNet",
            "source_url": "https://jobnet.com.kh/job/testcorp-archive-2",
            "source_post_id": "archive_2",
            "posted_at": old_date + timedelta(days=2),
        })
        db.commit()
        assert d1 is None
        assert d2 == p1.id
    finally:
        db.query(JobListing).filter(JobListing.source_post_id.in_(["archive_1", "archive_2"])).delete(synchronize_session=False)
        db.commit()
        db.close()


@pytest.mark.parametrize(
    "raw_company,expected_norm",
    [
        ("ABA Bank (Cambodia) Plc.", "aba bank"),
        ("Smart Axiata Co., Ltd.", "smart axiata"),
        ("ACLEDA Bank Plc", "acleda bank"),
        ("Chip Mong Group Co., Ltd", "chip mong group"),
        ("Wing Bank Cambodia Ltd.", "wing bank"),
        ("Phillip Bank Plc.", "phillip bank"),
    ],
)
def test_normalize_company_name_strips_legal_suffixes(raw_company, expected_norm):
    """Verify dedup company normalizer strips Cambodian/international corporate suffixes."""
    from app.services.dedup_manager import normalize_company_name
    assert normalize_company_name(raw_company) == expected_norm


@pytest.mark.parametrize(
    "raw_phone,expected_digits",
    [
        ("012 345 678", "012345678"),
        ("+855 12 345 678", "012345678"),
        ("+855 (0) 77 888 999", "077888999"),
        ("855-96-123-4567", "0961234567"),
        ("០១០ ២៣៤ ៥៦៧", "010234567"),
        ("099-111-222", "099111222"),
    ],
)
def test_normalize_phone_digits_cambodia_formats(raw_phone, expected_digits):
    """Verify phone normalizer unifies local, +855, trunk-zero, dashed, and Khmer digit formats."""
    from app.services.dedup_manager import normalize_phone_digits
    assert normalize_phone_digits(raw_phone) == expected_digits


@pytest.mark.parametrize(
    "title_a,title_b",
    [
        ("URGENT! Senior Flutter Developer", "Senior Flutter Developer"),
        ("We Are Hiring: Backend Python Engineer", "Backend Python Engineer"),
        ("Jr. Web Dev", "Junior Web Developer"),
        ("Sr. Acct. Officer", "Senior Accountant Officer"),
    ],
)
def test_compute_dedup_hash_invariant_across_noise_and_abbreviations(title_a, title_b):
    """Verify dedup hash produces identical SHA-256 for urgency-tagged or abbreviated titles."""
    h1 = compute_dedup_hash(title_a, "ABA Bank Plc.", "Phnom Penh, Cambodia")
    h2 = compute_dedup_hash(title_b, "ABA Bank", "Phnom Penh, Cambodia")
    assert len(h1) == 64
    assert h1 == h2




