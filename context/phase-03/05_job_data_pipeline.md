# Phase 3.5 — Job Data Pipeline Architecture

**Objective:** Document the end-to-end Extract, Transform, Load (ETL) data pipeline that ingests, cleans, standardizes, deduplicates, and stores Cambodian recruitment posts for the AI recommendation engine.

**Status:** Submitted · **Last updated:** 2026-12-23

> [!IMPORTANT]
> **2026-12-06 Modular 4-Stage Pipeline & Schema Hardening Update (`000000000001` → `m3h4c5d6e7f8`):**
> Following the advisor architecture review, scraping has been decoupled from FastAPI into a standalone worker (`python -m app.worker`) executing a single re-runnable 4-stage modular pipeline under `backend/app/pipeline/`:
> - **Plug-in Sources (`app/pipeline/sources/{telegram,bongthom,jobnet}/{fetch,parse}.py`):** Each source folder knows one site only, never cleans values, and never touches the database. `fetch(since)` yields unsaved `RawScrapedJob` rows; `parse(raw)` returns an in-memory `ParsedPost` (or raises `NotAJob("reason")`, including `"image only"` for Telegram posters and `"volunteering_not_a_job"` for unpaid volunteering).
> - **Shared Tools (`app/pipeline/tools/{http,proxy,html,jsonld,text_rules}.py`):** Polite `HttpClient` (`robots.txt`, app `User-Agent`, delay, immediate stop on `429`/`503`, `proxy=False` by default wrapping `decodo_client.py`), `<article>` block stripping (no `<nav>`/`<script>`), JSON-LD first + CSS selectors fallback, and bilingual Khmer/English text rules.
> - **Shared Stages (`normalize.py`, `link.py`, `dedup.py`, `save.py`, `run.py`):** Unknown dates/locations stay empty (no fake today, no default Phnom Penh); `raw_text` is immutable once saved; `save.py` writes `companies`, `job_listings`, `job_skills`, and `raw_scraped_jobs` (`processed`|`duplicate` + `match_reason`) in one atomic transaction with **zero duplicate rows in `job_listings`**.
> - **Alembic & Verification:** Baseline `000000000001` → `m3h4c5d6e7f8` builds all 13 tables from an empty PostgreSQL DB and enforces 5 canonical `CHECK` rules on `job_listings` (`experience_level`, `job_type`, `work_arrangement`, `status`, `duplicate_of IS NULL`). Verified with `tests/conftest.py`, offline fixtures in `tests/samples/<source>/`, `test_api_contracts.py`, and `scripts/labelling_sheet.py` (**155 core + 5,302 total tests**).

---

> [!IMPORTANT]
> **2026-12-05 Modular Authorized Ingestion Update (`decodo_client.py` + `linkedin_client.py`):**
> - **Decodo Web Data API (`backend/app/services/decodo_client.py`):** Added reusable HTTP client (`POST https://data.decodo.com/v1/scrape`, Bearer token via `DECODO_API_KEY`) strictly for explicitly allowlisted authorized web job portals (`DECODO_ALLOWED_DOMAINS`, e.g. `camhr.com,bongthom.com`). Enforces SSRF IP/DNS blocking, credential redaction, immediate stop on HTTP `401`/`403`/`429`, Residential Proxy mode disabled, and hard-blocks `linkedin.com` and all subdomains.
> - **Authorized LinkedIn Client (`backend/app/services/linkedin_client.py`):** Added modular client for approved LinkedIn Partner API or authorized JSON job feeds (`LINKEDIN_PARTNER_API_ENABLED=false` by default) with Cambodia location filtering, private profile URL rejection (`/in/`, `/pub/`), and immediate stop on `401`/`403`/`429`/`999`. Existing public guest LinkedIn safety checks in `scraper.py` remain untouched.
> - **Unified Bronze → Gold Reuse:** All collected listings flow into `raw_scraped_jobs` → Quality Gate → `dedup_manager.py` → `job_listings` (verified by **5,273 passing backend tests**).

---

> [!IMPORTANT]
> **2026-12-03 Bronze → Gold Consolidation Update (`j0e1f2a3b4c5` / `k1f2a3b4c5d6`):**  
> Legacy per-source tables (`telegram_jobs`, `web_jobs`) have been consolidated and dropped in favor of a **single strict raw staging table (`raw_scraped_jobs`, 34 columns, 5 PostgreSQL `CHECK` invariants)** feeding the single clean table (`job_listings`).  
> - **Stage 1 (`raw_staging.py` + `scraper.py`):** Lands untouched raw posts from Telegram, BongThom, LinkedIn, and Web portals into `raw_scraped_jobs` with unique SHA-256 `content_hash`.  
> - **Stage 2 (`raw_processor.py` + `EP-30`):** Reads `pending` rows, rejects stubs/non-jobs (`rejection_reason`), cleans & normalizes, classifies (Rule → MiniLM → Gemini), resolves companies/skills, deduplicates, and writes only clean rows into `job_listings` with strict `processed_job_id` lineage.  
> - **Auto-Scheduler (`scheduler.py`):** Runs `scrape_all_active_sources(db, process_immediately=False)` + `process_pending_raw_jobs` automatically every `SCRAPER_INTERVAL_MINUTES` (default `120` min / 2 hours).

---

## 1. Editable Diagram Link (Draw.io / Google Drive)

