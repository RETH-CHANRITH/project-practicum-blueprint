"""
backend/tests/test_proxy_config.py
==================================
Unit tests for optional per-source HTTP/HTTPS proxy configuration,
credential-safe logging, polite block detection (Cloudflare/login/403/429/503/robots),
and compliant Khmer24 + LinkedIn preservation in `worker.SOURCES`.
"""

from __future__ import annotations

import logging
from pathlib import Path
from unittest.mock import MagicMock, patch

from app import worker
from app.core.config import Settings
from app.pipeline.sources import (
    bongthom,
    cambojob,
    camhr,
    jobify,
    jobnet,
    khmer24,
    linkedin,
    reliefweb,
    telegram,
    web,
)
from app.pipeline.tools.http import HttpClient
from app.pipeline.tools.proxy import _mask_proxy_url, fetch_via_proxy, sanitize_proxy_text


BACKEND_ROOT = Path(__file__).resolve().parents[1]


def test_proxy_defaults_off_and_direct_http_for_all_sources():
    defaults = Settings(_env_file=None)
    assert defaults.PROXY_ENABLED is False
    assert defaults.PROXY_URL == ""
    assert defaults.PROXY_ENABLED_SOURCES == ""
    for src in ("telegram", "bongthom", "jobnet", "web", "khmer24", "linkedin"):
        assert defaults.is_proxy_enabled_for(src) is False


def test_per_source_proxy_opt_in_and_linkedin_always_excluded():
    cfg = Settings(
        _env_file=None,
        PROXY_ENABLED=True,
        PROXY_URL="http://user:secret@proxy.example.com:8080",
        PROXY_ENABLED_SOURCES="bongthom, jobnet, linkedin",
    )
    assert cfg.is_proxy_enabled_for("bongthom") is True
    assert cfg.is_proxy_enabled_for("JobNet") is True
    assert cfg.is_proxy_enabled_for("telegram") is False
    assert cfg.is_proxy_enabled_for("web") is False
    assert cfg.is_proxy_enabled_for("khmer24") is False
    assert cfg.is_proxy_enabled_for("linkedin") is False


def test_mask_proxy_url_hides_credentials():
    assert _mask_proxy_url("http://myuser:mypass123@proxy.example.com:8080") == "http://***@proxy.example.com:8080"
    assert _mask_proxy_url("https://proxy.example.com:8443") == "https://proxy.example.com:8443"
    assert _mask_proxy_url("") == ""


def test_http_client_proxy_routes_via_proxy_url_and_checks_robots_first(caplog):
    cfg = Settings(
        _env_file=None,
        PROXY_ENABLED=True,
        PROXY_URL="http://proxyuser:supersecret@proxy.example.com:8080",
        PROXY_ENABLED_SOURCES="bongthom",
    )
    client = HttpClient(delay=0.0, proxy=True, respect_robots=True)
    mock_resp = MagicMock(status_code=200, text="<html><body>OK</body></html>")

    with (
        patch("app.pipeline.tools.proxy.settings", cfg),
        patch.object(client, "is_allowed_by_robots", return_value=True) as mock_robots,
        patch("app.pipeline.tools.proxy.requests.get", return_value=mock_resp) as mock_get,
        caplog.at_level(logging.DEBUG),
    ):
        res = client.get("https://www.bongthom.com/job_detail/1.html")

    mock_robots.assert_called_once_with("https://www.bongthom.com/job_detail/1.html")
    mock_get.assert_called_once()
    _, kwargs = mock_get.call_args
    assert kwargs["proxies"] == {
        "http": "http://proxyuser:supersecret@proxy.example.com:8080",
        "https": "http://proxyuser:supersecret@proxy.example.com:8080",
    }
    assert res.ok is True
    assert "supersecret" not in caplog.text


