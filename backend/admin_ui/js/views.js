/*
 * JobMatch Cambodia Admin Dashboard — Secondary Views
 */

import { escapeHtml } from "./api.js";
import { formatJobDescription } from "./job_description_formatter.js";
import { animateDynamicPillCounts, renderDynamicCountBadge } from "./pill_counter.js";

const JOBS_PAGE_SIZE = 12;

export function renderSourceLogoBox(rawSource, size = 38) {
  const brand = sourceBrandMeta(rawSource);
  const logoInner = brand.logoUrl
    ? `<img src="${escapeHtml(brand.logoUrl)}" alt="${escapeHtml(rawSource)}" class="source-logo-img" loading="lazy" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" /><span class="source-logo-fallback" style="display:none;background:${brand.color};">${escapeHtml(brand.abbr)}</span>`
    : `<span class="source-logo-fallback" style="background:${brand.color};">${escapeHtml(brand.abbr)}</span>`;
  return `<span class="source-logo-box" style="width:${size}px;height:${size}px;border-radius:${Math.round(size * 0.28)}px;padding:${Math.max(4, Math.round(size * 0.13))}px;">${logoInner}</span>`;
}

function sourceAvatarMeta(rawSource) {
  const s = String(rawSource || "").trim().toLowerCase();
  if (s.includes("camhr")) return { abbr: "CH", color: "#7c3aed" };
  if (s.includes("bongthom")) return { abbr: "BT", color: "#059669" };
  if (s.includes("jobify")) return { abbr: "JF", color: "#2563eb" };
  if (s.includes("jobnet")) return { abbr: "JN", color: "#0284c7" };
  if (s.startsWith("@") || s.includes("telegram")) return { abbr: "TG", color: "#0ea5e9" };
  if (s.includes("cambojob")) return { abbr: "CJ", color: "#6d28d9" };
  if (s.includes("reliefweb")) return { abbr: "RW", color: "#10b981" };
  return { abbr: (rawSource || "JB").slice(0, 2).toUpperCase(), color: "#64748b" };
}

function attachSwipeHandler(el, onNext, onPrev) {
  if (!el) return;
  let startX = 0;
  let startY = 0;
  let active = false;

  el.addEventListener("pointerdown", (e) => {
    if (e.target.closest("a, button, input, select")) return;
    startX = e.clientX;
    startY = e.clientY;
    active = true;
  });

  el.addEventListener("pointerup", (e) => {
    if (!active) return;
    active = false;
    const dx = e.clientX - startX;
    const dy = e.clientY - startY;
    if (Math.abs(dx) < 60 || Math.abs(dx) < Math.abs(dy) * 1.4) return;
    if (dx < 0) onNext();
    else onPrev();
  });

  el.addEventListener("pointercancel", () => {
    active = false;
  });
}

