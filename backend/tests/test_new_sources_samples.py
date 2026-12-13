"""
Offline sample-based tests for CamboJob, ReliefWeb Cambodia, and Telegram defaults.

Uses saved real HTML/XML snapshots in `backend/tests/samples/` so tests run
with zero network access and verify real-world page parsing.
"""

from __future__ import annotations

from datetime import date
from pathlib import Path
from unittest.mock import MagicMock

import pytest

from app.models.models import RawScrapedJob
from app.pipeline.normalize import normalize
from app.pipeline.parsed_post import NotAJob
from app.pipeline.sources import cambojob, camhr, jobify, reliefweb
from app.pipeline.sources.camhr.fetch import DEFAULT_API_URL as CAMHR_API_URL
from app.pipeline.sources.jobify.fetch import DEFAULT_API_URL as JOBIFY_API_URL
from app.pipeline.sources.reliefweb.fetch import DEFAULT_RSS_URL
from app.pipeline.sources.telegram.fetch import DEFAULT_CHANNELS
from app.pipeline.tools.html import extract_job_block, parse_html

SAMPLES_DIR = Path(__file__).parent / "samples"


def _make_cambojob_raw_from_html(html: str, url: str) -> RawScrapedJob:
    soup = parse_html(html)
    block_html, visible_text = extract_job_block(soup)
    return RawScrapedJob(
        source_platform="cambojob",
        source_name="CamboJob",
        external_id=url,
        source_url=url,
        raw_text=visible_text,
        raw_payload={"format": "html", "html": block_html, "json_ld": None, "url": url},
        content_hash="test-hash",
        processing_status="pending",
    )


def test_cambojob_parses_real_sample_1():
    html = (SAMPLES_DIR / "cambojob" / "sample_1.html").read_text(encoding="utf-8")
    raw = _make_cambojob_raw_from_html(html, "https://www.cambojob.com/jobs/jobs-show-22815-.htm")

    parsed = cambojob.parse(raw)
    assert parsed.title == "Finance Staff"
    assert parsed.company == "Evergreen Logistics (Cambodia) Co., LTD"
    assert parsed.company_url == "https://www.cambojob.com/company/company-show-10932-.htm"
    assert parsed.salary == "Negotiable"
    assert parsed.posted == "2026/12/12"
    assert parsed.job_type == "Full-time"
    assert parsed.experience_level == "1-3years"
    assert parsed.location and "Phnom Penh" in parsed.location
    assert "People viewing this post also viewed" not in parsed.description


def test_cambojob_parses_real_sample_2():
    html = (SAMPLES_DIR / "cambojob" / "sample_2.html").read_text(encoding="utf-8")
    raw = _make_cambojob_raw_from_html(html, "https://www.cambojob.com/jobs/jobs-show-22071-.htm")

    parsed = cambojob.parse(raw)
    assert parsed.title == "OPERATION ASSISTANT"
    assert parsed.company == "HOMEWAY SUPPLY CHAIN CO., LTD"
    assert parsed.salary == "Negotiable"
    assert parsed.posted == "2026/12/12"
    assert parsed.job_type == "Full-time"
    assert parsed.experience_level == "less than 1 year"
    assert parsed.location and "SEN SOK" in parsed.location


def test_cambojob_unknown_date_and_location_stay_empty():
    minimal_html = """
    <html><body>
      <div class="part1">
        <h3 class="jobs_name">Warehouse Coordinator</h3>
        <h4>Negotiable</h4>
      </div>
      <div class="desc">
        <p>Coordinate daily warehouse operations, inventory counts, and dispatch schedules for our team.</p>
      </div>
    </body></html>
    """
    raw = _make_cambojob_raw_from_html(minimal_html, "https://www.cambojob.com/jobs/jobs-show-99999-.htm")

    parsed = cambojob.parse(raw)
    assert parsed.title == "Warehouse Coordinator"
    assert parsed.posted is None
    assert parsed.location is None


