# Phase 6.3 — Render Scraper & Source Diagnostics Runbook (Read-Only)

This runbook documents how to diagnose why a registered source (`cambojob`, `reliefweb`, or any of the 8 `telegram` channels) shows `0` active jobs on the live Render deployment (`https://jobmatch-api-dasu.onrender.com`) without weakening `robots.txt` or bypassing access controls.

---

## 1. Check `TELEGRAM_CHANNELS` on Render Dashboard

The Telegram plug-in (`backend/app/pipeline/sources/telegram/fetch.py`) defines 8 `DEFAULT_CHANNELS`:
- `internshipscambodia`, `CBjobopportunity`, `jobifyworks`, `JobNetCambodia`, `opportunityforcambodia`, `Chanelnha`, `cmsmcareers`, `lolccareers`

In `backend/app/services/scrape_service.py`, `settings.TELEGRAM_CHANNELS` overrides `DEFAULT_CHANNELS` whenever it is non-empty.
- **Check:** In Render Dashboard → `jobmatch-api` & `jobmatch-scraper` → **Environment**, verify `TELEGRAM_CHANNELS` is either **unset/empty** (recommended, so all 8 defaults run) or explicitly lists all 8 comma-separated channel handles.

---

## 2. Inspect `jobmatch-scraper` Cron Logs

Each worker cycle (`python -m app.worker --once`) now emits one `INFO` summary line per source via `_log_per_source_summary()` in `backend/app/worker.py`:

```text
Source summary [cambojob]: fetched=0 staged=0 unchanged=0 parsed=0 duplicates=0 rejected=0 failed=0 status=ok
```

Look for:
- `Polite skip: robots.txt unavailable for <origin> (...); denying crawl` — indicates `tools/http.py` fail-closed `robots.txt` behavior triggered by a cloud IP receiving non-200/404/410 (e.g., `403`, `429`, `5xx`, or `5s` timeout).
- `Source '<name>' failed during connect: ...` or `status=blocked:<reason>`.
- High `rejected=...` or `duplicates=...` counts (e.g. Stage 3c quality gate rejections or Stage 4a cross-source dedup).

---

## 3. Query Admin Staging Table (`raw_scraped_jobs`)

With an admin JWT (`POST /api/v1/auth/login`), inspect staged/rejected/duplicate rows per platform:

```bash
curl -s -H "Authorization: Bearer $ADMIN_TOKEN" \
  "https://jobmatch-api-dasu.onrender.com/api/v1/admin/raw-jobs?platform=cambojob"
```

Repeat with `platform=reliefweb` or `platform=telegram` to see whether posts were fetched into `raw_scraped_jobs` and marked `rejected` (with `rejection_reason`), `duplicate` (with `match_reason`), or `pending`.

---

## 4. `robots.txt` Fail-Closed Behavior on Cloud IPs (`tools/http.py`)

In `backend/app/pipeline/tools/http.py` (lines 133–149):
- HTTP `200` → parses `robots.txt` rules (`rp.can_fetch(APP_USER_AGENT, url)`).
- HTTP `404` / `410` → `ALLOW` (RFC 9309: no `robots.txt` exists).
- Any other status (`403`, `429`, `5xx`, or `RequestException`/timeout at `min(5, self.timeout)` seconds) → caches `DENY` for the origin and skips all requests for that cycle.

Local macOS checks returned `robots_http=200, is_allowed=True` for both `https://reliefweb.int/robots.txt` and `https://www.cambojob.com/robots.txt`; if Render's shared cloud IP receives `403`/`429`/timeout on `robots.txt`, `HttpClient` intentionally fails closed rather than crawling without permission.