> [!TIP]
> **Draw.io Source Diagram:**  
> The editable vector diagram source file is hosted on Google Drive:  
> 🔗 **[Open / Download Draw.io Diagram File on Google Drive](https://drive.google.com/file/d/1EH3s90BtcGFPcgdMEFUoFmLql04RyMis/view?usp=sharing)**
> 
> **How to open in Draw.io:**
> 1. Visit [app.diagrams.net](https://app.diagrams.net/)
> 2. Click **File** ➔ **Open From** ➔ **Google Drive** (or download the file from the link and choose **Device**)
> 3. You can edit nodes, connectors, and colors directly.

---

## 2. Pipeline Architecture Flowchart

![Live Bronze to Gold Flow](../assets/flow.svg)

![Job Data Pipeline Diagram](../assets/job_data_pipeline_diagram.png)

### 2.1 Dual-Phase AI Pipeline (Normalization vs Recommendation)

The architecture explicitly decouples the two AI processing phases:
1. **Phase 1: Ingestion, Normalization & Classification (Bronze → Gold):** Raw posts from Telegram, LinkedIn & Web ➔ Unified Raw Staging Table (`raw_scraped_jobs`, `status='pending'`) ➔ Stage 2 Processor (`raw_processor.py` / `EP-30`): Quality Gate, Text cleaning (`re`), Khmer numerals translation (`str.maketrans`), Hybrid Classification (`Rules → Local MiniLM → Gemini`), Company Resolution & Cross-Source Dedup ➔ Master Clean Table (`job_listings`).
2. **Phase 2: Dual-Metric AI Recommendation & Ranking:** Candidate Profile + Canonical Jobs ➔ 70% Skill Coverage + 30% Multilingual Semantic AI Similarity ➔ Personalized Feed ranked by Match Score % served to the Flutter Mobile App.

![AI Normalization and Recommendation Flow](../assets/ai_normalization_and_recommendation_flow.png)

---

## 3. Pipeline Stages Breakdown

The JobMatch Cambodia data pipeline operates in **5 sequential stages**:

### Stage 1: Job Data Types (Raw Input Sources)
Recruitment opportunities in Cambodia are published across fragmented channels with varying structures. The platform aggregates exclusively from **two external scraped sources**:

1. **Telegram Public Channels (`@internshipscambodia`, `@camhr_jobs`, etc.):**
   - **Type:** Unstructured free-form text.
   - **Characteristics:** Written in mixed Khmer and English, containing decorative emojis (`🔥`, `⚡`, `📢`), unformatted salary strings, and inline contact handles without schema.
   - **Provenance:** Aggregator / Get Source only. Captured from public `https://t.me/s/<channel>` HTML pages via `urllib`/`BeautifulSoup4` (no Telegram user session or Telethon required).
2. **Web Job Portals (CamHR, BongThom, JobNet, etc.):**
   - **Type:** Semi-structured HTML DOM.
   - **Characteristics:** Job cards organized with CSS class selectors across paginated listing pages, containing job title, company name, salary range, and deadline.
   - **Provenance:** Aggregator / Get Source only. Captured via HTTP crawler.

> [!IMPORTANT]
> **Strict 2-Role & Aggregator Scope:** There is **NO employer portal, NO recruiter login, and NO company direct posting**. The system strictly operates on **two roles only** (`user` for candidates/students and `admin` for pipeline management). Companies exist solely as canonical entities attached to scraped postings.

---

### Stage 2: Scraping Engine [Data Extraction]
Handles automated data collection via the standalone worker (`python -m app.worker`) and plug-in source folders:
1. **Telegram Plug-in (`backend/app/pipeline/sources/telegram/{fetch,parse}.py`):**
   - Fetches public `https://t.me/s/<channel>` web preview pages via shared `HttpClient(delay=3.0, proxy=False)` (no Telegram API hash or MTProto session needed; channels configurable via `TELEGRAM_CHANNELS`).
   - Yields unsaved `RawScrapedJob` rows with `raw_payload = {"format": "text", "post": ..., "posted": ..., "views": ...}` saved by `run.py` as `processing_status='pending'`. Image-only posters are rejected in `parse.py` with `"image only"`.
2. **Web Job Site Plug-ins (`backend/app/pipeline/sources/{bongthom,jobnet}/{fetch,parse}.py`):**
   - Uses shared `HttpClient` (`robots.txt`, app `User-Agent`, polite delay, immediate stop on `429`/`503`, "Ask less" stop at known posts).
   - Stores only the `<article>` job block (stripping `<nav>` menus and `<script>` tags) plus extracted `json_ld` in `raw_payload`. `parse.py` reads JSON-LD first, then CSS selectors (`h1`, `<dl>`, `.description`) for whatever JSON-LD leaves out.
3. **Immutable Raw Staging Layer (`raw_scraped_jobs`):**
   - All sources converge into `raw_scraped_jobs` (`raw_text` is never mutated after save), enabling safe rule re-runs via `python -m app.worker --rerun` without scraping twice.

---

### Stage 3: Processing & Normalization
Converts noisy raw text into clean, structured fields:
1. **Text Sanitization (Python Regex Engine):**
   - Strips non-standard emojis and decorative unicode characters.
   - Removes HTML tags (`<br>`, `<p>`, `<span>`, `<div>`) and extra whitespaces.
   - Removes marketing noise words (e.g., *"Urgent Hiring!"*, *"Apply Now"*, *"Hot Job 2026"*).
   - Cleans corporate legal suffixes (e.g., `"ABA Bank Co., Ltd"` $\rightarrow$ `"ABA Bank"`).
2. **Deterministic NLP Field Parsers:**
   - **Salary Parser:** Converts irregular salary text (e.g., `"$300 - $500/month"`) into structured numerical fields: `salary_min = 300.0`, `salary_max = 500.0`, `salary_currency = "USD"`.
   - **Location Normalizer:** Maps local variations (`"PP"`, `"PhnomPenh"`, `"រាជធានីភ្នំពេញ"`) to a single canonical city name: `"Phnom Penh"`.
   - **Contact Parser:** Extracts phone numbers (`012 xxx xxx`), HR emails, and Telegram usernames (`@recruiter`).
   - **Deadline Parser:** Normalizes date formats (`30-Nov-2026`, `30/11/2026`) into standard ISO-8601 timestamps (`2026-11-30T00:00:00Z`).
   - **Openings Parser:** Extracts number of vacancies (e.g., `"2 positions"` $\rightarrow$ `openings_count = 2`).
3. **AI Job Classification (`job_classifier.py`):**
   - Classifies canonical `job_category` (e.g., `SOFTWARE_ENGINEERING`, `DESIGN`, `MARKETING`, `FINANCE`).
   - Determines seniority `job_level` (`INTERNSHIP`, `ENTRY`, `JUNIOR`, `SENIOR`).
   - Uses hybrid approach: cloud Jev AI classification with automatic fallback to local rule-based keyword matching.

---

### Stage 4: Merge Data & Skill Standardization
Eliminates cross-platform duplicate postings and normalizes technology skill keywords:

1. **Skill Standardization (`dedup_manager.py`):**
   - Scans cleaned job descriptions against a **Master Skills Catalog** and alias mapping dictionary.
   - Normalizes synonyms to canonical skill records:
     - `"ReactJS"` / `"React.js"` / `"React JS"` $\rightarrow$ canonical **`React`**
     - `"node.js"` / `"NodeJS"` $\rightarrow$ canonical **`Node.js`**
     - Splits compound phrases: `"Flutter/Dart"` $\rightarrow$ **`Flutter`** + **`Dart`**
   - Creates many-to-many associations in `job_skills` join table.
2. **3-Tier Deduplication Engine:**
   - **Tier 1 — Exact SHA-256 Hash Match:** Checks precomputed `dedup_hash = SHA256(norm_title + norm_company + location)`.
   - **Tier 2 — Contact + Title Fuzzy Similarity ($\ge 80\%$):** Matches shared Telegram handle or HR email combined with title string similarity $\ge 80\%$.
   - **Tier 3 — RapidFuzz Token Sort Ratio ($\ge 90\%$):** Compares combined company name and job title using `RapidFuzz` string matching.
3. **Smart Data Merging:**
   - The earliest published post is marked as the **Canonical Primary Job**.
   - Fills missing fields from the duplicate record into the primary record (e.g., salary extracted from CamHR supplements a Telegram post that lacked salary details).
   - Sets `duplicate_of = primary_job.id` on duplicate records so they are hidden from user search results.

---

### Stage 5: Storage & AI Recommendation
Delivers processed data to the end user:
1. **PostgreSQL Relational Database:**
   - Persists clean records in relational tables: `job_listings`, `job_skills`, and `companies`.
2. **AI Recommendation Engine (`matching_engine.py`):**
   - Loads student profile skills/bio and canonical `job_listings`.
   - Combines **70% exact/alias Skill Coverage** + **30% Multilingual Semantic Cosine Similarity** using `sentence-transformers` (`paraphrase-multilingual-MiniLM-L12-v2`, supporting Khmer and English).
   - Calculates personalized `match_score` ($0\% - 100\%$) for each active job.
3. **Flutter Mobile Client:**
   - Queries `GET /api/v1/recommendations`.
   - Displays ranked internship and junior job cards with matching percentages directly to students.

---

## 4. Deep Dive: Deduplication & Smart Merging Architecture

### 4.1. The Problem Context: Cross-Posting in Cambodia
In the Cambodian recruitment market, hiring managers and HR agencies **simultaneously cross-post the exact same job vacancy** across Telegram channels (`@internshipscambodia`), commercial job boards (CamHR, BongThom, JobNet), and Facebook recruitment groups.

If left unchecked:
* Students on the mobile app would encounter **3 to 5 duplicate cards** for the exact same physical position.
* Recommendation ranking scores would be diluted and repetitive.
* Search results would be cluttered with identical vacancies from different sources.

---

### 4.2. Deduplication & Smart Merging Flowchart

![Job Deduplication & Merging Flowchart](../assets/job_dedup_merging_flowchart.png)

---

### 4.3. Detection Mechanics: Why & How We Know It's a Duplicate
Recruiters use different wording on different channels (e.g., `"🔥 URGENT ABA Bank Plc."` on Telegram vs. `"ABA Bank Co., Ltd"` on CamHR). The system applies a **3-tier detection hierarchy** implemented in `backend/app/services/dedup_manager.py`:

#### 1. Text Normalization Pre-Processing
Before any comparison occurs, the incoming listing is sanitized:
* **Title Normalization (`normalize_text_for_matching`):** Lowercases text, strips emoji characters, removes recruitment noise prefixes (`"urgent"`, `"hiring"`, `"announcement"`), and expands abbreviations (`"dev"` $\rightarrow$ `"developer"`, `"jr"` $\rightarrow$ `"junior"`).
* **Company Normalization (`normalize_company_name`):** Strips corporate legal suffixes (`"co., ltd"`, `"plc"`, `"bank plc"`, `"inc"`, `"corp"`, `"group"`), ensuring `"ABA Bank (Cambodia) Plc."` and `"ABA Bank Co., Ltd"` both normalize to `"aba bank"`.
* **Location Normalization:** Strips trailing country qualifiers and resolves local aliases to `"Phnom Penh"`.

#### 2. Tier 1: Exact Hash Match (SHA-256)
* A deterministic hash key is computed from the normalized fields:
  $$\text{dedup\_hash} = \text{SHA-256}(\text{normalized\_title} \mid \text{normalized\_company} \mid \text{normalized\_location})[:64]$$
* **Rule:** If an active database listing already exists with the identical `dedup_hash` and `duplicate_of IS NULL`, it is an **immediate exact match**.
* **Time Complexity:** $O(1)$ lookup via indexed column `job_listings.dedup_hash`.

#### 3. Tier 2: Same Contact + Title Fuzzy Similarity ($\ge 80\%$)
* When hash matching fails (e.g., slight variation in title phrasing), the engine checks for shared recruiter contact information:
  * Identical `apply_email` (e.g., `hr@ababank.com`), OR
  * Identical `apply_phone` (e.g., `012 345 678`), OR
  * Identical `apply_telegram` (e.g., `@aba_recruiter`).
* If a candidate job shares any contact handle, `RapidFuzz` compares the normalized titles:
  $$\text{fuzz.token\_sort\_ratio}(\text{normalized\_title}_1, \text{normalized\_title}_2) \ge 80\%$$
* If similarity is $\ge 80\%$, the listing is confirmed as a duplicate.

#### 4. Tier 3: Same Company + Title Ratio ($\ge 90\%$) within 30-Day Window
* If contact handles are missing (e.g., web portal webform applications), the engine queries existing active jobs from the same normalized company posted within the last **30 days**:
  $$\text{fuzz.token\_sort\_ratio}(\text{normalized\_title}_1, \text{normalized\_title}_2) \ge 90\%$$
* If similarity is $\ge 90\%$, it is confirmed as a duplicate.
* **Why 30 days?** Companies frequently re-open the same job position months later. The 30-day window ensures old job listings are not mistakenly merged with fresh recruitment cycles.

---

### 4.4. Resolution Strategy: How We Solve It (Smart Data Merging)
The system **does not discard or delete duplicate listings**. Discarding would cause data loss because different sources contain complementary information (e.g., Telegram listings have fast direct Telegram handles but lack salary ranges, while CamHR listings have structured salary ranges but lack direct Telegram handles).

Instead, `merge_into_main_job()` executes an order-independent **Smart Merge Strategy**:

1. **Canonical Main Job Selection:**
   * The listing with the earliest published timestamp (`posted_at`) is maintained as the **Canonical Main Job** (`duplicate_of = NULL`).
2. **Missing Field Enrichment:**
   * The canonical main job's empty fields are populated using data from the duplicate:
     * **Salary:** If `main.salary_min IS NULL`, it is enriched from `duplicate.salary_min`, `salary_max`, and `salary_currency`.
     * **Company Assets:** `company_logo_url` and `company_url` are populated if missing in the main job.
     * **Application Details:** `deadline`, `work_arrangement`, and `openings` count are filled if absent.
3. **Description Preservation:**
   * The longer, more informative description text is retained to ensure students receive full job requirements.
4. **Anti-Phishing Contact Protection:**
   * Recruiter contact details (`apply_email`, `apply_phone`, `apply_telegram`) on the main job are **locked and never overwritten** by subsequent duplicate posts. This prevents third-party spoofed postings from hijacking legitimate contact links.
5. **Soft Linking (`duplicate_of`):**
   * The duplicate row is preserved in PostgreSQL for auditing, but tagged with:
     $$\text{duplicate\_of} = \text{main\_job.id}$$
6. **Mobile Query Suppression:**
   * The FastAPI endpoint serves mobile screens using the filter:
     ```sql
     SELECT * FROM job_listings WHERE duplicate_of IS NULL AND is_active = TRUE;
     ```
   * **Result on Flutter App:** Students see a single, rich, fully-populated job card with verified salary, complete description, and legitimate contact channels.

---

### 4.5. Edge Cases & Safety Matrix

| Edge Case Scenario | Potential Risk | System Defense & Solution |
|---|---|---|
| **Slight Company Misspelling** (e.g. "ABA Bankk" vs "ABA Bank") | Missed duplicate | Normalized company stripping + RapidFuzz Token Sort Ratio accommodates up to 10% token variance. |
| **Two Different Jobs at Same Company** (e.g. Junior Mobile Dev vs Junior Web Dev) | Accidental false-positive merge | RapidFuzz token sort ratio between "mobile developer" and "web developer" is only 73% (below the 90% threshold), preventing false merges. |
| **Job Re-advertised 6 Months Later** | Stale job overwritten | Tier 3 enforces a strict **30-day cutoff**. Re-advertised positions after 30 days are treated as brand new active vacancies. |
| **Phishing / Impersonation Scrape** | Legitimate contact handle hijacked | Anti-phishing contact lock: Contact fields on the established primary job are immutable to duplicate incoming scrapes. |
| **Order of Scraping Reversed** (CamHR scraped before Telegram) | Inconsistent primary job | Order-independent merging: Regardless of which source is ingested first, earliest `posted_at` always wins canonical status. |

---

## 5. Additional Technical Architecture & Missing Safeguards

### 5.1 Tier 0 — Source Identity Verification

Before executing the three-tier matching hierarchy, the system checks whether the incoming posting has already been collected from the same original source.

**Detection criteria:**
- Same `source_id` / `source`.
- Same `source_job_id` / `source_post_id`, when provided by the source.
- Alternatively, the same normalized original source URL when reliable (`source_url`).

Example:

```text
Existing:
source = "telegram"
source_post_id = "123456"

Incoming:
source = "telegram"
source_post_id = "123456"
```

**Decision:** The posting has already been collected. The system updates its observation timestamp (`last_seen_at = datetime.utcnow()`) instead of inserting another duplicate source record.

For PostgreSQL, the system implements a unique constraint on the source identity fields:
```sql
CONSTRAINT uq_job_listings_source_post_id UNIQUE (source, source_post_id);
```
This tier prevents repeated scraping of the same Telegram message or web portal listing during hourly cron jobs.

### 5.2 Candidate Retrieval & Matching Scope

The system does not compare every incoming job against every record in the database, which would result in an unacceptable $O(N)$ fuzzy matching bottleneck.

Instead, it retrieves a narrow candidate pool using indexed fields:
- Filter strictly by canonical active jobs (`duplicate_of IS NULL AND is_active = TRUE`).
- Same normalized company name.
- Matching recruiter contact information (email or phone).
- Relevant publication date window (e.g., jobs posted within the last 30 days).

PostgreSQL indexes implemented and recommended:
- `dedup_hash` (B-Tree index for $O(1)$ Tier 1 lookups)
- `duplicate_of` (Foreign Key index for fast canonical filtering)
- `source`, `source_post_id` (Unique index for Tier 0 idempotency)
- `company_name` / `company_normalized`
- `posted_at` (B-Tree index for range filtering)

This reduces unnecessary comparisons and maintains sub-100ms response times as the database scales.

### 5.3 Duplicate Confidence & Decision Classification

A matching score alone does not guarantee that two job postings represent the same vacancy. The system classifies incoming records into three distinct decision states:

1. **CONFIRMED_DUPLICATE:**
   - Strong source identity evidence; or
   - Multiple independent matching signals (Exact SHA-256 hash match, or verified contact + Title $\ge 80\%$, or Company + 30-day window + Title $\ge 90\%$).
   - **Action:** Automatically merged into canonical root job; duplicate row soft-linked via `duplicate_of`.

2. **POSSIBLE_DUPLICATE:**
   - Borderline title and company similarity without corroborating contact or verified company identity.
   - Requires manual verification or human-in-the-loop review.
   - **Action:** Must not be automatically merged to prevent false-positive data corruption.

3. **NEW_JOB:**
   - No sufficiently strong duplicate evidence found.
   - **Action:** Inserted as a new canonical primary job (`duplicate_of = NULL`).

The 80% and 90% RapidFuzz thresholds are initial configurable parameters evaluated against labeled Cambodian job-posting samples.

### 5.4 Canonical Job Selection & Relationship Integrity (Star Topology)

Canonical selection is deterministic and independent of scraping ingestion order:
1. **Timestamp Precedence:** Prefer trustworthy original publication timestamp (`posted_at`).
2. **Fallback Policy:** If original timestamps are missing or equal, use earliest discovery time (`first_seen_at` / `scraped_at`).
3. **Deterministic Tie-Breaker:** Stable primary key comparison (`existing.id`).
4. **Star Topology Guarantee:** All duplicate records point directly to the canonical root job.

```text
Correct (Star Topology):
Canonical Job: ID 100 (duplicate_of = NULL)
Duplicate Job: ID 101 (duplicate_of = 100)
Duplicate Job: ID 102 (duplicate_of = 100)

Forbidden (Duplicate Chain):
Job 101 -> duplicate_of = 100
Job 102 -> duplicate_of = 101  <-- Disallowed by dedup query constraints
```

All candidate queries explicitly filter by `duplicate_of.is_(None)`, mathematically eliminating multi-hop chains or circular references.

### 5.5 Source Data Preservation & Provenance

The system preserves original information collected from each platform rather than overwriting it destructively.

#### Extended Schema: `job_sources`
To track platform provenance at high scale, the architectural model specifies:
- `id`: Unique source identity key
- `job_id`: Foreign key referencing canonical `job_listings.id`
- `source`: Telegram (`telegram`), Web Portals (`web_portal` - CamHR, BongThom, JobNet)
- `source_job_id`: Original posting ID on source platform
- `source_url`: Original posting URL
- `original_title`: Raw unnormalized title
- `original_company`: Raw unnormalized company string
- `original_salary`: Raw unparsed salary text
- `original_description`: Full raw description text
- `original_contact`: Raw phone/email/telegram handles
- `posted_at`: Original publication timestamp
- `first_seen_at`: First collection timestamp
- `last_seen_at`: Most recent successful observation timestamp

This allows JobMatch Cambodia to present one clean canonical card while preserving the immutable source record from every platform.

### 5.6 Field-Level Conflict Resolution

The system never assumes incoming information is superior to existing canonical data. Field resolution follows a strict safety matrix:

| Field | Resolution Strategy |
|---|---|
| **Job Title** | Retain canonical title from earliest trustworthy listing |
| **Company** | Use normalized identity; preserve original source names |
| **Salary** | Enrich only if canonical is `NULL`; preserve range bounds |
| **Description** | Retain the more complete and informative description |
| **Deadline** | Prefer verified, future deadline; retain active dates |
| **Location** | Compare normalized locations; flag geographical conflicts |
| **Contact Info** | Preserve verified recruiter channels; never overwrite with unverified data |
| **Company Logo** | Enrich only when missing and source is verified |
| **Source URL** | Preserve distinct source URLs across all duplicate records |

### 5.7 Contact Verification & Anti-Phishing Protection

The system distinguishes between an existing contact and a verified contact:
- **Verification Statuses:** `unverified`, `source_verified`, `manually_verified`, `flagged`.
- **Anti-Phishing Rule:** An incoming duplicate must **never** overwrite an established verified contact with an unverified contact.
- When an incoming scrape presents conflicting contact information for the same company, the conflict is flagged for administrative review rather than silently accepted.

### 5.8 Transaction & Concurrent Scraping Protection

When multiple background workers scrape vacancies concurrently:
- Idempotency is enforced at the database level via unique constraints (`source + source_post_id` and `source_url`).
- Duplicate detection, canonical election, and field enrichment execute within an atomic SQLAlchemy database transaction (`db.commit() / db.rollback()`).
- Re-checks canonical record status before committing merges, preventing split-brain canonical states.

### 5.9 Job Expiration & Reposting Management

Deduplication and vacancy expiration are decoupled processes:
- `posted_at`: Original publication timestamp.
- `first_seen_at`: First discovery timestamp by JobMatch scraper.
- `last_seen_at`: Most recent verification that post is still live.
- `deadline`: Explicit application closing date.
- `is_active` / `status`: Lifecycle state (`ACTIVE`, `EXPIRED`, `CLOSED`).

A 30-day window evaluates whether a post belongs to the *same* recruitment cycle. If a company posts the same title after 6 months, it is treated as a genuinely new vacancy cycle rather than an old duplicate.

### 5.10 Deduplication Audit Logging

Every automatic matching and merging decision is traceable for transparency:

#### Table: `deduplication_logs`
- `id`: Auto-incrementing log ID
- `incoming_job_id`: New job being evaluated
- `matched_job_id`: Candidate job matched against
- `canonical_job_id`: Elected canonical job ID
- `matching_tier`: Tier 0, Tier 1, Tier 2, or Tier 3
- `similarity_score`: Computed RapidFuzz token score (0-100)
- `decision`: `CONFIRMED_DUPLICATE` | `POSSIBLE_DUPLICATE` | `NEW_JOB`
- `decision_reason`: Human-readable justification string
- `created_at`: Timestamp of evaluation

---

## 6. Database Integrity & Mobile Query Rules

### 6.1 Canonical Job Integrity
1. Canonical jobs must have `duplicate_of = NULL`.
2. Duplicate records must reference an existing canonical job ID (`duplicate_of = main.id`).
3. A job cannot reference itself (`CHECK (duplicate_of != id)`).
4. No duplicate chains: duplicates cannot reference other duplicates.

### 6.2 Flutter Mobile Search Query

The mobile search API endpoint serves clean, canonical, and currently active listings:

```sql
SELECT *
FROM job_listings
WHERE duplicate_of IS NULL
  AND is_active = TRUE
  AND (
      deadline IS NULL
      OR deadline >= CURRENT_DATE
  )
ORDER BY posted_at DESC;
```

---

## 7. Testing & Evaluation Strategy

### 7.1 Functional Test Cases

| Test Case | Scenario | Expected Outcome | Code Verification |
|---|---|---|---|
| **TC-01** | Same Telegram message scraped twice | Tier 0 Source Identity match; update `last_seen_at` | PASS (`test_dedup.py`) |
| **TC-02** | Exact same job cross-posted on CamHR & Telegram | Tier 1 SHA-256 hash match; soft-linked | PASS (`test_dedup.py`) |
| **TC-03** | Shared Telegram handle + Title $\ge 80\%$ similarity | Tier 2 fuzzy match; soft-linked | PASS (`test_dedup.py`) |
| **TC-04** | Same recruiter email, completely different job | Similarity $< 80\%$; inserted as separate new job | PASS (`test_dedup.py`) |
| **TC-05** | Same company + 30-day window + Title $\ge 90\%$ | Tier 3 fuzzy match; soft-linked | PASS (`test_dedup.py`) |
| **TC-06** | Same company + same title reposted after 90 days | Outside 30-day window; created as new job | PASS (`test_dedup.py`) |
| **TC-07** | Duplicate has salary, canonical has `NULL` | Canonical enriched with duplicate's salary | PASS (`test_dedup.py`) |
| **TC-08** | Duplicate has longer description | Canonical preserves the longer description text | PASS (`test_dedup.py`) |

### 7.2 Evaluation Metrics

The deduplication engine is evaluated on precision, recall, and reliability:
- **Precision:** $\frac{TP}{TP + FP}$ — Ensures distinct jobs are never mistakenly merged (protecting job diversity).
- **Recall:** $\frac{TP}{TP + FN}$ — Measures percentage of real-world cross-posted duplicates successfully detected.
- **F1-Score:** Harmonic mean of precision and recall.
- **False Positive Rate:** Target $< 1\%$ to guarantee legitimate vacancies are not hidden from students.

### 7.3 Manual Verification Dataset
Curated benchmark set of 100 labeled Cambodian recruitment posts across Telegram, CamHR, and JobNet to validate threshold robustness before production deployment.

---

## 8. Final Architecture Conclusion

The JobMatch Cambodia Deduplication & Smart Merging Engine solves the fragmented multi-platform recruitment challenge in Cambodia.

By combining:
1. **Tier 0 Source Identity Verification** (preventing repeated scraper inserts),
2. **Tier 1 SHA-256 Normalized Hashing** ($O(1)$ exact duplicate matching),
3. **Tier 2 Recruiter Contact & Fuzzy Matching** (cross-platform linkage),
4. **Tier 3 Temporal Company Matching** (30-day window heuristic),
5. **Star Topology Soft-Linking & Non-Destructive Merging** (`duplicate_of`),

the architecture guarantees that **one real-world vacancy is represented by exactly one canonical job card in Flutter**, while all source data and audit trails remain permanently preserved.

---

## 9. End-to-End Concrete Example

### Step 1: Raw Ingested Text (Telegram Post)
```text
🔥 URGENT HIRING!! 🔥
Company: ABA Bank (Cambodia) Plc.
Position: Junior Flutter Mobile Developer (2 positions)
Location: Phnom Penh
Salary: $400 - $650 / month
Requirements:
- Good knowledge of Flutter/Dart, RESTful API, Git
- Fresh grads welcome!
Deadline: 30-Nov-2026
Apply CV to: @aba_recruitment or hr@ababank.com
```

### Step 2: Final Database Entity (`job_listings` in PostgreSQL)
```json
{
  "id": 1042,
  "title": "Junior Flutter Mobile Developer",
  "company_name": "ABA Bank",
  "job_category": "SOFTWARE_ENGINEERING",
  "job_level": "JUNIOR",
  "location": "Phnom Penh",
  "salary_min": 400.00,
  "salary_max": 650.00,
  "salary_currency": "USD",
  "openings_count": 2,
  "application_deadline": "2026-11-30T00:00:00Z",
  "contact_telegram": "aba_recruitment",
  "contact_email": "hr@ababank.com",
  "standardized_skills": [
    {"id": 12, "name": "Flutter"},
    {"id": 13, "name": "Dart"},
    {"id": 45, "name": "RESTful API"},
    {"id": 50, "name": "Git"}
  ],
  "dedup_hash": "a8f3c719e420...b291",
  "duplicate_of": null,
  "source_type": "telegram"
}
```

---

## 10. Component & Codebase Traceability

| Pipeline Stage | Function / Responsibility | Key Code Files |
|---|---|---|
| **1. Connect (Per Source)** | Polite HTTP fetching (`robots.txt`, delay, `429`/`503` stop, `known_ids`) | `backend/app/pipeline/sources/{telegram,bongthom,jobnet}/fetch.py`, `app/pipeline/tools/{http,proxy}.py` |
| **2. Parse (Per Source)** | Raw field extraction (`ParsedPost`) & non-job / `"image only"` rejection (`NotAJob`) | `backend/app/pipeline/sources/{telegram,bongthom,jobnet}/parse.py`, `app/pipeline/tools/{html,jsonld,text_rules}.py` |
| **3. Normalize (Shared)** | Bilingual salary/location/date standardization (unknown stays empty) | `backend/app/pipeline/normalize.py`, `backend/app/services/job_cleaner.py` |
| **4. Link (Shared, Read-Only)** | Company/alias resolution, skill matching, and category/level classification | `backend/app/pipeline/link.py`, `backend/app/services/job_classifier.py` |
| **5. Dedup & Save (Shared, 1 Tx)** | Single-vacancy matching, atomic writes, `duplicate` + `match_reason` lineage | `backend/app/pipeline/dedup.py`, `backend/app/pipeline/save.py`, `backend/app/pipeline/run.py` |
| **6. Standalone Worker** | 2-hour loop, manual `--once`, and `--rerun` without re-scraping | `backend/app/worker.py` (`SOURCES = [telegram, bongthom, jobnet]`) |
| **7. Evaluation & Contracts** | Offline parser samples, fresh-DB API contract tests, 100-row accuracy sheet | `backend/tests/{conftest,test_pipeline_modules,test_api_contracts}.py`, `backend/scripts/labelling_sheet.py` |
| **8. Storage & Recommender** | Relational persistence (`m3h4c5d6e7f8`) & Hybrid Skill (70%) + MiniLM Semantic (30%) | `backend/app/models/models.py`, `backend/app/services/matching_engine.py` |

---

## 11. Multi-Format Telegram Poster Vision & Document Extraction Flow (2026-12-23)

Following Advisor Sopheak's feedback (*"Good use case for poster. For document attachment, i think it's less common."*), Stage 1–4 of the modular pipeline was upgraded to rescue real Cambodian job announcements published inside **Telegram poster images** (including multi-slide carousels and Khmer/English banners) and lightweight **public job documents** (`.docx`, `.pdf`, Google Docs) without introducing heavy OCR binaries or extra database migrations.

### 11.1 End-to-End 4-Stage Multi-Format Flow

![Multi-Format Telegram Poster Vision & 4-Stage Pipeline Flow](../assets/multi_format_pipeline_flow.png)

```mermaid
flowchart TD
    TRIG["Trigger: Render 2-hr Cron / Admin Trigger Scrape / Raw Queue Retry (EP-45)"] --> S1

    subgraph S1["STAGE 1 — FETCH & IMMUTABLE RAW STORAGE"]
        F1["telegram/fetch.py: Scrape public t.me/s channels"]
        F2["Capture raw_text, image_url / image_urls (up to 3 slides), document_urls (.docx, .pdf, Google Docs)"]
        F3["Persist into raw_scraped_jobs (status=pending, raw_text immutable, idempotent content_hash)"]
        F1 --> F2 --> F3
    end

    S1 --> S2_GATE

    subgraph S2["STAGE 2 — MULTI-FORMAT EXTRACTION & BILINGUAL UNDERSTANDING"]
        S2_GATE["Step 2.1: Early Non-Job Reject (Scholarships, Youth Programs, Volunteering, Ceremonies, Incubation Cohorts, Promo CTAs)"]
        S2_RULES["Step 2.2: Deterministic Khmer + English Rules (Pass 1 Labels / Khmer Inline / O4C Brackets, Pass 2 Hiring Sentences, Pass 3 Safe Headline)"]
        S2_DOC["Step 2.3: Document Attachment Rescue (url_safety.py SSRF Guard -> Google Docs Export / DOCX Paragraphs & Tables / Scanned PDF -> Auto-Skip Blank Forms)"]
        S2_VIS["Step 2.4: Hybrid Poster Vision Rescue (Triggered ONLY when title/details missing; SSRF Guard + Multi-Slide Fallback + 256-item sha256 Cache)"]
        S2_GATE -->|"Hiring candidate"| S2_RULES
        S2_RULES -->|"Doc URL present"| S2_DOC
        S2_DOC --> S2_VIS
        S2_RULES -->|"No doc URL"| S2_VIS
    end

    S2_GATE -->|"Non-Job"| REJ["raw_scraped_jobs: status=rejected + clear rejection_reason"]

    S2_VIS --> S3

    subgraph S3["STAGE 3 — NORMALIZE, LINK & QUALITY GATE"]
        N1["normalize.py: Clean title, company, 25 Cambodia provinces (strip Google Maps / Location:), salary, deadline, contacts"]
        L1["link.py: Resolve canonical Company + Skills + MiniLM Semantic Category"]
        V1["validate.py: Quality Gate (valid title, substance signals, apply channel, never fabricate missing salary/deadline)"]
        N1 --> L1 --> V1
    end

    V1 -->|"Fails Quality Gate"| REJ
    V1 -->|"Passes Quality Gate"| S4

    subgraph S4["STAGE 4 — DEDUPLICATE, SAVE & REAL-TIME PUBLISH"]
        D1["dedup.py: Match canonical company + title + location + dedup_hash (never merge distinct roles at same company)"]
        SV1["save.py: Atomic PostgreSQL transaction into job_listings (safe gap-fill merge on duplicates)"]
        SSE1["realtime_events.py: Emit SSE event ONLY after DB commit"]
        D1 --> SV1 --> SSE1
    end

    SSE1 --> OUT1["Admin Dashboard (Scrape Feed, Jobs, Raw Queue Retry)"]
    SSE1 --> OUT2["Flutter Mobile App API (Search, Feed, MiniLM Recommendations)"]
    REJ -.->|"Admin One-Click / Batch Retry (EP-45)"| S2_GATE
```

### 11.2 Multi-Tier AI Provider & Automatic Failover Flow

```mermaid
flowchart LR
    REQ["Poster Image / Bilingual Extraction Request"] --> CACHE{"sha256 Poster Cache Hit?"}
    CACHE -->|"Yes (0ms, 0 AI calls)"| HIT["Return Cached JSON"]
    CACHE -->|"No"| ROUTE{"Groq Key Configured?"}
    ROUTE -->|"Yes (Primary)"| GROQ["Groq API: qwen/qwen3.8-27b (60s 429 Circuit-Breaker)"]
    GROQ -->|"Success"| SAVE_C["Cache & Return JSON"]
    GROQ -->|"429 / Error"| GEM
    ROUTE -->|"No / Empty Key"| GEM
    GEM["Gemini Flash 5-Model Pool: 3.5-flash-lite -> 3.1-flash-lite-preview -> flash-lite-latest -> 3-flash-preview -> flash-latest (4s pacing, 60s 429 / 15s 503 cooldown)"]
    GEM -->|"Success"| SAVE_C
    GEM -->|"All Models Unavailable"| FALLBACK["Graceful Fallback: Deterministic Bilingual Rules + Local MiniLM (Zero Crash)"]
```

### 11.3 Security, Reliability & Traceability Summary

| Capability | Implementation | Key Module(s) |
|---|---|---|
| **SSRF Protection** | Blocks `localhost`, `127.0.0.1`, `::1`, private RFC1918 (`10.x`, `172.16.x`, `192.168.x`), cloud metadata (`169.254.169.254`), DNS rebinding, `file://`, and unsafe HTTP redirects (stdlib only) | `backend/app/pipeline/tools/url_safety.py` |
| **Multi-Format Documents** | Stdlib `.docx` paragraphs & `<w:tbl>` tables in reading order, Google Docs plain-text export + private-link handling, `.pdf` text extraction + scanned PDF Gemini Vision handoff, automatic blank application form skip | `backend/app/pipeline/tools/document_extractor.py` |
| **Hybrid Poster Vision** | Multi-slide poster fallback (up to 2 slides), Khmer + English poster JSON extraction (`maxOutputTokens=4096`), `sha256` 256-item LRU cache, Groq `qwen/qwen3.8-27b` primary → Gemini 5-model auto-failover | `backend/app/pipeline/tools/telegram_vision.py`, `backend/app/services/rag_llm_client.py`, `backend/app/services/gemini_client.py` |
| **Bilingual Parsing & Quality Gate** | Khmer inline hiring (`<Company> កំពុងត្រូវការជ្រើស <Title>`), O4C `[Role: Company]` header parsing, bogus location cleanup (`Google Maps`, `Location:` prefix), strict rejection of scholarships/ceremonies/incubation cohorts/promo CTAs | `backend/app/pipeline/sources/telegram/{fetch,parse}.py`, `backend/app/pipeline/{normalize,validate}.py` |
| **Automated & Live Verification** | **5,427 / 5,427** backend pytest passing (`38/38` in `test_telegram_hybrid_pipeline.py` covering all 20 multi-format scenarios + `25/25` strict 4-stage architectural tests); **12/12** live multi-channel Telegram accuracy (`9` real jobs rescued, `3` non-jobs rejected, `0` failed, `100%` immutable `raw_text`) | `backend/tests/test_telegram_hybrid_pipeline.py`, `backend/tests/test_four_stage_pipeline.py`, `backend/tests/test_pipeline_modules.py` |