def test_http_client_stops_politely_on_cloudflare_and_login_walls():
    client = HttpClient(delay=0.0, max_retries=2, proxy=False, respect_robots=False)

    cf_resp = MagicMock(
        status_code=200,
        url="https://www.khmer24.com/en/jobs",
        text="<html><title>Just a moment...</title><div id='cf-browser-verification'>Checking your browser before accessing</div></html>",
    )
    with patch("app.pipeline.tools.http.requests.get", return_value=cf_resp) as mock_get:
        res_cf = client.get("https://www.khmer24.com/en/jobs")
    assert res_cf.ok is False
    assert res_cf.error == "cloudflare_challenge_detected"
    assert mock_get.call_count == 1

    login_resp = MagicMock(
        status_code=200,
        url="https://example.com/jobs/1",
        text="<html><body>Please log in to continue viewing jobs</body></html>",
    )
    with patch("app.pipeline.tools.http.requests.get", return_value=login_resp) as mock_get:
        res_login = client.get("https://example.com/jobs/1")
    assert res_login.ok is False
    assert res_login.error == "login_required"
    assert mock_get.call_count == 1


def test_khmer24_plugin_preserved_in_sources_and_skips_cleanly_when_blocked(caplog):
    assert [s.NAME for s in worker.SOURCES] == [
        "telegram",
        "bongthom",
        "jobnet",
        "web",
        "linkedin",
        "khmer24",
        "cambojob",
        "camhr",
        "jobify",
        "reliefweb",
        "aseanworks",
    ]
    assert linkedin in worker.SOURCES
    assert khmer24 in worker.SOURCES
    assert cambojob in worker.SOURCES
    assert camhr in worker.SOURCES
    assert jobify in worker.SOURCES
    assert reliefweb in worker.SOURCES

    blocked_client = MagicMock()
    blocked_client.get.return_value = MagicMock(
        ok=False,
        status_code=403,
        text=None,
        error="cloudflare_challenge_detected",
        stopped_by_rate_limit=False,
    )
    with caplog.at_level(logging.WARNING):
        rows = list(khmer24.fetch(http_client=blocked_client))

    assert rows == []
    assert "Khmer24 source skipped safely" in caplog.text


def test_khmer24_parses_mocked_job_detail_page():
    html = """
    <html><head>
      <script type="application/ld+json">
      {
        "@context": "https://schema.org",
        "@type": "JobPosting",
        "title": "Junior Flutter Developer",
        "hiringOrganization": {"@type": "Organization", "name": "Phnom Penh Tech Co."},
        "jobLocation": {"@type": "Place", "address": {"addressLocality": "Phnom Penh"}},
        "description": "Build Flutter mobile apps for Cambodian job seekers."
      }
      </script>
    </head><body><article><h1>Junior Flutter Developer</h1><p>Phnom Penh Tech Co.</p></article></body></html>
    """
    mock_client = MagicMock()
    mock_client.get.return_value = MagicMock(
        ok=True,
        status_code=200,
        text=html,
        final_url="https://www.khmer24.com/en/jobs/junior-flutter-123.html",
        error=None,
        stopped_by_rate_limit=False,
    )
    raw_rows = list(
        khmer24.fetch(
            detail_urls=["https://www.khmer24.com/en/jobs/junior-flutter-123.html"],
            http_client=mock_client,
        )
    )
    assert len(raw_rows) == 1
    assert raw_rows[0].source_platform == "khmer24"
    parsed = khmer24.parse(raw_rows[0])
    assert parsed.title == "Junior Flutter Developer"
    assert parsed.company == "Phnom Penh Tech Co."


def test_shared_http_and_proxy_tools_remain_source_agnostic():
    for rel in ("app/pipeline/tools/http.py", "app/pipeline/tools/proxy.py"):
        src = (BACKEND_ROOT / rel).read_text(encoding="utf-8").lower()
        for forbidden in ("bongthom", "jobnet", "khmer24", "telegram", "cambojob", "camhr", "jobify", "reliefweb"):
            assert forbidden not in src