def test_cambojob_rejects_generic_site_title():
    raw = RawScrapedJob(
        source_platform="cambojob",
        source_name="CamboJob",
        external_id="https://www.cambojob.com/jobs/jobs-show-0-.htm",
        source_url="https://www.cambojob.com/jobs/jobs-show-0-.htm",
        raw_text="Job Cambodia|find jobs & work in Cambodia\nSome generic footer text repeated here for length.",
        raw_payload={"format": "html", "html": "<div></div>"},
        content_hash="test-generic",
        processing_status="pending",
    )
    with pytest.raises(NotAJob) as exc_info:
        cambojob.parse(raw)
    assert exc_info.value.reason == "missing_job_title"


def test_reliefweb_cambodia_rss_sample_and_default_url():
    assert "C48" in DEFAULT_RSS_URL
    assert "country=103" not in DEFAULT_RSS_URL

    xml_text = (SAMPLES_DIR / "reliefweb" / "cambodia_rss.xml").read_text(encoding="utf-8")
    mock_client = MagicMock()
    mock_client.get.return_value = MagicMock(
        ok=True,
        status_code=200,
        text=xml_text,
        final_url=DEFAULT_RSS_URL,
        error=None,
        stopped_by_rate_limit=False,
    )

    rows = list(reliefweb.fetch(http_client=mock_client, max_jobs=10))
    assert len(rows) == 5

    parsed_items = [reliefweb.parse(r) for r in rows]
    assert parsed_items[0].title == "Resource Development and Partnerships Manager"
    assert parsed_items[0].company == "World Vision"
    assert all(p.company != "ReliefWeb - Cambodia Jobs" for p in parsed_items)
    assert parsed_items[0].posted == "Fri, 11 Dec 2026 13:09:20 +0000"


def test_telegram_default_channels_exclude_bongthomcom_and_keep_working_channels():
    assert "BongThomCom" not in DEFAULT_CHANNELS
    for expected in (
        "internshipscambodia",
        "CBjobopportunity",
        "jobifyworks",
        "JobNetCambodia",
        "opportunityforcambodia",
        "Chanelnha",
        "cmsmcareers",
        "lolccareers",
    ):
        assert expected in DEFAULT_CHANNELS


def test_camhr_parses_real_json_sample():
    json_text = (SAMPLES_DIR / "camhr" / "jobs_list.json").read_text(encoding="utf-8")
    mock_client = MagicMock()
    mock_client.get.return_value = MagicMock(
        ok=True,
        status_code=200,
        text=json_text,
        final_url=CAMHR_API_URL,
        error=None,
        stopped_by_rate_limit=False,
    )

    rows = list(camhr.fetch(http_client=mock_client, max_jobs=5))
    assert len(rows) == 5
    assert rows[0].source_platform == "camhr"

    parsed = camhr.parse(rows[0])
    assert parsed.title == "Noodle Technical Executive to Manager (01post)"
    assert parsed.company == "CAMKO BROTHERS CO.,LTD."
    assert parsed.location == "Phnom Penh"
    assert parsed.job_type == "Full Time"
    assert parsed.experience_level == "Senior"
    assert parsed.posted == "2026-11-28T00:00:00.000+0700"
    assert parsed.application_url == "https://www.camhr.com/a/job/10675188"


def test_jobify_parses_real_json_sample():
    json_text = (SAMPLES_DIR / "jobify" / "jobposts.json").read_text(encoding="utf-8")
    mock_client = MagicMock()
    mock_client.get.return_value = MagicMock(
        ok=True,
        status_code=200,
        text=json_text,
        final_url=JOBIFY_API_URL,
        error=None,
        stopped_by_rate_limit=False,
    )

    rows = list(jobify.fetch(http_client=mock_client, max_jobs=5))
    assert len(rows) == 5
    assert rows[0].source_platform == "jobify"

    parsed = jobify.parse(rows[0])
    assert parsed.title == "HR, Recruitment Intern"
    assert parsed.company == "Jobify Cambodia"
    assert parsed.location == "Pur SenChey, Phnom Penh"
    assert parsed.job_type == "Full Time"
    assert parsed.posted == "2026-12-09T03:31:42.000Z"
    assert parsed.application_url == "https://jobify.works/jobs/1318"

    # Regression: when Jobify's company_name is null, never use display_name (job title + code) as company
    parsed_confidential = jobify.parse(rows[1])
    assert parsed_confidential.title == "Data Engineer"
    assert parsed_confidential.company is None
    assert parsed_confidential.salary == "$1500 ~ $2500"


