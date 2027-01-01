/*
 * JobMatch Cambodia Admin Dashboard — Compliant Dataset Import Modal
 * Allows admins to lawfully import JSON job datasets for Import-Only portals
 * (e.g., Khmer24, Workingna) through the existing POST /api/v1/jobs/ingest pipeline.
 */

import { escapeHtml, ingestJob } from "./api.js";

function normalizeImportedRecord(item, sourceKey, sourceLabel) {
  if (!item || typeof item !== "object") return null;
  const pos = item.position && typeof item.position === "object" ? item.position : {};
  const sal = item.salary && typeof item.salary === "object" ? item.salary : {};
  const compObj = item.company && typeof item.company === "object" ? item.company : null;

  const title = String(item.title || pos.title || item.job_title || "").trim();
  const company = String(
    (compObj ? compObj.name : item.company) || item.company_name || item.employer || "Confidential"
  ).trim();
  if (!title) return null;

  const slug = (s) =>
    String(s || "")
      .toLowerCase()
      .replace(/[^a-z0-9\u1780-\u17ff]+/g, "-")
      .replace(/^-+|-+$/g, "")
      .slice(0, 60) || "item";
  const rawUrl = String(item.source_url || item.url || item.link || "").trim();
  const safeSourceUrl = rawUrl || `import://${slug(sourceKey)}/${slug(company)}/${slug(title)}`;

  const toNum = (v) => {
    if (v === null || v === undefined || v === "") return null;
    const n = Number(String(v).replace(/[^0-9.]/g, ""));
    return Number.isFinite(n) && n > 0 ? n : null;
  };

  const rawSkills = Array.isArray(item.skills)
    ? item.skills.map((s) => String(s || "").trim()).filter(Boolean)
    : [];

  return {
    title,
    company: company || "Confidential",
    location: String(item.location || pos.location || "Phnom Penh").trim() || "Phnom Penh",
    description: String(
      item.description || item.job_description || pos.description || `${title} at ${company}`
    ).trim(),
    source: sourceLabel,
    source_url: safeSourceUrl,
    salary_min: toNum(item.salary_min ?? sal.min),
    salary_max: toNum(item.salary_max ?? sal.max),
    salary_currency: String(item.salary_currency || sal.currency || "USD").trim() || "USD",
    is_negotiable: Boolean(item.is_negotiable ?? sal.negotiable ?? false),
    job_type: String(item.job_type || pos.job_type || "full-time").trim() || "full-time",
    experience_level: String(item.experience_level || pos.experience_level || "entry").trim() || "entry",
    work_arrangement: String(item.work_arrangement || "on-site").trim() || "on-site",
    apply_email: String(item.apply_email || item.email || "").trim() || null,
    apply_phone: String(item.apply_phone || item.phone || "").trim() || null,
    apply_telegram: String(item.apply_telegram || item.telegram || "").trim() || null,
    skills: rawSkills,
  };
}

function parseRecordsFromJson(rawText, sourceKey, sourceLabel) {
  const parsed = JSON.parse(rawText);
  const arr = Array.isArray(parsed)
    ? parsed
    : Array.isArray(parsed?.jobs)
      ? parsed.jobs
      : Array.isArray(parsed?.items)
        ? parsed.items
        : Array.isArray(parsed?.data)
          ? parsed.data
          : parsed && typeof parsed === "object"
            ? [parsed]
            : [];
  return arr.map((item) => normalizeImportedRecord(item, sourceKey, sourceLabel)).filter(Boolean);
}