def test_camhr_jobify_and_reliefweb_plugins_parse_and_support_optional_proxy():
    defaults = Settings(_env_file=None)
    for name in ("camhr", "jobify", "reliefweb"):
        assert defaults.is_proxy_enabled_for(name) is False

    opted_in = Settings(
        _env_file=None,
        PROXY_ENABLED=True,
        PROXY_URL="http://proxy.example.com:8080",
        PROXY_ENABLED_SOURCES="camhr,jobify,reliefweb",
    )
    for name in ("camhr", "jobify", "reliefweb"):
        assert opted_in.is_proxy_enabled_for(name) is True

    # CamHR mocked detail
    camhr_html = """
    <html><head><script type="application/ld+json">
    {"@context":"https://schema.org","@type":"JobPosting","title":"Credit Officer","hiringOrganization":{"@type":"Organization","name":"ABA Bank"},"jobLocation":{"@type":"Place","address":{"addressLocality":"Phnom Penh"}},"description":"Manage SME loans in Phnom Penh."}
    </script></head><body><article><h1>Credit Officer</h1></article></body></html>
    """
    camhr_client = MagicMock()
    camhr_client.get.return_value = MagicMock(ok=True, status_code=200, text=camhr_html, final_url="https://www.camhr.com/a/job/101", error=None, stopped_by_rate_limit=False)
    camhr_rows = list(camhr.fetch(detail_urls=["https://www.camhr.com/a/job/101"], http_client=camhr_client))
    assert len(camhr_rows) == 1 and camhr_rows[0].source_platform == "camhr"
    assert camhr.parse(camhr_rows[0]).title == "Credit Officer"

    # Jobify mocked detail
    jobify_html = """
    <html><head><script type="application/ld+json">
    {"@context":"https://schema.org","@type":"JobPosting","title":"Mobile Flutter Developer","hiringOrganization":{"@type":"Organization","name":"Tech Cambodia"},"jobLocation":{"@type":"Place","address":{"addressLocality":"Phnom Penh"}},"description":"Develop Flutter mobile applications."}
    </script></head><body><article><h1>Mobile Flutter Developer</h1></article></body></html>
    """
    jobify_client = MagicMock()
    jobify_client.get.return_value = MagicMock(ok=True, status_code=200, text=jobify_html, final_url="https://jobify.works/jobs/flutter-1", error=None, stopped_by_rate_limit=False)
    jobify_rows = list(jobify.fetch(detail_urls=["https://jobify.works/jobs/flutter-1"], http_client=jobify_client))
    assert len(jobify_rows) == 1 and jobify_rows[0].source_platform == "jobify"
    assert jobify.parse(jobify_rows[0]).title == "Mobile Flutter Developer"

    # ReliefWeb mocked RSS
    rss_xml = """<?xml version="1.0" encoding="utf-8"?>
    <rss version="2.0"><channel>
      <item>
        <title>Project Coordinator - Phnom Penh</title>
        <link>https://reliefweb.int/job/999999</link>
        <guid>https://reliefweb.int/job/999999</guid>
        <pubDate>Fri, 12 Dec 2026 07:00:00 +0000</pubDate>
        <source>UNDP Cambodia</source>
        <description>&lt;p&gt;Coordinate development projects in Phnom Penh.&lt;/p&gt;</description>
      </item>
    </channel></rss>
    """
    rw_client = MagicMock()
    rw_client.get.return_value = MagicMock(ok=True, status_code=200, text=rss_xml, final_url="https://reliefweb.int/jobs/rss.xml?country=103", error=None, stopped_by_rate_limit=False)
    rw_rows = list(reliefweb.fetch(http_client=rw_client))
    assert len(rw_rows) == 1 and rw_rows[0].source_platform == "reliefweb"
    rw_parsed = reliefweb.parse(rw_rows[0])
    assert rw_parsed.title == "Project Coordinator - Phnom Penh"
    assert rw_parsed.company == "UNDP Cambodia"