export function renderJobsView(
  container,
  jobs,
  stats,
  filterState,
  onFilterChange,
  swipeDir = "",
  onToggleJob = null,
  onDeleteJob = null,
  onOpenJob = null,
  lifecycleCounts = null
) {
  if (!container) return;
  const allJobs = jobs || [];
  const totalPages = Math.max(1, Math.ceil(allJobs.length / JOBS_PAGE_SIZE));
  const currentPage = Math.min(totalPages, Math.max(1, Number(filterState.page || 1)));
  const startIdx = (currentPage - 1) * JOBS_PAGE_SIZE;
  const pageJobs = allJobs.slice(startIdx, startIdx + JOBS_PAGE_SIZE);

  const todayIso = new Date().toISOString().slice(0, 10);
  const scrapedToday = allJobs.filter((j) => String(j.scraped_at || "").slice(0, 10) === todayIso).length;
  const uniqueCategories = new Set(allJobs.map((j) => j.job_category).filter(Boolean)).size;
  const activeSources = stats?.active_sources || [];

  const lifecycle = filterState.lifecycle || "active";
  const lcCounts = lifecycleCounts || {
    active_count: allJobs.filter((j) => j.status === "active").length,
    hidden_count: allJobs.filter((j) => j.status === "closed").length,
    trash_count: allJobs.filter((j) => j.status === "expired").length,
  };
  const lifecycleTabsHtml = [
    { key: "active", label: "Active", count: lcCounts.active_count || 0 },
    { key: "hidden", label: "Hidden", count: lcCounts.hidden_count || 0 },
    { key: "trash", label: "Trash", count: lcCounts.trash_count || 0 },
    {
      key: "all",
      label: "All",
      count: (lcCounts.active_count || 0) + (lcCounts.hidden_count || 0) + (lcCounts.trash_count || 0),
    },
  ]
    .map(
      (t) =>
        `<button type="button" class="env-btn ${lifecycle === t.key ? "active" : ""}" data-job-lifecycle="${t.key}"><span>${escapeHtml(t.label)}</span> ${renderDynamicCountBadge(`jobs:lc:${t.key}`, t.count)}</button>`
    )
    .join("");

  const sourcePills = [
    `<button type="button" class="filter-pill ${!filterState.source ? "active" : ""}" data-src-pill="">All Sources</button>`,
    ...activeSources.map(
      (s) =>
        `<button type="button" class="filter-pill ${filterState.source === s ? "active" : ""}" data-src-pill="${escapeHtml(s)}">${escapeHtml(s)}</button>`
    ),
  ].join("");

  const cards = pageJobs
    .map((job) => {
      const brand = sourceBrandMeta(job.source);
      const url = job.application_url || job.source_url || "";
      const dateStr = job.scraped_at ? String(job.scraped_at).slice(0, 10) : "—";
      const company = job.company || "Cambodia Hiring Organization";
      const loc = job.location || "Cambodia";
      const cat = job.job_category || "General";
      const sal =
        job.salary_min != null
          ? `$${job.salary_min}${job.salary_max && job.salary_max !== job.salary_min ? `–$${job.salary_max}` : ""}`
          : job.is_negotiable
            ? "Negotiable"
            : "";
      const openBtn = url
        ? `<a class="job-open-btn" href="${escapeHtml(url)}" target="_blank" rel="noopener noreferrer">Open Original ↗</a>`
        : `<span class="job-date-pill">No link</span>`;
      return `
        <article class="job-card clickable-job-card" data-open-job="${escapeHtml(job.id)}" style="--src-color:${brand.color};" title="Click to view full job details">
          <div>
            <div class="job-card-head">
              <div style="display:flex;align-items:center;gap:10px;min-width:0;">
                ${renderSourceLogoBox(job.source, 36)}
                <div style="min-width:0;">
                  <div class="raw-source-name">${escapeHtml(job.source || "Job Source")}</div>
                  <div style="font-size:11px;color:var(--text-muted);">${escapeHtml(brand.domain)}</div>
                </div>
              </div>
              <span class="job-date-pill">${escapeHtml(dateStr)}</span>
            </div>

            <div style="margin-top:12px;">
              <div class="job-card-title" title="${escapeHtml(job.title)}">${escapeHtml(job.title || "Untitled Job Listing")}</div>
              <div class="job-card-company">${escapeHtml(company)}</div>
            </div>

            <div class="job-card-tags" style="margin-top:10px;">
              <span class="job-cat-pill">${escapeHtml(cat)}</span>
              <span class="job-date-pill">${escapeHtml(loc)}</span>
              ${sal ? `<span class="job-salary-pill">${escapeHtml(sal)}</span>` : ""}
            </div>
          </div>

          <div class="job-card-footer">
            <span style="font-size:11px;color:var(--text-muted);font-weight:600;">#${escapeHtml(job.id)} · ${escapeHtml(job.job_type || "full_time").replace("_", " ")}</span>
            <div style="display:flex;align-items:center;gap:5px;flex-wrap:wrap;">
              ${
                job.status === "closed" || job.status === "expired"
                  ? `<button type="button" class="job-act-btn restore" data-toggle-job="${escapeHtml(job.id)}" data-toggle-active="true" title="Restore job to Active">Restore</button>`
                  : `<button type="button" class="job-act-btn" data-toggle-job="${escapeHtml(job.id)}" data-toggle-active="false" title="Hide job from mobile app">Hide</button>`
              }
              <button type="button" class="job-act-btn danger" data-delete-job="${escapeHtml(job.id)}" title="${job.status === "expired" ? "Delete permanently" : "Move to Trash (undoable)"}">${job.status === "expired" ? "Delete Forever" : "Delete"}</button>
              ${openBtn}
            </div>
          </div>
        </article>
      `;
    })
    .join("");

  container.innerHTML = `
    <article class="card">
      <div class="card-header">
        <div>
          <h2 class="card-title-xl">Job Listings</h2>
          <p style="margin:4px 0 0;font-size:13px;color:var(--text-secondary);">Normalized vacancies across active Job Sources</p>
        </div>
        <div class="jobs-header-controls">
          <div class="env-segment jobs-lifecycle-bar" role="tablist" aria-label="Job status filter">${lifecycleTabsHtml}</div>
          <div class="search-pill" style="box-shadow:none;">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#64748b" stroke-width="2.2"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
            <input id="jobs-search-input" type="search" placeholder="Filter by title or company…" value="${escapeHtml(filterState.search || "")}" style="width:190px;" />
          </div>
        </div>
      </div>

      <div class="jobs-kpi-strip">
        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot blue"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="7" width="18" height="13" rx="2"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/></svg></span>
              <div><div class="kpi-mini-val">${allJobs.length}</div><div class="kpi-mini-label">Matching Jobs</div></div>
            </div>
            <span class="kpi-pct-pill">Page ${currentPage}</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:100%;background:#2563eb;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot green"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="4" width="18" height="18" rx="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg></span>
              <div><div class="kpi-mini-val">${scrapedToday}</div><div class="kpi-mini-label">Scraped Today</div></div>
            </div>
            <span class="kpi-pct-pill tone-green">Today</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${allJobs.length ? Math.round((scrapedToday / allJobs.length) * 100) : 0}%;background:#10b981;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot violet"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 3v18h18"/><path d="M7 16v-5"/><path d="M12 16V8"/><path d="M17 16v-3"/></svg></span>
              <div><div class="kpi-mini-val">${activeSources.length}</div><div class="kpi-mini-label">Active Sources</div></div>
            </div>
            <span class="kpi-pct-pill">Live</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:100%;background:#7c3aed;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot amber"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M20.59 13.41 13.42 20.58a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82z"/><line x1="7" y1="7" x2="7.01" y2="7"/></svg></span>
              <div><div class="kpi-mini-val">${uniqueCategories}</div><div class="kpi-mini-label">Job Categories</div></div>
            </div>
            <span class="kpi-pct-pill">Tagged</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:100%;background:#f59e0b;"></div></div>
        </div>
      </div>

      <div class="filter-pills-row">${sourcePills}</div>

      <div class="jobs-cards-grid swipe-stage ${swipeDir ? `swipe-${swipeDir}` : ""}">
        ${cards || `<p style="color:var(--text-muted);font-size:13px;padding:18px 4px;">No matching Job Listings.</p>`}
      </div>

      <div class="pagination-bar">
        <span>Showing ${allJobs.length ? startIdx + 1 : 0}–${Math.min(startIdx + JOBS_PAGE_SIZE, allJobs.length)} of ${allJobs.length} · <span style="opacity:0.75;">Swipe or ← / →</span></span>
        <div class="page-btns">
          <button type="button" class="page-btn" id="jobs-prev-btn" ${currentPage <= 1 ? "disabled" : ""}>← Prev</button>
          <span style="font-weight:700;">Page ${currentPage} / ${totalPages}</span>
          <button type="button" class="page-btn" id="jobs-next-btn" ${currentPage >= totalPages ? "disabled" : ""}>Next →</button>
        </div>
      </div>
    </article>
  `;

  const searchInput = container.querySelector("#jobs-search-input");
  if (searchInput) {
    searchInput.addEventListener("change", () =>
      onFilterChange({ ...filterState, search: searchInput.value.trim(), page: 1 }, "")
    );
  }
  container.querySelectorAll("[data-job-lifecycle]").forEach((btn) => {
    btn.addEventListener("click", () => {
      onFilterChange({ ...filterState, lifecycle: btn.getAttribute("data-job-lifecycle") || "active", page: 1 });
    });
  });
  container.querySelectorAll("[data-src-pill]").forEach((btn) => {
    btn.addEventListener("click", () =>
      onFilterChange({ ...filterState, source: btn.getAttribute("data-src-pill") || "", page: 1 }, "")
    );
  });
  const goNext = () => {
    if (currentPage < totalPages) onFilterChange({ ...filterState, page: currentPage + 1 }, "next");
  };
  const goPrev = () => {
    if (currentPage > 1) onFilterChange({ ...filterState, page: currentPage - 1 }, "prev");
  };
  const prevBtn = container.querySelector("#jobs-prev-btn");
  const nextBtn = container.querySelector("#jobs-next-btn");
  if (prevBtn) prevBtn.addEventListener("click", goPrev);
  if (nextBtn) nextBtn.addEventListener("click", goNext);
  if (onToggleJob) {
    container.querySelectorAll("[data-toggle-job]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const jid = Number(btn.getAttribute("data-toggle-job"));
        const nextActive = btn.getAttribute("data-toggle-active") === "true";
        const jobObj = allJobs.find((j) => Number(j.id) === jid);
        if (jobObj) onToggleJob(jobObj, nextActive);
      });
    });
  }
  if (onDeleteJob) {
    container.querySelectorAll("[data-delete-job]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const jid = Number(btn.getAttribute("data-delete-job"));
        const jobObj = allJobs.find((j) => Number(j.id) === jid);
        if (jobObj) onDeleteJob(jobObj);
      });
    });
  }
  if (typeof onOpenJob === "function") {
    container.querySelectorAll("[data-open-job]").forEach((card) => {
      card.addEventListener("click", (e) => {
        if (e.target.closest("button, a")) return;
        const id = Number(card.getAttribute("data-open-job"));
        const jobObj = pageJobs.find((j) => Number(j.id) === id);
        if (jobObj) onOpenJob(jobObj);
      });
    });
  }
  attachSwipeHandler(container.querySelector(".jobs-cards-grid"), goNext, goPrev);
  animateDynamicPillCounts(container);
}

