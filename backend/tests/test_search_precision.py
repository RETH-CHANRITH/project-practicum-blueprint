"""
backend/tests/test_search_precision.py
======================================
Regression tests for precision, intent-aware bilingual search (`GET /api/v1/jobs?search=...`).

Verifies:
  1. `search=internship` / `search=intern` / `search=កម្មសិក្សា` returns ONLY real internships
     and NEVER leaks `Senior ...`, `Internal Auditor`, `International School`, or `internet banking`.
  2. Multi-word queries (`flutter intern`, `senior python`) enforce AND semantics across concepts.
  3. Specific tech queries (`flutter`) never dilute into unrelated IT/web roles.
  4. Short company queries (`aba`) match `ABA Bank` cleanly without matching `database`.
"""

from app.models.models import JobListing


def _seed_jobs(db):
    rows = [
        JobListing(
            title="QA Intern",
            company="The HEINEKEN Company",
            location="Phnom Penh",
            normalized_location="Phnom Penh",
            description="Assist QA team during 6-month internship program.",
            job_type="internship",
            experience_level="internship",
            source="LinkedIn",
            source_url="https://kh.linkedin.com/jobs/view/sp-1",
            dedup_hash="sp-hash-1",
            is_active=True,
            status="active",
        ),
        JobListing(
            title="Flutter Mobile Developer Intern",
            company="Mekong Digital Labs",
            location="Phnom Penh",
            normalized_location="Phnom Penh",
            description="Build Flutter and Dart screens with senior engineers.",
            job_type="internship",
            experience_level="internship",
            source="Jobify",
            source_url="https://jobify.works/jobs/sp-2",
            dedup_hash="sp-hash-2",
            is_active=True,
            status="active",
        ),
        JobListing(
            title="កម្មសិក្សាផ្នែកគណនេយ្យ",
            company="Angkor Finance",
            location="Phnom Penh",
            normalized_location="Phnom Penh",
            description="ឱកាសកម្មសិក្សាសម្រាប់និស្សិតឆ្នាំទី៤។",
            job_type="internship",
            experience_level="internship",
            source="@internshipscambodia",
            source_url="https://t.me/internshipscambodia/sp-3",
            dedup_hash="sp-hash-3",
            is_active=True,
            status="active",
        ),
        JobListing(
            title="Senior Monitoring, Evaluation, Research & Learning Officer",
            company="iDE (International Development Enterprises)",
            location="Phnom Penh",
            normalized_location="Phnom Penh",
            description="Lead internal M&E systems and mentor junior staff and interns.",
            job_type="full_time",
            experience_level="senior",
            source="ReliefWeb",
            source_url="https://reliefweb.int/job/sp-4",
            dedup_hash="sp-hash-4",
            is_active=True,
            status="active",
        ),
        JobListing(
            title="Internal Auditor, Credit",
            company="Wing Bank",
            location="Phnom Penh",
            normalized_location="Phnom Penh",
            description="Perform internal credit audits across branches.",
            job_type="full_time",
            experience_level="mid",
            source="LinkedIn",
            source_url="https://kh.linkedin.com/jobs/view/sp-5",
            dedup_hash="sp-hash-5",
            is_active=True,
            status="active",
        ),
        JobListing(
            title="DevSecOps Engineer",
            company="ABA Bank",
            location="Phnom Penh",
            normalized_location="Phnom Penh",
            description="Manage internet banking infrastructure and internal CI/CD pipelines.",
            job_type="full_time",
            experience_level="mid",
            source="@ababankcareer",
            source_url="https://t.me/ababankcareer/sp-6",
            dedup_hash="sp-hash-6",
            is_active=True,
            status="active",
        ),
        JobListing(
            title="Senior Python Backend Engineer",
            company="Database Solutions Co.",
            location="Phnom Penh",
            normalized_location="Phnom Penh",
            description="Design Python FastAPI microservices and PostgreSQL database clusters.",
            job_type="full_time",
            experience_level="senior",
            source="JobNet",
            source_url="https://www.jobnet.com.kh/job/sp-7",
            dedup_hash="sp-hash-7",
            is_active=True,
            status="active",
        ),
        JobListing(
            title="IT Support Officer",
            company="CamNet Corp",
            location="Phnom Penh",
            normalized_location="Phnom Penh",
            description="Troubleshoot office printers, Wi-Fi, and internal network cables.",
            job_type="full_time",
            experience_level="junior",
            source="BongThom",
            source_url="https://www.bongthom.com/job/sp-8",
            dedup_hash="sp-hash-8",
            is_active=True,
            status="active",
        ),
    ]
    db.add_all(rows)
    db.commit()


def test_search_internship_excludes_senior_internal_and_international(test_client, test_db):
    _seed_jobs(test_db)

    for q in ("internship", "intern", "កម្មសិក្សា"):
        res = test_client.get(f"/api/v1/jobs?search={q}&limit=50")
        assert res.status_code == 200
        titles = {j["title"] for j in res.json()["jobs"]}
        assert "QA Intern" in titles
        assert "Flutter Mobile Developer Intern" in titles
        assert "កម្មសិក្សាផ្នែកគណនេយ្យ" in titles
        # Must NEVER leak Senior, Internal Auditor, International company, or internet banking!
        assert "Senior Monitoring, Evaluation, Research & Learning Officer" not in titles
        assert "Internal Auditor, Credit" not in titles
        assert "DevSecOps Engineer" not in titles
        assert "IT Support Officer" not in titles


def test_search_multiword_and_specific_tech_precision(test_client, test_db):
    _seed_jobs(test_db)

    # Multi-word: "flutter intern" -> ONLY Flutter Mobile Developer Intern
    res_fi = test_client.get("/api/v1/jobs?search=flutter%20intern&limit=50")
    assert res_fi.status_code == 200
    assert [j["title"] for j in res_fi.json()["jobs"]] == ["Flutter Mobile Developer Intern"]

    # Specific tech: "flutter" -> must NOT dilute into IT Support Officer or DevSecOps Engineer
    res_fl = test_client.get("/api/v1/jobs?search=flutter&limit=50")
    assert res_fl.status_code == 200
    assert [j["title"] for j in res_fl.json()["jobs"]] == ["Flutter Mobile Developer Intern"]

    # Multi-word level + skill: "senior python" -> ONLY Senior Python Backend Engineer
    res_sp = test_client.get("/api/v1/jobs?search=senior%20python&limit=50")
    assert res_sp.status_code == 200
    assert [j["title"] for j in res_sp.json()["jobs"]] == ["Senior Python Backend Engineer"]

    # Company acronym: "aba" -> ABA Bank ONLY, NOT "Database Solutions Co."
    res_aba = test_client.get("/api/v1/jobs?search=aba&limit=50")
    assert res_aba.status_code == 200
    assert [j["company"] for j in res_aba.json()["jobs"]] == ["ABA Bank"]

    # Real-time partial typing on mobile: "flut" -> Flutter, "heinek" -> HEINEKEN
    res_flut = test_client.get("/api/v1/jobs?search=flut&limit=50")
    assert res_flut.status_code == 200
    assert [j["title"] for j in res_flut.json()["jobs"]] == ["Flutter Mobile Developer Intern"]

    res_hei = test_client.get("/api/v1/jobs?search=heinek&limit=50")
    assert res_hei.status_code == 200
    assert [j["company"] for j in res_hei.json()["jobs"]] == ["The HEINEKEN Company"]

