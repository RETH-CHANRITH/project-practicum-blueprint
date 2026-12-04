"""
backend/scripts/run_qa_csv_validation.py
========================================
Dynamic Computer System Validation (CSV: IQ / OQ / PQ) QA Executor.

Instead of pre-filling static PASS strings, this script:
  1. Runs `pytest --junitxml=tests/data/junit_qa_evidence.xml` live against the real backend.
  2. Parses the live JUnit XML results (pass/fail, duration, failure message).
  3. Writes `backend/tests/data/jobmatch_qa_test_cases.csv` dynamically with:
     - Requirement ID (MoSCoW / EP traceability)
     - Honest CSV Stage (IQ = installation/env/DB/model, OQ = functional/RBAC/ETL, PQ = latency/concurrency/throughput)
     - Real Executed At (UTC), Git SHA, Executor, Evidence file, live Actual Result, live Status, Deviation, Reviewer

Usage:
    cd backend && tests/venv/bin/python scripts/run_qa_csv_validation.py
"""

import csv
import getpass
import subprocess
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
JUNIT_XML = ROOT / "tests" / "data" / "junit_qa_evidence.xml"
QA_CSV = ROOT / "tests" / "data" / "jobmatch_qa_test_cases.csv"

# (tc_id, req_id, stage, module, endpoint, priority, scenario, exact_expected, test_file, test_func)
QA_PLAN = [
    # ── IQ: Installation Qualification (real environment, DB, Alembic, MiniLM checks) ──
    ("TC-001", "SYS-IQ-01", "IQ", "Environment", "Python & Dependencies", "High", "Verify Python >= 3.9 and required backend packages installed", "All 7 core Python packages import cleanly", "test_iq_pq_qualification.py", "test_iq_python_and_core_dependencies_installed"),
    ("TC-002", "SYS-IQ-02", "IQ", "Configuration", "app.core.config.settings", "High", "Verify runtime settings and 2-hour (120 min) scraper interval", "API_V1_STR=/api/v1, PostgreSQL URL set, SCRAPER_INTERVAL_MINUTES=120", "test_iq_pq_qualification.py", "test_iq_env_and_required_settings_loaded"),
    ("TC-003", "SYS-IQ-03", "IQ", "Database Schema", "PostgreSQL + Alembic", "High", "Verify Alembic head k1f2a3b4c5d6, 13 tables, 5 raw CHECK constraints, legacy tables dropped", "Alembic=k1f2a3b4c5d6, 13 tables, 5 CHECKs, 0 legacy tables", "test_iq_pq_qualification.py", "test_iq_postgresql_schema_alembic_head_and_check_constraints"),
    ("TC-004", "SYS-IQ-04", "IQ", "AI Model", "Local MiniLM (384-dim)", "High", "Verify paraphrase-multilingual-MiniLM-L12-v2 loads and encodes bilingual text", "Embedding shape == (1, 384)", "test_iq_pq_qualification.py", "test_iq_minilm_model_loaded_384_dimensions"),
    ("TC-005", "EP-01", "IQ", "System Health", "GET /api/v1/health", "High", "API liveness endpoint responds with UTC timestamp", "HTTP 200 with status='ok' and timestamp", "test_health.py", "test_health_check_ep01"),
    ("TC-006", "EP-01", "IQ", "OpenAPI Spec", "GET /docs & /api/v1/openapi.json", "Medium", "Swagger UI and OpenAPI JSON schema available", "HTTP 200; OpenAPI info.title contains 'JobMatch'", "test_health.py", "test_swagger_docs_and_openapi_schema_available"),

    # ── OQ: Operational Qualification (functional, security, ETL, bilingual correctness) ──
    ("TC-007", "EP-02/03/04/05", "OQ", "Auth & Profile", "POST /auth/register, /login, GET/PUT /profile", "High", "Full candidate registration, login, profile read & skill update", "HTTP 201 register -> 200 login -> 200 profile GET/PUT", "test_auth.py", "test_auth_and_profile_flow"),
    ("TC-008", "EP-02/03", "OQ", "Auth & Phone", "POST /auth/register & /login", "High", "Cambodia local phone E.164 normalization, duplicate 409 guard & phone login", "HTTP 201 E.164 -> HTTP 409 duplicate -> HTTP 200 login across formats", "test_auth.py", "test_phone_register_and_login_flow"),
    ("TC-009", "EP-14/15", "OQ", "Email OTP", "POST /auth/otp/send & /verify", "High", "6-digit Email OTP send, wrong code 400, valid code 200, reuse blocked 400", "HTTP 200 send -> 400 wrong -> 200 valid -> 400 reuse", "test_auth.py", "test_email_otp_flow"),
    ("TC-010", "EP-26/27/28", "OQ", "Password Reset", "POST /auth/password/forgot & /reset", "High", "Password reset invalidates old password (401) and accepts new password (200)", "Old password HTTP 401; new password HTTP 200", "test_auth.py", "test_forgot_and_reset_password_flow"),
    ("TC-011", "EP-05", "OQ", "Profile Validation", "PUT /api/v1/profile", "Medium", "Reject negative expected_salary with HTTP 422", "HTTP 422 Unprocessable Entity", "test_auth.py", "test_profile_update_rejects_negative_salary_and_unauthenticated"),
    ("TC-012", "EP-06", "OQ", "Master Skills", "GET /api/v1/skills", "High", "Return normalized multi-industry skill catalog", "HTTP 200 non-empty list containing Flutter & Dart", "test_jobs.py", "test_skills_catalog_ep06"),
    ("TC-013", "EP-07/08", "OQ", "Job Discovery", "GET /api/v1/jobs & /jobs/{id}", "High", "List jobs, keyword search, detail view (200) and missing ID (404)", "HTTP 200 list/search/detail; HTTP 404 for unknown ID", "test_jobs.py", "test_job_discovery_ep07_and_ep08"),
    ("TC-014", "EP-10/11/12", "OQ", "Bookmarks", "POST/GET/DELETE /api/v1/saved-jobs", "High", "Save job (201), list saved (200), remove (200), confirm absent", "HTTP 201 -> 200 present -> 200 delete -> absent", "test_jobs.py", "test_saved_jobs_flow_ep10_ep11_ep12"),
    ("TC-015", "EP-10/11/12", "OQ", "Bookmark Guards", "saved-jobs auth & 404", "Medium", "Reject unauthenticated saved-jobs (401) and unknown job bookmark (404)", "HTTP 401 unauthenticated; HTTP 404 unknown job ID", "test_jobs.py", "test_saved_jobs_auth_and_not_found_guards"),
    ("TC-016", "EP-09", "OQ", "AI Matching", "GET /api/v1/recommendations", "High", "Dual-metric schema (coverage, semantic, ranking_score) & descending rank order", "HTTP 200; ranking_score sorted strictly descending", "test_recommendations.py", "TestRankingOrder::test_sorted_by_ranking_score_descending"),
    ("TC-017", "EP-21", "OQ", "AI Career Chat", "POST /api/v1/chat", "High", "Auth 401, empty 422, missing job 404, online Gemini & offline MiniLM fallback", "Exact 401/422/404; HTTP 200 online & offline fallback", "test_gemini_integration.py", "test_ep21_chat_auth_validation_online_and_offline_fallback"),
    ("TC-018", "F-04", "OQ", "Hybrid Classifier", "job_classifier.classify_job", "High", "Unseen specific role falls back to local MiniLM; generic stays Unknown", "classification_source='minilm' for unseen role; 'rule' Unknown for generic", "test_classifier.py", "test_classify_job_minilm_fallback_and_generic_guard"),
    ("TC-019", "F-04", "OQ", "Gemini Rescue", "job_classifier.classify_job", "High", "Gemini rescues Unknown role online, rejects hallucinated labels, safe offline", "Valid rescue accepted; hallucinated category ignored; safe offline", "test_classifier.py", "test_classify_job_gemini_rescue_and_offline_safety"),
    ("TC-020", "EP-18/19/20", "OQ", "Companies", "GET/POST /api/v1/companies", "High", "Company detail, jobs, 404 unknown, and 4-tier company resolution", "HTTP 200 resolved canonical company; HTTP 404 unknown", "test_companies_api.py", "test_get_company_detail_and_jobs_endpoint"),
    ("TC-021", "EP-16/17", "OQ", "Sources Registry", "GET /api/v1/sources", "Medium", "List recruitment sources, filter by platform_type, and handle 404", "HTTP 200 >= 10 sources; platform filters match; HTTP 404 unknown", "test_sources.py", "test_get_source_detail_and_404"),
    ("TC-022", "ETL-01", "OQ", "Bronze -> Gold ETL", "PostgreSQL CHECK Invariants", "High", "DB CHECK constraints reject invalid status/platform and missing lineage/reason", "PostgreSQL raises IntegrityError on all 4 invariant violations", "test_raw_pipeline.py", "test_db_check_constraints_enforce_strict_invariants"),
    ("TC-023", "ETL-02", "OQ", "Bronze -> Gold ETL", "Stage 1 Decoupling (process_immediately=False)", "High", "Stage 1 writes only pending raw row (0 writes to job_listings); Stage 2 promotes", "0 job_listings writes in Stage 1; clean promotion + lineage in Stage 2", "test_raw_pipeline.py", "test_stage1_only_web_scrape_decoupled_from_stage2"),
    ("TC-024", "ETL-03", "OQ", "Bronze -> Gold ETL", "Stage 2 Quality Gate", "High", "Volunteer and stub posts rejected in raw_scraped_jobs and never enter job_listings", "processing_status='rejected', processed_job_id=None, 0 gold writes", "test_raw_pipeline.py", "test_stage2_rejects_volunteer_and_generic_posts_without_polluting_gold"),
    ("TC-025", "EP-29/30", "OQ", "Admin Raw API", "GET /admin/raw-jobs & POST /process", "High", "Admin RBAC (candidate 403, admin 200) and Stage 2 batch processor", "Candidate HTTP 403; Admin HTTP 200 with counts_by_status & failed=0", "test_raw_pipeline.py", "test_admin_raw_jobs_endpoints_and_rbac"),
    ("TC-026", "DEDUP-01", "OQ", "Deduplication", "dedup_manager.save_job_with_dedup", "High", "Anti-phishing: duplicate post with scammer contacts never pollutes primary job", "duplicate_of linked; primary job contacts unchanged", "test_dedup.py", "test_fake_post_different_contact_does_not_pollute_real_job"),
    ("TC-027", "SCRAPE-01", "OQ", "Scraper Security", "scraper.py SSRF & Authwall Guards", "High", "Block masked cards, foreign jobs, LinkedIn profiles, and localhost SSRF", "All unsafe/SSRF/profile URLs rejected cleanly", "test_linkedin_scraper.py", "test_strict_linkedin_guards_masked_foreign_and_non_job_urls"),
    ("TC-028", "RBAC-01", "OQ", "Security & RBAC", "Strict 2-Role Boundary", "High", "Block role escalation on register; 0 employer accounts; 404 employer routes", "DB forces role='user'; 0 invalid roles; employer routes HTTP 404", "test_roles_rbac.py", "test_no_employer_role_and_zero_employer_portal"),
    ("TC-029", "NORM-01", "OQ", "Bilingual Norm", "Khmer & Riel Salary + 25 Provinces", "High", "Khmer numeral Riel, hourly/daily, exact single salary (no 1.3x inflation)", "Exact bounds, currency, period, and province matches", "test_bilingual_normalization.py", "test_salary_normalization_khmer_and_riel"),
    ("TC-030", "CSV-REG-01", "OQ", "Synthetic CSV Suite", "jobmatch_eval_dataset.csv", "Medium", "Verify synthetic CSV schema provenance (labeled_by/labeled_at) & 50/50 balance", "100 synthetic rows (50 Khmer, 50 English) with provenance columns", "test_csv_data_driven.py", "test_csv_dataset_schema_provenance_and_balance"),

    # ── PQ: Performance Qualification (real latency, concurrency, throughput, memory) ──
    ("TC-031", "PERF-PQ-01", "PQ", "API Latency", "GET /api/v1/jobs (20 requests)", "High", "Measure live p50 and p95 latency on paginated job discovery", "p50 < 250ms and p95 < 500ms across 20 live requests", "test_iq_pq_qualification.py", "test_pq_jobs_api_latency_p50_p95"),
    ("TC-032", "PERF-PQ-02", "PQ", "AI Latency", "GET /api/v1/recommendations (8 requests)", "High", "Measure live p95 latency on MiniLM 384-dim AI recommendations", "p95 < 1500ms across 8 live authenticated requests", "test_iq_pq_qualification.py", "test_pq_recommendations_api_latency_p95"),
    ("TC-033", "PERF-PQ-03", "PQ", "Concurrency", "10 Concurrent Threads (/jobs & /health)", "High", "Verify stability under 10 concurrent worker threads (20 requests)", "20/20 HTTP 200 OK with zero exceptions or DB pool failures", "test_iq_pq_qualification.py", "test_pq_concurrent_read_requests_stability"),
    ("TC-034", "PERF-PQ-04", "PQ", "ETL Throughput & RAM", "Stage 2 Pipeline (200 jobs) + MiniLM RSS", "High", "Measure Stage 2 processing throughput and resident memory with MiniLM loaded", "Throughput >= 200 jobs/sec and process RSS < 2560 MB", "test_iq_pq_qualification.py", "test_pq_stage2_etl_throughput_and_memory_footprint"),
]