function formatRawLocalTime(iso) {
  if (!iso) return "—";
  const str = String(iso).trim();
  const d = new Date(str.includes("T") && !/[zZ]|[+-]\d{2}:?\d{2}$/.test(str) ? `${str}Z` : str);
  if (Number.isNaN(d.getTime())) return str.slice(0, 16).replace("T", " ");
  const y = d.getFullYear();
  const mo = String(d.getMonth() + 1).padStart(2, "0");
  const da = String(d.getDate()).padStart(2, "0");
  const hh = String(d.getHours()).padStart(2, "0");
  const mm = String(d.getMinutes()).padStart(2, "0");
  return `${y}-${mo}-${da} ${hh}:${mm}`;
}

function describeRawOutcome(row) {
  const st = String(row.processing_status || "unknown").toLowerCase();
  const rawReason = String(row.rejection_reason || row.match_reason || "").trim();
  const low = rawReason.toLowerCase();

  if (st === "duplicate") {
    const jobRef = row.processed_job_id ? ` (matched existing Job #${row.processed_job_id})` : "";
    const code = rawReason || "dedup_hash_match";
    let detail = `Already indexed in Job Listings${jobRef}. Skipped by Stage 4 deduplication (same source URL, external ID, or normalized title + company + location hash).`;
    if (low.includes("url")) {
      detail = `Exact source URL already exists in Job Listings${jobRef}. Skipped to prevent duplicate vacancies.`;
    } else if (low.includes("hash") || low.includes("content")) {
      detail = `Normalized content fingerprint matched an existing listing${jobRef}. Skipped by Stage 4 dedup.`;
    }
    return {
      tone: "duplicate",
      title: "Duplicate Listing Skipped",
      code,
      shortBadge: row.processed_job_id ? `Duplicate of #${row.processed_job_id}` : rawReason || "Duplicate listing",
      detail,
    };
  }

  if (st === "rejected") {
    const parts = rawReason.split(" | ");
    const baseCode = (parts[0] || "quality_gate_rejected").trim();
    const diagDetail = parts.slice(1).join(" | ").trim();
    const baseLow = baseCode.toLowerCase();

    let summary = baseCode
      ? `Filtered out by Stage 2/3c strict quality gate (${baseCode}).`
      : "Filtered out by Stage 3c quality & completeness gate because it did not meet minimum job listing criteria.";
    if (baseLow.includes("scholarship_not_a_job")) {
      summary = "Rejected by Stage 2 Strict Filter: academic scholarship or tuition grant (not a paid job vacancy).";
    } else if (baseLow.includes("non_job_opportunity")) {
      summary = "Rejected by Stage 2 Strict Filter: exchange program, academic fellowship, competition, or free workshop (not a job).";
    } else if (baseLow.includes("volunteering_not_a_job")) {
      summary = "Rejected by Stage 2 Strict Filter: unpaid volunteering notice without a paid role or internship.";
    } else if (baseLow.includes("missing_job_details")) {
      summary = "Rejected by Stage 3c Quality Gate: missing required job details (responsibilities, requirements, skills, compensation, or schedule).";
    } else if (baseLow.includes("insufficient_metadata")) {
      summary = "Rejected by Stage 3c Quality Gate: missing structured metadata (skills, location, company, salary, or category).";
    } else if (baseLow.includes("no_apply_channel")) {
      summary = "Rejected by Stage 3c Quality Gate: no actionable apply link, email, phone, or chat handle found.";
    } else if (baseLow.includes("no_hiring_signal")) {
      summary = "Rejected by Stage 2 Parser: no hiring keywords or vacancy signals detected in the post.";
    } else if (baseLow.includes("text_too_short") || baseLow.includes("too_short")) {
      summary = "Rejected by Stage 3c Quality Gate: description text is below the minimum character/word threshold.";
    } else if (baseLow.includes("invalid_title") || baseLow.includes("missing_job_title") || baseLow.includes("title")) {
      summary = "Rejected by Stage 2/3c Quality Gate: generic banner or missing specific job role title.";
    } else if (baseLow.includes("image only")) {
      summary = "Rejected by Stage 2 Parser: poster image with no caption text (enable Hybrid Vision AI to read poster flyers).";
    } else if (baseLow.includes("404") || baseLow.includes("missing_page") || baseLow.includes("expired")) {
      summary = "Rejected by Stage 2 Parser: source page returned 404, expired, or was no longer available.";
    } else if (baseLow.includes("not_a_job") || baseLow.includes("non_job_announcement")) {
      summary = "Rejected by Stage 2 Strict Filter: non-job chatter, holiday greeting, or channel promotion.";
    }

    const points = [summary];
    if (diagDetail) {
      for (const seg of diagDetail.split("; ")) {
        const cleanedSeg = seg.trim();
        if (cleanedSeg) points.push(cleanedSeg);
      }
    }
    const detail = diagDetail ? `${summary} Exact check: ${diagDetail}.` : summary;
    return {
      tone: "rejected",
      title: "Rejected by Quality Gate",
      code: baseCode,
      shortBadge: baseCode,
      detail,
      points,
    };
  }

  if (st === "failed") {
    const cleanErr = rawReason.replace(/\s*\[SQL:[\s\S]*$/i, "").trim();
    const tableMatch = rawReason.match(/(?:INSERT\s+INTO|UPDATE)\s+([a-z0-9_]+)/i);
    const varcharMatch = rawReason.match(/character varying\((\d+)\)/i);
    const targetTable = tableMatch ? tableMatch[1] : "";

    let code = "pipeline_error";
    const points = [];
    if (low.includes("stringdatarighttruncation") || low.includes("value too long")) {
      code = varcharMatch ? `db_varchar_${varcharMatch[1]}_overflow` : "db_value_too_long";
      points.push(
        `Cause: Field value exceeded PostgreSQL VARCHAR(${varcharMatch ? varcharMatch[1] : "limit"}) length${targetTable ? ` on table '${targetTable}'` : ""}.`
      );
      points.push("Likely fields: source_post_id, apply_phone, apply_telegram, or long job_category.");
      points.push("Fix: Click 'Retry ETL' — Stage 4b now safely fits & hashes oversized values.");
    } else if (low.includes("uniqueviolation") || low.includes("duplicate key")) {
      code = "db_unique_conflict";
      points.push(`Cause: Duplicate unique key conflict${targetTable ? ` on table '${targetTable}'` : ""}.`);
      points.push("Fix: Click 'Retry ETL' so Stage 4a deduplication merges into the existing listing.");
    } else if (low.includes("checkviolation") || low.includes("check constraint")) {
      code = "db_check_constraint";
      points.push(`Cause: Normalized field violated a database check constraint${targetTable ? ` on '${targetTable}'` : ""}.`);
      if (cleanErr) points.push(`Detail: ${cleanErr.slice(0, 180)}`);
    } else if (low.includes("no_parser_registered")) {
      code = cleanErr.slice(0, 40) || "missing_parser";
      points.push(`Cause: ${cleanErr || "No Stage 2 parser is registered for this source platform."}`);
    } else {
      code = (cleanErr || "pipeline_error").slice(0, 42);
      points.push(
        cleanErr
          ? `Cause: ${cleanErr.slice(0, 220)}`
          : "An unexpected parsing or database error occurred while normalizing this raw post."
      );
      points.push("Action: Click 'Retry ETL' or inspect the raw payload below.");
    }

    return {
      tone: "failed",
      title: "Pipeline Processing Failed",
      code,
      shortBadge: code,
      detail: points.join(" "),
      points,
    };
  }

  if (st === "processed") {
    return {
      tone: "processed",
      title: row.processed_job_id ? `Published as Job #${row.processed_job_id}` : "Normalized & Published",
      code: row.processed_job_id ? `job #${row.processed_job_id}` : "indexed",
      shortBadge: "",
      detail: row.processed_job_id
        ? `Passed Stage 2–4 ETL & Quality Gate and published cleanly into Job Listings as Job #${row.processed_job_id}.`
        : "Passed Stage 2–4 ETL & Quality Gate and published cleanly into Job Listings.",
    };
  }

  return {
    tone: "pending",
    title: "Waiting in Staging Queue",
    code: "pending_etl",
    shortBadge: "Pending Stage 2–4",
    detail: "Raw post is staged and waiting for Stage 2–4 normalization. Click 'Process Pending' to process it now.",
  };
}

function splitRawHeadline(rawText) {
  const clean = String(rawText || "").replace(/\r/g, "").trim();
  if (!clean) return { headline: "(empty raw text)", preview: "" };
  const stripLeadNoise = (str) =>
    str
      .replace(/^[\p{Extended_Pictographic}\p{Emoji_Presentation}\u200d\ufe0f\s•·\-|!*:]+/gu, "")
      .replace(/^Announcement\s+Description\s*/i, "")
      .trim();

  const lines = clean
    .split("\n")
    .map((l) => stripLeadNoise(l))
    .filter((l) => l.length >= 6);

  let headline = lines[0] || stripLeadNoise(clean.replace(/\s+/g, " "));
  if (!headline) headline = clean.replace(/\s+/g, " ").trim();
  if (headline.length > 74) headline = headline.slice(0, 74).trim() + "…";

  const flat = stripLeadNoise(clean.replace(/\s+/g, " "));
  const preview = flat.length > 130 ? flat.slice(0, 130).trim() + "…" : flat;
  return { headline, preview };
}

export function renderRawQueueView(
  container,
  rawData,
  statusFilter,
  currentPageInput,
  onStatusChange,
  onPageChange,
  onProcessPending,
  swipeDir = "",
  onRetryRawJob = null,
  selectionOpts = null
) {
  if (!container) return;
  const counts = rawData?.counts_by_status || {};
  const allItems = rawData?.items || [];
  const totalAll = Object.values(counts).reduce((a, b) => a + Number(b || 0), 0);
  const denom = Math.max(1, totalAll);
  const processedCount = Number(counts.processed || 0);
  const dupCount = Number(counts.duplicate || 0);
  const rejectedFailed = Number(counts.rejected || 0) + Number(counts.failed || 0);

  const pctProcessed = Math.round((processedCount / denom) * 100);
  const pctDup = Math.round((dupCount / denom) * 100);
  const pctRej = Math.round((rejectedFailed / denom) * 100);

  const totalPages = Math.max(1, Math.ceil(allItems.length / JOBS_PAGE_SIZE));
  const currentPage = Math.min(totalPages, Math.max(1, Number(currentPageInput || 1)));
  const startIdx = (currentPage - 1) * JOBS_PAGE_SIZE;
  const pageItems = allItems.slice(startIdx, startIdx + JOBS_PAGE_SIZE);

  const isRetryableStatus = (st) => st === "failed" || st === "rejected" || st === "pending";
  const selectedIds = selectionOpts?.selectedIds instanceof Set ? selectionOpts.selectedIds : new Set();
  const isRetryingBatch = Boolean(selectionOpts?.isRetryingBatch);
  const retryablePageIds = pageItems
    .filter((r) => isRetryableStatus(String(r.processing_status || "").toLowerCase()))
    .map((r) => Number(r.id));
  const retryableLoadedIds = allItems
    .filter((r) => isRetryableStatus(String(r.processing_status || "").toLowerCase()))
    .map((r) => Number(r.id));
  const selectedOnPageCount = retryablePageIds.filter((id) => selectedIds.has(id)).length;
  const allPageSelected = retryablePageIds.length > 0 && selectedOnPageCount === retryablePageIds.length;
  const somePageSelected = selectedOnPageCount > 0 && selectedOnPageCount < retryablePageIds.length;
  const selectedCount = selectedIds.size;

  const statuses = ["", "pending", "processed", "duplicate", "rejected", "failed"];
  const pills = statuses
    .map((st) => {
      const key = `raw:${st || "all"}`;
      const val = st ? Number(counts[st] || 0) : totalAll;
      const titleLabel = st ? st : "All";
      return `<button type="button" class="filter-pill ${statusFilter === st ? "active" : ""}" data-raw-status="${escapeHtml(st)}"><span class="filter-pill-label">${escapeHtml(titleLabel)}</span>${renderDynamicCountBadge(key, val)}</button>`;
    })
    .join("");

  const bulkStatusTarget =
    statusFilter === "rejected" || statusFilter === "failed" || statusFilter === "pending"
      ? statusFilter
      : rejectedFailed > 0
      ? "all_retryable"
      : null;
  const bulkStatusCount =
    statusFilter === "rejected"
      ? Number(counts.rejected || 0)
      : statusFilter === "failed"
      ? Number(counts.failed || 0)
      : statusFilter === "pending"
      ? Number(counts.pending || 0)
      : rejectedFailed + Number(counts.pending || 0);
  const bulkCountLabel =
    bulkStatusCount > 200 ? `200 / ${bulkStatusCount}` : String(bulkStatusCount);
  const bulkStatusLabel =
    statusFilter === "rejected"
      ? `Retry All Rejected (${bulkCountLabel})`
      : statusFilter === "failed"
      ? `Retry All Failed (${bulkCountLabel})`
      : `Retry All Rejected/Failed (${bulkCountLabel})`;

  const showBulkBar =
    Boolean(selectionOpts) && (retryableLoadedIds.length > 0 || selectedCount > 0 || bulkStatusCount > 0);
  const bulkBarHtml = showBulkBar
    ? `
      <div class="raw-bulk-bar">
        <div class="raw-bulk-left">
          <label class="raw-select-all-label" title="Select all retryable cards on this page">
            <input type="checkbox" id="raw-select-page-cb" class="raw-select-check" ${allPageSelected ? "checked" : ""} ${retryablePageIds.length === 0 ? "disabled" : ""} />
            <span>Select Page (${retryablePageIds.length})</span>
          </label>
          ${
            retryableLoadedIds.length > retryablePageIds.length && selectedCount < retryableLoadedIds.length
              ? `<button type="button" id="raw-select-all-loaded-btn" class="raw-bulk-ghost-btn">Select All Loaded (${retryableLoadedIds.length})</button>`
              : ""
          }
          ${
            selectedCount > 0
              ? `<span class="raw-selected-pill">${selectedCount} selected</span>
                 <button type="button" id="raw-clear-select-btn" class="raw-bulk-ghost-btn">Clear</button>`
              : ""
          }
        </div>
        <div class="raw-bulk-right">
          ${
            selectedCount > 0
              ? `<button type="button" id="raw-retry-selected-btn" class="raw-bulk-primary-btn" ${isRetryingBatch ? "disabled" : ""}>${isRetryingBatch ? "↻ Retrying…" : `↻ Retry Selected (${selectedCount})`}</button>`
              : ""
          }
          ${
            bulkStatusTarget && bulkStatusCount > 0
              ? `<button type="button" id="raw-retry-all-btn" class="raw-bulk-secondary-btn" data-bulk-status="${escapeHtml(bulkStatusTarget)}" ${isRetryingBatch ? "disabled" : ""}>${isRetryingBatch ? "↻ Retrying…" : `↻ ${escapeHtml(bulkStatusLabel)}`}</button>`
              : ""
          }
        </div>
      </div>
    `
    : "";

  const cards = pageItems
    .map((row) => {
      const st = String(row.processing_status || "unknown").toLowerCase();
      const brand = sourceBrandMeta(row.source_platform || row.source_name);
      const { headline, preview } = splitRawHeadline(row.raw_text);
      const outcome = describeRawOutcome(row);
      const formatted = formatJobDescription(row.raw_text || "", row.raw_title || headline);
      const reasonBadgeHtml = outcome.shortBadge
        ? `<span class="raw-reason-chip tone-${escapeHtml(outcome.tone)}" title="${escapeHtml(outcome.detail)}">${escapeHtml(outcome.shortBadge.slice(0, 34))}${outcome.shortBadge.length > 34 ? "…" : ""}</span>`
        : "";
      const srcLink = row.source_url
        ? `<a href="${escapeHtml(row.source_url)}" target="_blank" rel="noopener noreferrer" style="color:var(--accent-blue);font-weight:700;">Open source ↗</a>`
        : "";
      const canRetry = isRetryableStatus(st);
      const isSelected = canRetry && selectedIds.has(Number(row.id));
      const selectCheckHtml =
        canRetry && Boolean(selectionOpts)
          ? `<label class="raw-card-check-wrap" title="Select #${escapeHtml(row.id)} for batch retry">
               <input type="checkbox" class="raw-select-check" data-select-raw-id="${escapeHtml(row.id)}" ${isSelected ? "checked" : ""} />
             </label>`
          : "";
      const cardQuickRetryHtml =
        canRetry && typeof onRetryRawJob === "function"
          ? `<button type="button" class="raw-retry-btn raw-card-retry-btn" data-retry-raw-id="${escapeHtml(row.id)}" title="Retry this post (Stage 2–4 ETL)">↻ Retry</button>`
          : "";
      const retryBtnHtml =
        canRetry && typeof onRetryRawJob === "function"
          ? `<button type="button" class="raw-retry-btn" data-retry-raw-id="${escapeHtml(row.id)}" title="Reset to pending and re-run Stage 2–4 ETL">↻ Retry ETL</button>`
          : "";
      const diagPointsHtml =
        Array.isArray(outcome.points) && outcome.points.length > 1
          ? `<ul class="raw-diag-text" style="margin:6px 0 0 18px;padding:0;display:grid;gap:3px;">${outcome.points
              .map((pt) => `<li>${escapeHtml(pt)}</li>`)
              .join("")}</ul>`
          : `<p class="raw-diag-text">${escapeHtml(outcome.detail)}</p>`;
      const diagBoxHtml = `
        <div class="raw-diag-box tone-${escapeHtml(outcome.tone)}">
          <div class="raw-diag-head">
            <strong>${escapeHtml(outcome.title)}</strong>
            <div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;">
              <code class="raw-diag-code">${escapeHtml(outcome.code)}</code>
              ${retryBtnHtml}
            </div>
          </div>
          ${diagPointsHtml}
        </div>
      `;
      return `
        <div class="raw-card ${isSelected ? "selected" : ""}" data-raw-card style="--src-color:${brand.color};">
          <div class="raw-card-grid-head">
            <div class="raw-meta-left">
              ${selectCheckHtml}
              ${renderSourceLogoBox(row.source_platform || row.source_name, 38)}
              <div style="min-width:0;">
                <div class="raw-source-name">${escapeHtml(row.source_name || row.source_platform || "—")}</div>
                <div style="display:flex;align-items:center;gap:6px;margin-top:2px;">
                  <span class="raw-id-chip">#${escapeHtml(row.id)}</span>
                  <span style="font-size:11px;color:var(--text-muted);">${escapeHtml(brand.domain)}</span>
                </div>
              </div>
            </div>
            <div style="display:flex;align-items:center;gap:6px;flex-shrink:0;">
              <span class="status-badge ${escapeHtml(st)}">${escapeHtml(st)}</span>
              <span class="raw-chevron" aria-hidden="true">▾</span>
            </div>
          </div>

          <div class="raw-card-grid-body">
            <div class="raw-title-line" title="${escapeHtml(headline)}">${escapeHtml(headline)}</div>
            <div class="raw-preview-lines">${escapeHtml(preview)}</div>
            ${
              reasonBadgeHtml || cardQuickRetryHtml
                ? `<div class="raw-card-foot">${reasonBadgeHtml}${cardQuickRetryHtml}</div>`
                : ""
            }
          </div>

          <div class="raw-expand-body">
            ${diagBoxHtml}
            <div class="raw-expand-meta">
              <div class="raw-expand-meta-items">
                <span><strong>Platform:</strong> ${escapeHtml(row.source_platform || "—")}</span>
                <span><strong>Lang:</strong> ${escapeHtml(row.raw_language || "—")}</span>
                <span><strong>Scraped:</strong> ${escapeHtml(formatRawLocalTime(row.scraped_at))}</span>
                ${row.processed_at ? `<span><strong>Processed:</strong> ${escapeHtml(formatRawLocalTime(row.processed_at))}</span>` : ""}
                ${row.processed_job_id ? `<span><strong>Job ID:</strong> #${escapeHtml(row.processed_job_id)}</span>` : ""}
              </div>
              <div class="raw-expand-tools">
                <div class="desc-mode-switch" role="group" aria-label="Raw content view mode">
                  <button type="button" class="desc-mode-btn active" data-raw-mode="formatted">Formatted</button>
                  <button type="button" class="desc-mode-btn" data-raw-mode="raw">Raw</button>
                </div>
                ${srcLink}
              </div>
            </div>
            <div class="raw-formatted-pane" data-raw-pane="formatted">${formatted.html}</div>
            <pre class="raw-expand-pre hidden" data-raw-pane="raw">${escapeHtml(row.raw_text || "(empty raw text)")}</pre>
          </div>
        </div>
      `;
    })
    .join("");

  container.innerHTML = `
    <article class="card">
      <div class="card-header">
        <div>
          <h2 class="card-title-xl">Raw Queue</h2>
          <p style="margin:4px 0 0;font-size:13px;color:var(--text-secondary);">Immutable staging queue before normalization &amp; Stage 3c quality gate · click any row to inspect</p>
        </div>
        <button id="raw-process-btn" class="btn-primary-pill solid">Process Pending</button>
      </div>

      <div class="jobs-kpi-strip">
        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot blue"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 17 12 22 22 17"/><polyline points="2 12 12 17 22 12"/></svg></span>
              <div><div class="kpi-mini-val">${totalAll}</div><div class="kpi-mini-label">Total Staged</div></div>
            </div>
            <span class="kpi-pct-pill">100%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:100%;background:#2563eb;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot green"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M20 6 9 17l-5-5"/></svg></span>
              <div><div class="kpi-mini-val">${processedCount}</div><div class="kpi-mini-label">Processed</div></div>
            </div>
            <span class="kpi-pct-pill tone-green">${pctProcessed}%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${pctProcessed}%;background:#10b981;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot sky"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg></span>
              <div><div class="kpi-mini-val">${dupCount}</div><div class="kpi-mini-label">Duplicates</div></div>
            </div>
            <span class="kpi-pct-pill tone-sky">${pctDup}%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${pctDup}%;background:#0ea5e9;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot rose"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><circle cx="12" cy="12" r="9"/><line x1="15" y1="9" x2="9" y2="15"/><line x1="9" y1="9" x2="15" y2="15"/></svg></span>
              <div><div class="kpi-mini-val">${rejectedFailed}</div><div class="kpi-mini-label">Rejected / Failed</div></div>
            </div>
            <span class="kpi-pct-pill tone-rose">${pctRej}%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${pctRej}%;background:#ef4444;"></div></div>
        </div>
      </div>

      <div class="filter-pills-row">${pills}</div>
      ${bulkBarHtml}

      <div class="raw-cards-grid swipe-stage ${swipeDir ? `swipe-${swipeDir}` : ""}">
        ${cards || `<p style="color:var(--text-muted);font-size:13px;padding:18px 4px;">No rows in Raw Queue for this filter.</p>`}
      </div>

      <div class="pagination-bar">
        <span>Showing ${allItems.length ? startIdx + 1 : 0}–${Math.min(startIdx + JOBS_PAGE_SIZE, allItems.length)} of ${allItems.length} loaded · <span style="opacity:0.75;">Swipe or ← / →</span></span>
        <div class="page-btns">
          <button type="button" class="page-btn" id="raw-prev-btn" ${currentPage <= 1 ? "disabled" : ""}>← Prev</button>
          <span style="font-weight:700;">Page ${currentPage} / ${totalPages}</span>
          <button type="button" class="page-btn" id="raw-next-btn" ${currentPage >= totalPages ? "disabled" : ""}>Next →</button>
        </div>
      </div>
    </article>
  `;

  container.querySelectorAll("[data-raw-card]").forEach((card) => {
    card.addEventListener("click", (e) => {
      if (e.target.closest("a, button, input, label, .raw-expand-body")) return;
      card.classList.toggle("open");
    });

    card.querySelectorAll("[data-raw-mode]").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        const mode = btn.getAttribute("data-raw-mode");
        card.querySelectorAll("[data-raw-mode]").forEach((b) => b.classList.toggle("active", b === btn));
        card.querySelector('[data-raw-pane="formatted"]')?.classList.toggle("hidden", mode === "raw");
        card.querySelector('[data-raw-pane="raw"]')?.classList.toggle("hidden", mode !== "raw");
      });
    });

    card.querySelectorAll("[data-pos-tab]").forEach((tab) => {
      tab.addEventListener("click", (e) => {
        e.stopPropagation();
        const idx = tab.getAttribute("data-pos-tab");
        card.querySelectorAll("[data-pos-tab]").forEach((t) => {
          const active = t === tab;
          t.classList.toggle("active", active);
          t.setAttribute("aria-selected", active ? "true" : "false");
        });
        card.querySelectorAll("[data-pos-panel]").forEach((panel) => {
          panel.classList.toggle("active", panel.getAttribute("data-pos-panel") === idx);
        });
      });
    });
  });
  container.querySelectorAll("[data-raw-status]").forEach((btn) => {
    btn.addEventListener("click", () => onStatusChange(btn.getAttribute("data-raw-status") || ""));
  });
  animateDynamicPillCounts(container);
  const goNext = () => {
    if (currentPage < totalPages) onPageChange(currentPage + 1, "next");
  };
  const goPrev = () => {
    if (currentPage > 1) onPageChange(currentPage - 1, "prev");
  };
  const prevBtn = container.querySelector("#raw-prev-btn");
  const nextBtn = container.querySelector("#raw-next-btn");
  if (prevBtn) prevBtn.addEventListener("click", goPrev);
  if (nextBtn) nextBtn.addEventListener("click", goNext);
  attachSwipeHandler(container.querySelector(".raw-cards-grid"), goNext, goPrev);
  if (typeof onRetryRawJob === "function") {
    container.querySelectorAll("[data-retry-raw-id]").forEach((btn) => {
      btn.addEventListener("click", async (e) => {
        e.stopPropagation();
        const id = Number(btn.getAttribute("data-retry-raw-id"));
        if (!id) return;
        const origLabel = btn.textContent;
        btn.disabled = true;
        btn.textContent = "Retrying…";
        try {
          await onRetryRawJob(id);
        } finally {
          btn.disabled = false;
          btn.textContent = origLabel;
        }
      });
    });
  }
  if (selectionOpts) {
    const selectPageCb = container.querySelector("#raw-select-page-cb");
    if (selectPageCb) {
      selectPageCb.indeterminate = somePageSelected;
      selectPageCb.addEventListener("change", () => {
        selectionOpts.onToggleSelectPage?.(retryablePageIds, Boolean(selectPageCb.checked));
      });
    }
    container.querySelectorAll("[data-select-raw-id]").forEach((cb) => {
      cb.addEventListener("click", (e) => e.stopPropagation());
      cb.addEventListener("change", () => {
        const id = Number(cb.getAttribute("data-select-raw-id"));
        if (id) selectionOpts.onToggleSelect?.(id, Boolean(cb.checked));
      });
    });
    const selectAllLoadedBtn = container.querySelector("#raw-select-all-loaded-btn");
    if (selectAllLoadedBtn) {
      selectAllLoadedBtn.addEventListener("click", () => {
        selectionOpts.onSelectAllLoaded?.(retryableLoadedIds);
      });
    }
    const clearBtn = container.querySelector("#raw-clear-select-btn");
    if (clearBtn) {
      clearBtn.addEventListener("click", () => selectionOpts.onClearSelection?.());
    }
    const retrySelectedBtn = container.querySelector("#raw-retry-selected-btn");
    if (retrySelectedBtn) {
      retrySelectedBtn.addEventListener("click", () => {
        selectionOpts.onRetrySelected?.(Array.from(selectedIds));
      });
    }
    const retryAllBtn = container.querySelector("#raw-retry-all-btn");
    if (retryAllBtn) {
      retryAllBtn.addEventListener("click", () => {
        const stTarget = retryAllBtn.getAttribute("data-bulk-status") || "all_retryable";
        selectionOpts.onRetryAllByStatus?.(stTarget, bulkStatusCount);
      });
    }
  }
  const procBtn = container.querySelector("#raw-process-btn");
  if (procBtn) procBtn.addEventListener("click", onProcessPending);
}

const TELEGRAM_CHANNEL_LABELS = {
  "@internshipscambodia": "Internship Hub",
  "@cbjobopportunity": "CamboJob (TG)",
  "@jobifyworks": "Jobify IT (TG)",
  "@jobnetcambodia": "JobNet (TG)",
  "@opportunityforcambodia": "Opportunity KH",
  "@chanelnha": "Chanelnha (TG)",
  "@cmsmcareers": "Chip Mong (TG)",
  "@lolccareers": "LOLC Careers",
  "@ababankcareer": "ABA Bank (TG)",
  "@camhrjobs": "CamHR (TG)",
};
const HIDDEN_TG_CHANNELS = new Set(["@workingnajob", "@bongthomcom"]);

function extractTelegramHandle(rawName, rawUrl = "") {
  const urlStr = String(rawUrl || "").trim();
  const urlMatch = urlStr.match(/t\.me\/(?:s\/)?([A-Za-z0-9_]+)(?:\/|$)/i);
  if (urlMatch && !/\s/.test(urlStr)) {
    return `@${urlMatch[1]}`;
  }
  const nameStr = String(rawName || "").trim();
  if (/^@[A-Za-z0-9_]+$/.test(nameStr)) {
    return nameStr;
  }
  const low = nameStr.toLowerCase();
  if (low === "internships_cambodia" || low.includes("internships cambodia")) return "@internshipscambodia";
  if (low === "cambojob_telegram" || low.includes("cambojob careers telegram")) return "@CBjobopportunity";
  if (low === "bongthom_telegram" || low.includes("bongthom telegram")) return "@BongThomCom";
  if (low === "workingna_telegram" || low.includes("workingna telegram")) return "@workingnajob";
  return "";
}

export function sourceBrandMeta(rawSource, subHandle = "") {
  const s = String(rawSource || "").trim().toLowerCase();
  if (subHandle || s.startsWith("@") || s.includes("(tg)") || s.includes("telegram") || s.includes("internship hub") || s.includes("opportunity for cambodia")) {
    const cleanHandle = subHandle || (s.startsWith("@") ? rawSource : "");
    return {
      abbr: "TG",
      color: "#0ea5e9",
      domain: cleanHandle ? `t.me/${cleanHandle.replace(/^@/, "")}` : "t.me (Telegram)",
      logoUrl: "assets/telegram.svg",
    };
  }
  if (s.includes("camhr")) return { abbr: "CH", color: "#7c3aed", domain: "camhr.com", logoUrl: "https://www.google.com/s2/favicons?domain=camhr.com&sz=128" };
  if (s.includes("bongthom")) return { abbr: "BT", color: "#059669", domain: "bongthom.com", logoUrl: "https://www.google.com/s2/favicons?domain=bongthom.com&sz=128" };
  if (s.includes("jobify")) return { abbr: "JF", color: "#2563eb", domain: "jobify.works", logoUrl: "https://www.google.com/s2/favicons?domain=jobify.works&sz=128" };
  if (s.includes("jobnet")) return { abbr: "JN", color: "#0284c7", domain: "jobnet.com.kh", logoUrl: "https://www.google.com/s2/favicons?domain=jobnet.com.kh&sz=128" };
  if (s.includes("cambojob")) return { abbr: "CJ", color: "#6d28d9", domain: "cambojob.com", logoUrl: "https://www.google.com/s2/favicons?domain=cambojob.com&sz=128" };
  if (s.includes("reliefweb")) return { abbr: "RW", color: "#10b981", domain: "reliefweb.int", logoUrl: "https://www.google.com/s2/favicons?domain=reliefweb.int&sz=128" };
  if (s.includes("linkedin")) return { abbr: "LI", color: "#0a66c2", domain: "linkedin.com", logoUrl: "https://www.google.com/s2/favicons?domain=linkedin.com&sz=128" };
  if (s.includes("khmer24")) return { abbr: "K24", color: "#0284c7", domain: "khmer24.com", logoUrl: "https://www.google.com/s2/favicons?domain=khmer24.com&sz=128" };
  if (s.includes("workingna")) return { abbr: "WN", color: "#ea580c", domain: "workingna.com", logoUrl: "https://www.google.com/s2/favicons?domain=workingna.com&sz=128" };
  if (s.includes("asean")) return { abbr: "AW", color: "#4f46e5", domain: "asean-works.com", logoUrl: "https://www.google.com/s2/favicons?domain=asean-works.com&sz=128" };
  return { abbr: (rawSource || "JB").slice(0, 2).toUpperCase(), color: "#64748b", domain: "Job Source", logoUrl: "" };
}

function canonicalSourceKey(rawName, rawUrl = "") {
  const tgHandle = extractTelegramHandle(rawName, rawUrl);
  if (tgHandle) return tgHandle.toLowerCase();
  const s = String(rawName || "").trim().toLowerCase();
  if (!s) return "";
  if (s.includes("telegram")) return "telegram";
  if (s.includes("bongthom")) return "bongthom";
  if (s.includes("camhr")) return "camhr";
  if (s.includes("jobnet")) return "jobnet";
  if (s.includes("jobify")) return "jobify";
  if (s.includes("linkedin")) return "linkedin";
  if (s.includes("reliefweb")) return "reliefweb";
  if (s.includes("cambojob")) return "cambojob";
  if (s.includes("khmer24")) return "khmer24";
  if (s.includes("workingna")) return "workingna";
  if (s.includes("asean")) return "aseanworks";
  return s;
}

const CANONICAL_SOURCE_META = {
  bongthom: { label: "BongThom", scrapeKey: "bongthom", mode: "auto" },
  camhr: { label: "CamHR", scrapeKey: "camhr", mode: "auto" },
  jobnet: { label: "JobNet", scrapeKey: "jobnet", mode: "auto" },
  jobify: { label: "Jobify", scrapeKey: "jobify", mode: "auto" },
  linkedin: { label: "LinkedIn", scrapeKey: "linkedin", mode: "auto" },
  reliefweb: { label: "ReliefWeb", scrapeKey: "reliefweb", mode: "auto" },
  cambojob: { label: "CamboJob", scrapeKey: "cambojob", mode: "auto" },
  aseanworks: { label: "Asean-Works", scrapeKey: "aseanworks", mode: "auto" },
  khmer24: { label: "Khmer24", scrapeKey: "khmer24", mode: "import" },
  workingna: { label: "Workingna", scrapeKey: "workingna", mode: "import" },
};

export function renderSourcesView(
  container,
  stats,
  sources,
  onScrapeSource,
  statusFilter = "all",
  onFilterChange = null,
  onImportSource = null
) {
  if (!container) return;
  const countsBySource = stats?.jobs_by_source || {};
  const merged = new Map();

  const ensureEntry = (key, fallbackLabel, tgHandle = "") => {
    if (!key || key === "telegram" || HIDDEN_TG_CHANNELS.has(key)) return null;
    if (!merged.has(key)) {
      const preset = CANONICAL_SOURCE_META[key];
      const isTg = key.startsWith("@");
      const niceLabel = isTg
        ? (TELEGRAM_CHANNEL_LABELS[key] || tgHandle || fallbackLabel || key)
        : (preset ? preset.label : fallbackLabel);
      merged.set(key, {
        key,
        label: niceLabel,
        tgHandle: isTg ? (tgHandle || key) : "",
        scrapeKey: isTg ? (tgHandle || key) : (preset ? preset.scrapeKey : fallbackLabel),
        mode: isTg ? "auto" : (preset ? preset.mode : "auto"),
        count: 0,
      });
    }
    return merged.get(key);
  };

  // 1. Add every configured Telegram channel individually (never combined into 1 card)
  for (const ch of stats?.telegram_channels || []) {
    const handle = extractTelegramHandle(ch);
    if (!handle || handle.toLowerCase() === "@workingnajob") continue;
    ensureEntry(handle.toLowerCase(), handle, handle);
  }

  // 2. Merge all real job counts into their individual channel or web source
  for (const [rawName, cnt] of Object.entries(countsBySource)) {
    const tgHandle = extractTelegramHandle(rawName);
    const key = canonicalSourceKey(rawName);
    const entry = ensureEntry(key, rawName, tgHandle);
    if (entry) entry.count += Number(cnt || 0);
  }

  // 3. Merge registered DB sources cleanly (skipping malformed URLs with spaces)
  for (const s of sources || []) {
    const rawUrl = s.url || s.base_url || "";
    if (/\s/.test(rawUrl)) continue;
    const tgHandle = extractTelegramHandle(s.code || s.name, rawUrl);
    if (tgHandle && tgHandle.toLowerCase() === "@workingnajob") continue;
    const key = canonicalSourceKey(s.code || s.name || rawUrl, rawUrl);
    ensureEntry(key, s.name || key, tgHandle);
  }

  // 4. Ensure core web/API plug-ins are always visible
  ["bongthom", "camhr", "jobnet", "jobify", "cambojob", "aseanworks", "linkedin", "reliefweb"].forEach((k) => {
    ensureEntry(k, CANONICAL_SOURCE_META[k].label);
  });

  const allEntries = Array.from(merged.values()).sort((a, b) => b.count - a.count || a.label.localeCompare(b.label));
  const totalJobs = Math.max(1, allEntries.reduce((acc, e) => acc + e.count, 0));

  const liveCount = allEntries.filter((e) => e.count > 0).length;
  const standbyCount = allEntries.length - liveCount;
  const list = allEntries.filter((e) => {
    const isLive = e.count > 0;
    if (statusFilter === "live") return isLive;
    if (statusFilter === "standby") return !isLive;
    return true;
  });

  const cards = list
    .map((entry, idx) => {
      const count = entry.count;
      const pct = Math.min(100, Math.round((count / totalJobs) * 100));
      const brand = sourceBrandMeta(entry.label, entry.tgHandle);
      const isLive = count > 0;
      const isImportOnly = !isLive && entry.mode === "import";
      const badgeText = isLive ? "● Live" : isImportOnly ? "Import Only" : "Standby";
      const subDomain = entry.tgHandle ? `t.me/${entry.tgHandle.replace(/^@/, "")}` : brand.domain;
      const logoInner = brand.logoUrl
        ? `<img src="${escapeHtml(brand.logoUrl)}" alt="${escapeHtml(entry.label)}" class="source-logo-img" loading="lazy" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" /><span class="source-logo-fallback" style="display:none;background:${brand.color};">${escapeHtml(brand.abbr)}</span>`
        : `<span class="source-logo-fallback" style="background:${brand.color};">${escapeHtml(brand.abbr)}</span>`;
      return `
        <div class="source-card" style="--src-color:${brand.color};animation-delay:${Math.min(idx * 25, 220)}ms;">
          <div style="display:flex;justify-content:space-between;align-items:center;gap:10px;">
            <div style="display:flex;align-items:center;gap:12px;min-width:0;flex:1;">
              <span class="source-logo-box">${logoInner}</span>
              <div style="min-width:0;flex:1;">
                <div class="source-card-title" title="${escapeHtml(entry.label)}">${escapeHtml(entry.label)}</div>
                <div class="source-card-domain" title="${escapeHtml(subDomain)}">${escapeHtml(subDomain)}</div>
              </div>
            </div>
            <span class="status-badge ${isLive ? "active" : "standby"}" style="white-space:nowrap;flex-shrink:0;">${escapeHtml(badgeText)}</span>
          </div>
          <div style="display:flex;align-items:baseline;justify-content:space-between;gap:8px;margin-top:2px;">
            <span style="font-size:28px;font-weight:800;letter-spacing:-0.03em;font-variant-numeric:tabular-nums;">${count.toLocaleString()}</span>
            <span style="font-size:12px;font-weight:700;color:var(--text-muted);">${pct}% share</span>
          </div>
          <div class="source-bar-track"><div class="source-bar-fill" style="width:${pct}%;background:${brand.color};"></div></div>
          <div style="font-size:12px;color:var(--text-muted);">${entry.mode === "import" ? "Compliant / Dataset Import" : "Normalized Job Listings"}</div>
          ${
            entry.mode === "import"
              ? `<button class="btn-primary-pill" data-import-one="${escapeHtml(entry.scrapeKey)}" data-import-label="${escapeHtml(entry.label)}" style="justify-content:center;margin-top:2px;">Import Dataset</button>`
              : `<button class="btn-primary-pill" data-scrape-one="${escapeHtml(entry.scrapeKey)}" style="justify-content:center;margin-top:2px;">Scrape Now</button>`
          }
        </div>
      `;
    })
    .join("");

  container.innerHTML = `
    <article class="card">
      <div class="card-header">
        <div>
          <div style="display:flex;align-items:center;gap:10px;">
            <h2 class="card-title-xl">Job Sources</h2>
            <span class="live-inline-pill"><i class="live-inline-dot"></i>${liveCount} Live</span>
          </div>
          <p style="margin:4px 0 0;font-size:13px;color:var(--text-secondary);">Active scraper plug-ins · Interval: every ${escapeHtml(stats?.next_scrape_in_minutes || 15)} min · ${allEntries.length} unified sources</p>
        </div>
        <div class="demand-toggle" role="group" aria-label="Filter sources">
          <button type="button" class="demand-tab ${statusFilter === "all" ? "active" : ""}" data-src-filter="all">All (${allEntries.length})</button>
          <button type="button" class="demand-tab ${statusFilter === "live" ? "active" : ""}" data-src-filter="live">Live (${liveCount})</button>
          <button type="button" class="demand-tab ${statusFilter === "standby" ? "active" : ""}" data-src-filter="standby">Standby (${standbyCount})</button>
        </div>
      </div>
      <div class="sources-grid">${cards || `<p style="color:var(--text-muted);">No Job Sources match this filter.</p>`}</div>
    </article>
  `;

  if (typeof onFilterChange === "function") {
    container.querySelectorAll("[data-src-filter]").forEach((btn) => {
      btn.addEventListener("click", () => onFilterChange(btn.getAttribute("data-src-filter") || "all"));
    });
  }

  container.querySelectorAll("[data-import-one]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const key = btn.getAttribute("data-import-one") || "";
      const label = btn.getAttribute("data-import-label") || key;
      if (typeof onImportSource === "function") {
        onImportSource({ sourceKey: key, sourceLabel: label });
      } else {
        onScrapeSource(key);
      }
    });
  });

  container.querySelectorAll("[data-scrape-one]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const target = btn.getAttribute("data-scrape-one") || "all";
      const prevLabel = btn.textContent;
      btn.disabled = true;
      btn.textContent = "Running…";
      try {
        await onScrapeSource(target);
      } finally {
        btn.disabled = false;
        btn.textContent = prevLabel;
      }
    });
  });
}