def test_cambojob_plugin_extracts_links_parses_and_supports_optional_proxy():
    defaults = Settings(_env_file=None)
    assert defaults.is_proxy_enabled_for("cambojob") is False

    opted_in = Settings(
        _env_file=None,
        PROXY_ENABLED=True,
        PROXY_URL="http://proxy.example.com:8080",
        PROXY_ENABLED_SOURCES="cambojob",
    )
    assert opted_in.is_proxy_enabled_for("cambojob") is True

    listing_html = """
    <html><body>
      <a href="/jobs/jobs-show-22815-.htm">Senior Backend Engineer</a>
      <a href="/about.htm">About</a>
    </body></html>
    """
    detail_html = """
    <html><head>
      <script type="application/ld+json">
      {
        "@context": "https://schema.org",
        "@type": "JobPosting",
        "title": "Senior Backend Engineer",
        "hiringOrganization": {"@type": "Organization", "name": "Phnom Penh FinTech"},
        "jobLocation": {"@type": "Place", "address": {"addressLocality": "Phnom Penh"}},
        "description": "Build scalable FastAPI services in Phnom Penh."
      }
      </script>
    </head><body><article><h1>Senior Backend Engineer</h1><p>Phnom Penh FinTech</p></article></body></html>
    """
    mock_client = MagicMock()
    mock_client.get.side_effect = [
        MagicMock(ok=True, status_code=200, text=listing_html, final_url="https://www.cambojob.com/jobs/jobs_list.htm", error=None, stopped_by_rate_limit=False),
        MagicMock(ok=True, status_code=200, text=detail_html, final_url="https://www.cambojob.com/jobs/jobs-show-22815-.htm", error=None, stopped_by_rate_limit=False),
    ]
    raw_rows = list(cambojob.fetch(http_client=mock_client, max_jobs=5))
    assert len(raw_rows) == 1
    assert raw_rows[0].source_platform == "cambojob"
    parsed = cambojob.parse(raw_rows[0])
    assert parsed.title == "Senior Backend Engineer"
    assert parsed.company == "Phnom Penh FinTech"

    blocked_client = MagicMock()
    blocked_client.get.return_value = MagicMock(ok=False, status_code=403, text=None, error="http_403_blocked", stopped_by_rate_limit=False)
    assert list(cambojob.fetch(http_client=blocked_client)) == []


def test_robots_txt_network_failure_and_503_deny_crawl():
    import requests as req

    client1 = HttpClient(delay=0.0, proxy=False, respect_robots=True)
    with patch("app.pipeline.tools.http.requests.get", side_effect=req.ConnectionError("dns failed")) as mock_get:
        res1 = client1.get("https://example.com/jobs/1")
    assert res1.ok is False
    assert res1.error == "disallowed_by_robots_txt"
    assert mock_get.call_count == 1  # Only robots.txt attempted; target URL never fetched

    client2 = HttpClient(delay=0.0, proxy=False, respect_robots=True)
    robots_503 = MagicMock(status_code=503, text="Service Unavailable")
    with patch("app.pipeline.tools.http.requests.get", return_value=robots_503) as mock_get:
        res2 = client2.get("https://example.com/jobs/2")
    assert res2.ok is False
    assert res2.error == "disallowed_by_robots_txt"
    assert mock_get.call_count == 1


def test_robots_txt_404_allows_crawl():
    client = HttpClient(delay=0.0, proxy=False, respect_robots=True)
    robots_404 = MagicMock(status_code=404, text="Not Found")
    page_200 = MagicMock(status_code=200, url="https://example.com/jobs/1", text="<html>OK</html>")
    with patch("app.pipeline.tools.http.requests.get", side_effect=[robots_404, page_200]) as mock_get:
        res = client.get("https://example.com/jobs/1")
    assert res.ok is True
    assert mock_get.call_count == 2


def test_robots_txt_uses_configured_proxy_when_proxy_enabled():
    cfg = Settings(
        _env_file=None,
        PROXY_ENABLED=True,
        PROXY_URL="http://proxyuser:SecretPass999@proxy.example.com:8080",
        PROXY_ENABLED_SOURCES="bongthom",
    )
    client = HttpClient(delay=0.0, proxy=True, respect_robots=True)
    robots_resp = MagicMock(status_code=200, text="User-agent: *\nDisallow: /private/\n")

    with (
        patch("app.pipeline.tools.proxy.settings", cfg),
        patch("app.pipeline.tools.proxy.requests.get", return_value=robots_resp) as mock_proxy_get,
    ):
        res = client.get("https://www.bongthom.com/private/secret.html")

    assert res.ok is False
    assert res.error == "disallowed_by_robots_txt"
    mock_proxy_get.assert_called_once()
    assert mock_proxy_get.call_args.args[0] == "https://www.bongthom.com/robots.txt"