def _git_sha() -> str:
    try:
        return subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], cwd=str(ROOT), text=True).strip()
    except Exception:
        return "unknown"


def main() -> int:
    test_files = sorted({f"tests/{item[8]}" for item in QA_PLAN})
    executed_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    git_sha = _git_sha()
    executor = getpass.getuser()

    # Build exact pytest node targets so we only run the referenced QA cases fast & live
    targets = [f"tests/{item[8]}::{item[9]}" for item in QA_PLAN]
    cmd = [
        sys.executable, "-m", "pytest", "-q",
        f"--junitxml={JUNIT_XML}",
        *targets,
    ]
    proc = subprocess.run(cmd, cwd=str(ROOT), text=True, capture_output=True)

    # Parse live JUnit XML
    tree = ET.parse(JUNIT_XML)
    root_el = tree.getroot()
    results_by_name = {}
    for tc in root_el.iter("testcase"):
        name = tc.attrib.get("name", "")
        classname = tc.attrib.get("classname", "")
        elapsed = tc.attrib.get("time", "0")
        fail_el = tc.find("failure")
        err_el = tc.find("error")
        skip_el = tc.find("skipped")
        if fail_el is not None:
            status = "FAIL"
            detail = (fail_el.attrib.get("message") or fail_el.text or "Assertion failed").strip().splitlines()[0][:200]
        elif err_el is not None:
            status = "ERROR"
            detail = (err_el.attrib.get("message") or err_el.text or "Runtime error").strip().splitlines()[0][:200]
        elif skip_el is not None:
            status = "SKIPPED"
            detail = (skip_el.attrib.get("message") or "Skipped").strip()[:200]
        else:
            status = "PASS"
            detail = f"Passed in {elapsed}s (verified via live pytest JUnit XML)"
        results_by_name[(classname, name)] = (status, detail)
        results_by_name[name] = (status, detail)

    headers = [
        "Test Case ID",
        "Requirement ID",
        "CSV Stage (IQ/OQ/PQ)",
        "Module",
        "Endpoint / Service",
        "Priority",
        "Test Scenario",
        "Exact Acceptance Criteria",
        "Actual Result (Live)",
        "Status (Live)",
        "Executed At (UTC)",
        "Git SHA",
        "Executor",
        "Evidence Artifact",
        "Deviation",
        "Reviewer / Approver",
        "Automated Test Reference",
    ]

    stage_stats = {"IQ": [0, 0], "OQ": [0, 0], "PQ": [0, 0]}
    out_rows = []
    for tc_id, req_id, stage, mod, ep, prio, scen, exp, tfile, tfunc in QA_PLAN:
        short_name = tfunc.split("::")[-1]
        status, actual = results_by_name.get(short_name, ("NOT_RUN", "Not found in JUnit XML"))
        stage_stats[stage][1] += 1
        if status == "PASS":
            stage_stats[stage][0] += 1

        out_rows.append({
            "Test Case ID": tc_id,
            "Requirement ID": req_id,
            "CSV Stage (IQ/OQ/PQ)": stage,
            "Module": mod,
            "Endpoint / Service": ep,
            "Priority": prio,
            "Test Scenario": scen,
            "Exact Acceptance Criteria": exp,
            "Actual Result (Live)": actual,
            "Status (Live)": status,
            "Executed At (UTC)": executed_at,
            "Git SHA": git_sha,
            "Executor": executor,
            "Evidence Artifact": f"tests/data/junit_qa_evidence.xml ({tfile}::{tfunc})",
            "Deviation": "None" if status == "PASS" else actual,
            "Reviewer / Approver": "Pending Advisor Sign-off",
            "Automated Test Reference": f"{tfile}::{tfunc}",
        })

    with QA_CSV.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=headers)
        w.writeheader()
        w.writerows(out_rows)

    total_pass = sum(p for p, _ in stage_stats.values())
    total_all = sum(t for _, t in stage_stats.values())
    print(f"Dynamic QA Validation CSV generated: {QA_CSV}")
    print(f"JUnit XML Evidence:                 {JUNIT_XML}")
    print(f"Metadata: executed_at={executed_at} | git_sha={git_sha} | executor={executor}")
    print(f"LIVE RESULTS: {total_pass}/{total_all} PASSED")
    for st in ("IQ", "OQ", "PQ"):
        p, t = stage_stats[st]
        print(f"  - {st}: {p}/{t}")
    if proc.returncode != 0:
        print(proc.stdout[-800:])
    return proc.returncode


if __name__ == "__main__":
    raise SystemExit(main())