def test_camhr_and_jobify_unknown_date_and_location_stay_empty():
    camhr_raw = RawScrapedJob(
        source_platform="camhr",
        source_name="CamHR",
        external_id="https://www.camhr.com/a/job/1",
        source_url="https://www.camhr.com/a/job/1",
        raw_text="Software Engineer",
        raw_payload={"format": "json", "job": {"id": "1", "title": "Software Engineer"}, "url": "https://www.camhr.com/a/job/1"},
        content_hash="c1",
        processing_status="pending",
    )
    cp = camhr.parse(camhr_raw)
    assert cp.title == "Software Engineer"
    assert cp.posted is None
    assert cp.location is None

    jobify_raw = RawScrapedJob(
        source_platform="jobify",
        source_name="Jobify",
        external_id="https://jobify.works/jobs/1",
        source_url="https://jobify.works/jobs/1",
        raw_text="QA Engineer",
        raw_payload={"format": "json", "job": {"id": 1, "job_title": "QA Engineer"}, "url": "https://jobify.works/jobs/1"},
        content_hash="j1",
        processing_status="pending",
    )
    jp = jobify.parse(jobify_raw)
    assert jp.title == "QA Engineer"
    assert jp.posted is None
    assert jp.location is None


def test_stage3_normalize_preserves_dates_salaries_and_unknowns():
    # CamboJob YYYY/MM/DD date -> date(2026, 12, 12)
    cj_html = (SAMPLES_DIR / "cambojob" / "sample_1.html").read_text(encoding="utf-8")
    cj_raw = _make_cambojob_raw_from_html(cj_html, "https://www.cambojob.com/jobs/jobs-show-22815-.htm")
    cj_norm = normalize(cambojob.parse(cj_raw), cj_raw)
    assert cj_norm["posted_at"] == date(2026, 12, 12)
    assert cj_norm["location"] == "Phnom Penh"
    assert cj_norm["salary_min"] is None and cj_norm["salary_max"] is None

    # ReliefWeb RFC-2822 pubDate -> date(2026, 12, 11), unknown location stays empty
    rw_xml = (SAMPLES_DIR / "reliefweb" / "cambodia_rss.xml").read_text(encoding="utf-8")
    mc = MagicMock()
    mc.get.return_value = MagicMock(ok=True, status_code=200, text=rw_xml, final_url=DEFAULT_RSS_URL, error=None, stopped_by_rate_limit=False)
    rw_raw = list(reliefweb.fetch(http_client=mc, max_jobs=1))[0]
    rw_norm = normalize(reliefweb.parse(rw_raw), rw_raw)
    assert rw_norm["posted_at"] == date(2026, 12, 11)
    assert rw_norm["deadline"] == date(2026, 12, 22)
    assert rw_norm["company"] == "World Vision"
    assert rw_norm["location"] == ""

    # Jobify $1500 ~ $2500 -> (1500.0, 2500.0) and confidential employer doesn't use display_name
    jf_json = (SAMPLES_DIR / "jobify" / "jobposts.json").read_text(encoding="utf-8")
    mc.get.return_value = MagicMock(ok=True, status_code=200, text=jf_json, final_url=JOBIFY_API_URL, error=None, stopped_by_rate_limit=False)
    jf_rows = list(jobify.fetch(http_client=mc, max_jobs=2))
    jf_norm = normalize(jobify.parse(jf_rows[1]), jf_rows[1])
    assert jf_norm["title"] == "Data Engineer"
    assert jf_norm["company"] != "Data Engineer (JB-1231)"
    assert jf_norm["salary_min"] == 1500.0 and jf_norm["salary_max"] == 2500.0
    assert jf_norm["posted_at"] == date(2026, 12, 8)