def test_proxy_error_sanitization_scrubs_credentials_everywhere():
    import requests as req

    proxy_url = "http://proxyuser:UltraSecretPass123@proxy.example.com:8080"
    cfg = Settings(_env_file=None, PROXY_ENABLED=True, PROXY_URL=proxy_url, PROXY_ENABLED_SOURCES="bongthom")

    raw_err = f"Failed via {proxy_url} with password UltraSecretPass123"
    scrubbed = sanitize_proxy_text(raw_err, proxy_url)
    assert "UltraSecretPass123" not in scrubbed
    assert "proxyuser" not in scrubbed
    assert "http://***@proxy.example.com:8080" in scrubbed

    with (
        patch("app.pipeline.tools.proxy.settings", cfg),
        patch("app.pipeline.tools.proxy.requests.get", side_effect=req.ConnectionError(raw_err)),
    ):
        res = fetch_via_proxy("https://www.bongthom.com/rss.xml")

    assert res.ok is False
    assert "UltraSecretPass123" not in (res.error or "")
    assert "proxyuser" not in (res.error or "")


def test_robots_txt_transient_timeout_retries_and_expires_deny_cache():
    import requests as req

    # 1. Single transient Timeout on robots.txt retries once and succeeds
    client1 = HttpClient(delay=0.0, proxy=False, respect_robots=True)
    robots_200 = MagicMock(status_code=200, text="User-agent: *\nAllow: /\n")
    page_200 = MagicMock(status_code=200, url="https://t.me/s/ababankcareer", text="<html>OK</html>")
    with (
        patch("app.pipeline.tools.http.time.sleep"),
        patch(
            "app.pipeline.tools.http.requests.get",
            side_effect=[req.Timeout("read timed out"), robots_200, page_200],
        ) as mock_get,
    ):
        res1 = client1.get("https://t.me/s/ababankcareer")
    assert res1.ok is True
    assert mock_get.call_count == 3

    # 2. Persistent Timeout denies crawl temporarily, then recovers after 30s TTL expires
    client2 = HttpClient(delay=0.0, proxy=False, respect_robots=True)
    with (
        patch("app.pipeline.tools.http.time.sleep"),
        patch("app.pipeline.tools.http.time.monotonic", side_effect=[100.0, 110.0, 135.0, 135.0]),
        patch(
            "app.pipeline.tools.http.requests.get",
            side_effect=[req.Timeout("t1"), req.Timeout("t2"), robots_200, page_200],
        ),
    ):
        denied_1 = client2.get("https://t.me/s/ababankcareer")
        denied_cached = client2.get("https://t.me/s/ababankcareer")
        recovered = client2.get("https://t.me/s/ababankcareer")

    assert denied_1.ok is False and denied_1.error == "disallowed_by_robots_txt"
    assert denied_cached.ok is False and denied_cached.error == "disallowed_by_robots_txt"
    assert recovered.ok is True


def test_aseanworks_plugin_extracts_links_and_parses_structured_dom():
    from app.pipeline.sources import aseanworks

    listing_html = """
    <html><body>
      <a href="/job/74587">Sales Supervisor</a>
      <a href="https://asean-works.com/job/74556">Accountant</a>
      <a href="/contact">Contact</a>
    </body></html>
    """
    detail_html = """
    <html><body>
      <div class="section job-detail-container">
        <div class="info-content">
          <h3>Emerging World Co., Ltd. (EWG)</h3>
          <span>Position : <strong>Sales Supervisor</strong></span>
        </div>
        <div class="job-overview-container">
          <div class="job-overview-item"><h4>Post Date</h4><small>31 December, 2026</small></div>
          <div class="job-overview-item"><h4>Closing Date</h4><small>31 January, 2027</small></div>
          <div class="job-overview-item"><h4>Salary Range</h4><small>$ 600-700 / Month</small></div>
          <div class="job-overview-item"><h4>Jobs Location</h4><small>Banteay Meanchey</small></div>
          <div class="job-overview-item"><h4>Jobs Term</h4><small>Full Time</small></div>
        </div>
        <div class="job-description-container">
          <h3>Jobs Description</h3>
          <div class="description"><p>Lead regional sales team and manage retail distributors across Cambodia.</p></div>
        </div>
        <div class="company-contact-container">
          <div class="company-contact-item">Phone Number 069 455 333</div>
          <div class="company-contact-item">Email Address jobs@asean-works.com</div>
        </div>
      </div>
    </body></html>
    """
    mock_client = MagicMock()
    mock_client.get.side_effect = [
        MagicMock(ok=True, status_code=200, text=listing_html, final_url="https://asean-works.com/job", error=None, stopped_by_rate_limit=False),
        MagicMock(ok=True, status_code=200, text=detail_html, final_url="https://asean-works.com/job/74587", error=None, stopped_by_rate_limit=False),
    ]
    rows = list(aseanworks.fetch(http_client=mock_client, max_jobs=1))
    assert len(rows) == 1
    assert rows[0].source_platform == "aseanworks"
    assert rows[0].source_name == "Asean-Works"
    parsed = aseanworks.parse(rows[0])
    assert parsed.title == "Sales Supervisor"
    assert parsed.company == "Emerging World Co., Ltd. (EWG)"
    assert parsed.location == "Banteay Meanchey"
    assert parsed.salary == "$ 600-700 / Month"
    assert parsed.job_type == "Full Time"
    assert "jobs@asean-works.com" in parsed.contacts