export function openDatasetImportModal({
  sourceKey = "khmer24",
  sourceLabel = "Khmer24",
  onImported = null,
} = {}) {
  document.getElementById("admin-import-overlay")?.remove();

  const overlay = document.createElement("div");
  overlay.id = "admin-import-overlay";
  overlay.className = "confirm-backdrop";
  overlay.setAttribute("role", "dialog");
  overlay.setAttribute("aria-modal", "true");
  overlay.setAttribute("aria-labelledby", "import-modal-title");

  const sampleJson = JSON.stringify(
    [
      {
        title: "Senior Accountant",
        company: "Example Cambodia Co., Ltd.",
        location: "Phnom Penh",
        description:
          "Responsibilities: Manage monthly financial statements, tax filings, and payroll. Requirements: Bachelor degree in Accounting, 3+ years experience.",
        salary_min: 700,
        salary_max: 1000,
        job_type: "full-time",
        experience_level: "mid",
        work_arrangement: "on-site",
        apply_email: "hr@example.com.kh",
        source_url: `https://www.${sourceKey}.com/jobs/sample-1`,
        skills: ["Accounting", "Excel", "Tax"],
      },
    ],
    null,
    2
  );

  overlay.innerHTML = `
    <div class="confirm-card" style="max-width:540px;text-align:left;">
      <div style="display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:10px;">
        <div>
          <h3 id="import-modal-title" class="confirm-title" style="margin:0;">Import ${escapeHtml(sourceLabel)} Dataset</h3>
          <p style="margin:4px 0 0;font-size:12px;color:var(--text-secondary);">
            Compliant JSON ingestion via <code>POST /api/v1/jobs/ingest</code> (auto-classifies, normalizes &amp; deduplicates).
          </p>
        </div>
        <button type="button" id="import-close-x" class="confirm-btn cancel" style="padding:6px 10px;">✕</button>
      </div>

      <div style="display:flex;gap:8px;flex-wrap:wrap;margin-bottom:10px;">
        <label class="confirm-btn cancel" style="cursor:pointer;display:inline-flex;align-items:center;gap:6px;">
          <span>Choose .json File</span>
          <input type="file" id="import-file-input" accept=".json,application/json" style="display:none;" />
        </label>
        <button type="button" id="import-download-sample" class="confirm-btn cancel">Download Sample JSON</button>
      </div>

      <textarea
        id="import-json-text"
        rows="8"
        placeholder="Paste JSON array of job listings here, or choose a .json file above…"
        style="width:100%;box-sizing:border-box;border-radius:12px;border:1px solid var(--border);background:var(--surface-soft, var(--bg));color:var(--text-primary);padding:10px 12px;font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:12px;resize:vertical;"
      ></textarea>

      <div id="import-status-line" style="min-height:20px;margin:8px 0 12px;font-size:12px;color:var(--text-secondary);"></div>

      <div class="confirm-actions" style="justify-content:flex-end;">
        <button type="button" id="import-cancel-btn" class="confirm-btn cancel">Cancel</button>
        <button type="button" id="import-submit-btn" class="confirm-btn primary">Import Jobs</button>
      </div>
    </div>
  `;

  document.body.appendChild(overlay);

  const fileInput = overlay.querySelector("#import-file-input");
  const textArea = overlay.querySelector("#import-json-text");
  const statusLine = overlay.querySelector("#import-status-line");
  const submitBtn = overlay.querySelector("#import-submit-btn");
  const cancelBtn = overlay.querySelector("#import-cancel-btn");
  const closeX = overlay.querySelector("#import-close-x");
  const sampleBtn = overlay.querySelector("#import-download-sample");

  const close = () => {
    document.removeEventListener("keydown", onKeyDown);
    overlay.remove();
  };
  const onKeyDown = (e) => {
    if (e.key === "Escape") close();
  };
  document.addEventListener("keydown", onKeyDown);
  cancelBtn?.addEventListener("click", close);
  closeX?.addEventListener("click", close);
  overlay.addEventListener("click", (e) => {
    if (e.target === overlay) close();
  });

  sampleBtn?.addEventListener("click", () => {
    const blob = new Blob([sampleJson], { type: "application/json" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `${sourceKey}_sample_jobs.json`;
    a.click();
    URL.revokeObjectURL(a.href);
    if (textArea && !textArea.value.trim()) {
      textArea.value = sampleJson;
      statusLine.style.color = "var(--text-secondary)";
      statusLine.textContent = "Loaded 1 sample record into the editor (customize or import directly).";
    }
  });

  fileInput?.addEventListener("change", async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const content = await file.text();
      textArea.value = content;
      const records = parseRecordsFromJson(content, sourceKey, sourceLabel);
      statusLine.textContent = `Loaded ${file.name} (${records.length} valid job record${records.length === 1 ? "" : "s"} ready).`;
      statusLine.style.color = "var(--text-secondary)";
    } catch (err) {
      statusLine.textContent = `Invalid JSON file: ${err.message}`;
      statusLine.style.color = "#ef4444";
    }
  });

  submitBtn?.addEventListener("click", async () => {
    const raw = (textArea?.value || "").trim();
    if (!raw) {
      statusLine.textContent = "Please choose a .json file or paste JSON records first.";
      statusLine.style.color = "#ef4444";
      return;
    }
    let records = [];
    try {
      records = parseRecordsFromJson(raw, sourceKey, sourceLabel);
    } catch (err) {
      statusLine.textContent = `JSON parse error: ${err.message}`;
      statusLine.style.color = "#ef4444";
      return;
    }
    if (!records.length) {
      statusLine.textContent = "No valid job records found (each item needs at least a 'title').";
      statusLine.style.color = "#ef4444";
      return;
    }

    submitBtn.disabled = true;
    submitBtn.textContent = `Importing 0 / ${records.length}…`;
    let imported = 0;
    let duplicates = 0;
    let failed = 0;

    for (let i = 0; i < records.length; i += 1) {
      submitBtn.textContent = `Importing ${i + 1} / ${records.length}…`;
      try {
        const res = await ingestJob(records[i]);
        if (res?.is_duplicate || String(res?.status || "").toLowerCase() === "duplicate") {
          duplicates += 1;
        } else {
          imported += 1;
        }
      } catch (_err) {
        failed += 1;
      }
    }

    submitBtn.disabled = false;
    submitBtn.textContent = "Import Jobs";
    statusLine.style.color = failed && !imported ? "#ef4444" : "#10b981";
    statusLine.textContent = `Done: +${imported} imported, ${duplicates} duplicate(s), ${failed} failed.`;

    if (typeof onImported === "function") {
      await onImported({ sourceKey, sourceLabel, imported, duplicates, failed });
    }
    if (imported > 0 || duplicates > 0) {
      setTimeout(close, 900);
    }
  });
}