def test_reliefweb_uses_official_api_v2_when_appname_configured():
    import sys
    from app.pipeline.sources import reliefweb

    rw_fetch_mod = sys.modules["app.pipeline.sources.reliefweb.fetch"]
    api_payload = {
        "data": [
            {
                "id": "4243063",
                "fields": {
                    "title": "EOD Technical Advisor",
                    "url": "https://reliefweb.int/job/4243063/eod-technical-advisor",
                    "body": "Support humanitarian mine action operations in Cambodia. Bachelor degree and 5+ years experience required.",
                    "date": {"created": "2026-12-14T12:06:18+00:00", "closing": "2027-01-31T00:00:00+00:00"},
                    "source": [{"name": "Norwegian People's Aid"}],
                    "city": [{"name": "Phnom Penh"}],
                    "country": [{"name": "Cambodia"}],
                },
            }
        ]
    }
    mock_resp = MagicMock(status_code=200)
    mock_resp.json.return_value = api_payload
    cfg = Settings(_env_file=None, RELIEFWEB_APPNAME="jobmatch-cambodia-capstone")
    with (
        patch.object(rw_fetch_mod, "settings", cfg),
        patch.object(rw_fetch_mod.requests, "post", return_value=mock_resp) as mock_post,
    ):
        rows = list(reliefweb.fetch(max_jobs=5))

    assert mock_post.call_count == 1
    assert mock_post.call_args.kwargs["params"] == {"appname": "jobmatch-cambodia-capstone"}
    assert len(rows) == 1
    parsed = reliefweb.parse(rows[0])
    assert parsed.title == "EOD Technical Advisor"
    assert parsed.company == "Norwegian People's Aid"
    assert parsed.location == "Phnom Penh"


def test_cambojob_skips_pinned_seen_vip_ad_and_fetches_newer_jobs():
    listing_html = """
    <html><body>
      <a href="/jobs/jobs-show-22698-.htm">Old Pinned VIP Job</a>
      <a href="/jobs/jobs-show-22915-.htm">Brand New Job</a>
    </body></html>
    """
    detail_html = """
    <html><head>
      <script type="application/ld+json">
      {"@context": "https://schema.org", "@type": "JobPosting", "title": "Brand New Job",
       "hiringOrganization": {"@type": "Organization", "name": "Phnom Penh Co."},
       "description": "Full time role in Phnom Penh with competitive salary."}
      </script>
    </head><body><article><h1>Brand New Job</h1></article></body></html>
    """
    mock_client = MagicMock()
    mock_client.get.side_effect = [
        MagicMock(ok=True, status_code=200, text=listing_html, final_url="https://www.cambojob.com/jobs/jobs_list.htm", error=None, stopped_by_rate_limit=False),
        MagicMock(ok=True, status_code=200, text=detail_html, final_url="https://www.cambojob.com/jobs/jobs-show-22915-.htm", error=None, stopped_by_rate_limit=False),
    ]
    rows = list(
        cambojob.fetch(
            http_client=mock_client,
            known_ids={"https://www.cambojob.com/jobs/jobs-show-22698-.htm"},
            max_jobs=5,
        )
    )
    assert len(rows) == 1
    assert rows[0].source_url == "https://www.cambojob.com/jobs/jobs-show-22915-.htm"




