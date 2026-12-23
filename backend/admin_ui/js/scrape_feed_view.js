/*
 * JobMatch Cambodia Admin Dashboard — Scrape Feed (Chronological Activity Stream)
 *
 * Groups live scraped jobs across LinkedIn, Web Portals & Telegram channels by
 * Today, Yesterday, and exact Calendar Date & Time, with dynamic source/date
 * filtering, instant search, live counts, and smooth staggered transitions.
 */

import { escapeHtml } from "./api.js";
import { renderSourceLogoBox, sourceBrandMeta } from "./views.js";

function parseJobDate(job) {
  const raw = job?.scraped_at || job?.posted_at;
  if (!raw) return null;
  let str = String(raw).trim();
  if (!str) return null;
  // Treat naive ISO timestamps from FastAPI/Postgres as UTC
  if (/^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}/.test(str) && !/[zZ]|[+-]\d{2}:?\d{2}$/.test(str)) {
    str = str.replace(" ", "T") + "Z";
  }
  const d = new Date(str);
  return Number.isNaN(d.getTime()) ? null : d;
}

function toLocalDateKey(d) {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

function formatClockTime(d) {
  return d.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", hour12: false });
}

function formatRelativeAgo(d, nowMs) {
  const diffSec = Math.max(0, Math.floor((nowMs - d.getTime()) / 1000));
  if (diffSec < 60) return "just now";
  const mins = Math.floor(diffSec / 60);
  if (mins < 60) return `${mins}m ago`;
  const hrs = Math.floor(mins / 60);
  if (hrs < 24) return `${hrs}h ago`;
  const days = Math.floor(hrs / 24);
  if (days === 1) return "1d ago";
  if (days < 30) return `${days}d ago`;
  return d.toLocaleDateString([], { day: "2-digit", month: "short" });
}

function formatDayHeading(dateKey, todayKey, yesterdayKey) {
  if (dateKey === todayKey) {
    return { primary: "Today", isToday: true, isYesterday: false };
  }
  if (dateKey === yesterdayKey) {
    return { primary: "Yesterday", isToday: false, isYesterday: true };
  }
  const [y, m, d] = dateKey.split("-").map(Number);
  const dt = new Date(y, (m || 1) - 1, d || 1);
  return {
    primary: dt.toLocaleDateString([], { weekday: "short", day: "2-digit", month: "short", year: "numeric" }),
    isToday: false,
    isYesterday: false,
  };
}

function formatShortCalendarDate(dateKey) {
  const [y, m, d] = dateKey.split("-").map(Number);
  const dt = new Date(y, (m || 1) - 1, d || 1);
  return dt.toLocaleDateString([], { day: "2-digit", month: "short", year: "numeric" });
}

function formatSalaryBadge(job) {
  const cur = job.salary_currency === "KHR" ? "KHR " : "$";
  if (job.salary_min && job.salary_max) {
    if (Number(job.salary_min) === Number(job.salary_max)) {
      return `${cur}${Number(job.salary_min).toLocaleString()}`;
    }
    return `${cur}${Number(job.salary_min).toLocaleString()}–${cur}${Number(job.salary_max).toLocaleString()}`;
  }
  if (job.salary_min) return `From ${cur}${Number(job.salary_min).toLocaleString()}`;
  if (job.salary_max) return `Up to ${cur}${Number(job.salary_max).toLocaleString()}`;
  if (job.is_negotiable) return "Negotiable";
  return "";
}

function normalizeSourceBucket(job) {
  const src = String(job?.source || "").trim();
  const low = src.toLowerCase();
  const urlLow = String(job?.source_url || "").toLowerCase();
  if (low.includes("linkedin") || urlLow.includes("linkedin.com")) {
    return { key: "LinkedIn", label: "LinkedIn", isTelegram: false };
  }
  if (src.startsWith("@") || low.includes("telegram") || urlLow.includes("t.me/")) {
    const m = urlLow.match(/t\.me\/(?:s\/)?([a-z0-9_]+)/i);
    const handle = src.startsWith("@") ? src : m ? `@${m[1]}` : "Telegram";
    return { key: handle, label: handle, isTelegram: true };
  }
  return { key: src || "Other", label: src || "Other", isTelegram: false };
}

export function renderScrapeFeedView(container, jobs = [], filterInput = {}, handlers = {}) {
  if (!container) return;

  const filter = {
    dateRange: filterInput.dateRange || "all", // all | today | yesterday | 7d | 30d | exact
    exactDate: filterInput.exactDate || "",
    source: filterInput.source || "",
    search: filterInput.search || "",
    sort: filterInput.sort || "desc", // desc | asc
    limit: Number(filterInput.limit || 60),
    collapsedDays: filterInput.collapsedDays instanceof Set ? filterInput.collapsedDays : new Set(),
    animate: filterInput.animate !== false,
  };

  const now = new Date();
  const nowMs = now.getTime();
  const todayKey = toLocalDateKey(now);
  const yestDate = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
  const yesterdayKey = toLocalDateKey(yestDate);
  const sevenDaysAgoMs = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 6).getTime();
  const thirtyDaysAgoMs = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 29).getTime();

  // Enrich every job with parsed local date & normalized source bucket
  const enriched = (Array.isArray(jobs) ? jobs : [])
    .map((job) => {
      const dt = parseJobDate(job);
      const bucket = normalizeSourceBucket(job);
      return {
        job,
        dt,
        ts: dt ? dt.getTime() : 0,
        dateKey: dt ? toLocalDateKey(dt) : "unknown",
        bucket,
      };
    })
    .filter((item) => item.dt !== null);

  // Global date KPI counts across all scraped jobs
  let todayTotal = 0;
  let yesterdayTotal = 0;
  let last7Total = 0;
  let latestItem = null;
  const allSourceKeys = new Set();

  for (const item of enriched) {
    if (item.dateKey === todayKey) todayTotal++;
    if (item.dateKey === yesterdayKey) yesterdayTotal++;
    if (item.ts >= sevenDaysAgoMs) last7Total++;
    if (!latestItem || item.ts > latestItem.ts) latestItem = item;
    allSourceKeys.add(item.bucket.key);
  }

  // Step 1: Filter by active Date Range / Exact Date first so source pill counts
  // dynamically reflect the chosen period (e.g. Today: LinkedIn 20, BongThom 5, ...)
  const dateScoped = enriched.filter((item) => {
    if (filter.exactDate) return item.dateKey === filter.exactDate;
    if (filter.dateRange === "today") return item.dateKey === todayKey;
    if (filter.dateRange === "yesterday") return item.dateKey === yesterdayKey;
    if (filter.dateRange === "7d") return item.ts >= sevenDaysAgoMs;
    if (filter.dateRange === "30d") return item.ts >= thirtyDaysAgoMs;
    return true;
  });

  // Compute dynamic per-source counts for the active date range
  const sourceCounts = new Map();
  let telegramAllCount = 0;
  for (const item of dateScoped) {
    const k = item.bucket.key;
    sourceCounts.set(k, (sourceCounts.get(k) || 0) + 1);
    if (item.bucket.isTelegram) telegramAllCount++;
  }
  // Keep currently selected source visible even if 0 in this date slice
  if (filter.source && filter.source !== "__telegram__" && !sourceCounts.has(filter.source)) {
    sourceCounts.set(filter.source, 0);
  }

  // Build ordered source pills (LinkedIn + top portals + Telegram All + individual @channels)
  const portalSources = [];
  const telegramChannels = [];
  for (const [key, count] of sourceCounts.entries()) {
    if (key.startsWith("@") || key.toLowerCase() === "telegram") {
      telegramChannels.push({ key, label: key, count });
    } else {
      portalSources.push({ key, label: key, count });
    }
  }
  portalSources.sort((a, b) => {
    if (a.key === "LinkedIn") return -1;
    if (b.key === "LinkedIn") return 1;
    return b.count - a.count;
  });
  telegramChannels.sort((a, b) => b.count - a.count);

  // Step 2: Apply Source + Search filters on top of dateScoped
  const searchNeedle = filter.search.trim().toLowerCase();
  const filtered = dateScoped.filter((item) => {
    // Source filter
    if (filter.source) {
      if (filter.source === "__telegram__") {
        if (!item.bucket.isTelegram) return false;
      } else if (item.bucket.key.toLowerCase() !== filter.source.toLowerCase()) {
        return false;
      }
    }

    // Search filter
    if (searchNeedle) {
      const j = item.job;
      const hay = [
        j.title,
        j.company,
        j.normalized_location,
        j.location,
        j.source,
        j.job_category,
        ...(Array.isArray(j.skills) ? j.skills : []),
      ]
        .filter(Boolean)
        .join(" ")
        .toLowerCase();
      if (!hay.includes(searchNeedle)) return false;
    }
    return true;
  });

  // Sort strictly by date & time
  filtered.sort((a, b) => (filter.sort === "asc" ? a.ts - b.ts : b.ts - a.ts));

  const totalMatched = filtered.length;
  const visibleItems = filtered.slice(0, filter.limit);
  const remainingCount = Math.max(0, totalMatched - visibleItems.length);

  // Group visible items by calendar day
  const dayMap = new Map();
  for (const item of visibleItems) {
    if (!dayMap.has(item.dateKey)) {
      dayMap.set(item.dateKey, []);
    }
    dayMap.get(item.dateKey).push(item);
  }

  const totalEnriched = Math.max(1, enriched.length);
  const pctToday = Math.round((todayTotal / totalEnriched) * 100);
  const pctYest = Math.round((yesterdayTotal / totalEnriched) * 100);
  const pct7d = Math.round((last7Total / totalEnriched) * 100);
  const distinctSources = allSourceKeys.size;
  const activePeriodLabel = filter.exactDate
    ? formatShortCalendarDate(filter.exactDate)
    : filter.dateRange === "today"
    ? "Today"
    : filter.dateRange === "yesterday"
    ? "Yesterday"
    : filter.dateRange === "7d"
    ? "Last 7 Days"
    : filter.dateRange === "30d"
    ? "Last 30 Days"
    : "All Dates";

  const dateTabs = [
    { id: "all", label: `All Dates (${enriched.length})` },
    { id: "today", label: `Today (${todayTotal})` },
    { id: "yesterday", label: `Yesterday (${yesterdayTotal})` },
    { id: "7d", label: `Last 7 Days (${last7Total})` },
    { id: "30d", label: "Last 30 Days" },
  ];

  const datePillsHtml = dateTabs
    .map((tab) => {
      const active = !filter.exactDate && filter.dateRange === tab.id;
      return `<button type="button" class="filter-pill ${active ? "active" : ""}" data-sf-date="${escapeHtml(tab.id)}">${escapeHtml(tab.label)}</button>`;
    })
    .join("");

  const sourcePillsHtml = [
    `<button type="button" class="sf-src-pill ${!filter.source ? "active" : ""}" data-sf-source="">
      <span class="sf-src-dot" style="background:var(--accent-blue);"></span>
      <span>All (${escapeHtml(activePeriodLabel)})</span>
      <span class="sf-src-count">${dateScoped.length}</span>
    </button>`,
    ...portalSources.map((s) => {
      const brand = sourceBrandMeta(s.key);
      const active = filter.source.toLowerCase() === s.key.toLowerCase();
      return `<button type="button" class="sf-src-pill ${active ? "active" : ""}" data-sf-source="${escapeHtml(s.key)}">
        <span class="sf-src-dot" style="background:${brand.color};"></span>
        <span>${escapeHtml(s.label)}</span>
        <span class="sf-src-count">${s.count}</span>
      </button>`;
    }),
    ...(telegramAllCount > 0
      ? [
          `<button type="button" class="sf-src-pill ${filter.source === "__telegram__" ? "active" : ""}" data-sf-source="__telegram__">
            <span class="sf-src-dot" style="background:#0ea5e9;"></span>
            <span>Telegram (All)</span>
            <span class="sf-src-count">${telegramAllCount}</span>
          </button>`,
        ]
      : []),
    ...telegramChannels.map((ch) => {
      const active = filter.source.toLowerCase() === ch.key.toLowerCase();
      return `<button type="button" class="sf-src-pill ${active ? "active" : ""}" data-sf-source="${escapeHtml(ch.key)}">
        <span class="sf-src-dot" style="background:#0284c7;"></span>
        <span>${escapeHtml(ch.label)}</span>
        <span class="sf-src-count">${ch.count}</span>
      </button>`;
    }),
  ].join("");

  let cardIndex = 0;
  const daySectionsHtml = Array.from(dayMap.entries())
    .map(([dateKey, dayItems]) => {
      const heading = formatDayHeading(dateKey, todayKey, yesterdayKey);
      const collapsed = filter.collapsedDays.has(dateKey);
      const calLabel = formatShortCalendarDate(dateKey);

      // Full per-day source breakdown (e.g. LinkedIn · 20, BongThom · 5, @cmsmcareers · 3)
      // Count across ALL filtered items for this day (even if paginated by Load More)
      const fullDayItems = filtered.filter((it) => it.dateKey === dateKey);
      const perDaySrc = new Map();
      for (const it of fullDayItems) {
        perDaySrc.set(it.bucket.label, (perDaySrc.get(it.bucket.label) || 0) + 1);
      }
      const dayChipsHtml = Array.from(perDaySrc.entries())
        .sort((a, b) => b[1] - a[1])
        .map(([label, cnt]) => {
          const brand = sourceBrandMeta(label);
          return `<span class="sf-day-src-chip" data-sf-day-source="${escapeHtml(label)}" title="Filter by ${escapeHtml(label)}" style="--chip-color:${brand.color};"><i class="sf-day-src-dot"></i>${escapeHtml(label)} · ${cnt}</span>`;
        })
        .join("");

      const rowsHtml = dayItems
        .map((item) => {
          const j = item.job;
          const brand = sourceBrandMeta(j.source || item.bucket.label);
          const clock = formatClockTime(item.dt);
          const ago = formatRelativeAgo(item.dt, nowMs);
          const salary = formatSalaryBadge(j);
          const loc = j.normalized_location || j.location || "";
          const delayMs = Math.min(cardIndex * 24, 320);
          cardIndex++;

          return `
            <div class="sf-entry" data-sf-job-id="${escapeHtml(j.id)}" style="--src-color:${brand.color};--enter-delay:${delayMs}ms;">
              <div class="sf-time-col">
                <span class="sf-clock">${escapeHtml(clock)}</span>
                <span class="sf-ago">${escapeHtml(ago)}</span>
              </div>
              <div class="sf-rail-col" aria-hidden="true">
                <span class="sf-rail-dot"></span>
                <span class="sf-rail-line"></span>
              </div>
              <div class="sf-card">
                <div class="sf-card-top">
                  <div class="sf-card-main">
                    ${renderSourceLogoBox(j.source || item.bucket.label, 38)}
                    <div class="sf-card-text">
                      <div class="sf-card-title">${escapeHtml(j.title || "Untitled Vacancy")}</div>
                      <div class="sf-card-sub">
                        <strong>${escapeHtml(j.company || "Confidential")}</strong>
                        ${loc ? `<span class="sf-sep">·</span><span>${escapeHtml(loc)}</span>` : ""}
                      </div>
                    </div>
                  </div>
                  <div class="sf-card-actions">
                    <span class="sf-source-badge" style="--badge-color:${brand.color};">${escapeHtml(item.bucket.label)}</span>
                    ${
                      j.source_url
                        ? `<a class="sf-open-link" href="${escapeHtml(j.source_url)}" target="_blank" rel="noopener noreferrer" title="Open original scraped post">Open ↗</a>`
                        : ""
                    }
                  </div>
                </div>
                <div class="sf-card-meta">
                  ${salary ? `<span class="sf-meta-chip salary">${escapeHtml(salary)}</span>` : ""}
                  ${j.job_type ? `<span class="sf-meta-chip">${escapeHtml(String(j.job_type).replace(/_/g, " "))}</span>` : ""}
                  ${j.work_arrangement ? `<span class="sf-meta-chip">${escapeHtml(j.work_arrangement)}</span>` : ""}
                  ${j.job_category ? `<span class="sf-meta-chip cat">${escapeHtml(j.job_category)}</span>` : ""}
                  <span class="sf-meta-id">#${escapeHtml(j.id)}</span>
                </div>
              </div>
            </div>
          `;
        })
        .join("");

      return `
        <section class="sf-day-group ${collapsed ? "collapsed" : ""}" data-sf-day="${escapeHtml(dateKey)}">
          <button type="button" class="sf-day-header" data-sf-toggle-day="${escapeHtml(dateKey)}" aria-expanded="${collapsed ? "false" : "true"}">
            <div class="sf-day-left">
              ${heading.isToday ? `<span class="sf-today-pulse" aria-hidden="true"></span>` : ""}
              <span class="sf-day-title">${escapeHtml(heading.primary)}</span>
              ${heading.isToday || heading.isYesterday ? `<span class="sf-day-date">${escapeHtml(calLabel)}</span>` : ""}
              <span class="sf-day-count">${fullDayItems.length} scraped</span>
            </div>
            <div class="sf-day-right">
              <div class="sf-day-chips">${dayChipsHtml}</div>
              <span class="sf-day-chevron" aria-hidden="true">▾</span>
            </div>
          </button>
          <div class="sf-day-body">
            <div class="sf-day-list">${rowsHtml}</div>
          </div>
        </section>
      `;
    })
    .join("");

  const latestLabel = latestItem ? formatRelativeAgo(latestItem.dt, nowMs) : "—";
  const latestClock = latestItem
    ? `${toLocalDateKey(latestItem.dt) === todayKey ? "Today" : formatShortCalendarDate(toLocalDateKey(latestItem.dt))} · ${formatClockTime(latestItem.dt)}`
    : "No scrapes yet";

  // Preserve search focus & caret across live re-renders
  const prevSearchEl = container.querySelector("#sf-search-input");
  const hadSearchFocus = prevSearchEl && document.activeElement === prevSearchEl;
  const prevCaret = hadSearchFocus ? prevSearchEl.selectionStart : null;

  container.innerHTML = `
    <article class="card sf-shell">
      <div class="card-header">
        <div>
          <div style="display:flex;align-items:center;gap:10px;flex-wrap:wrap;">
            <h2 class="card-title-xl">Scrape Feed</h2>
            <span class="live-inline-pill"><i class="live-inline-dot"></i>Real-time Stream</span>
          </div>
          <p style="margin:4px 0 0;font-size:13px;color:var(--text-secondary);">Live chronological feed of scraped vacancies from LinkedIn, Job Portals &amp; Telegram — grouped by Today, Yesterday &amp; exact date/time</p>
        </div>
        <div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap;">
          <button type="button" id="sf-sort-btn" class="chip-btn" title="Switch chronological order">
            ${filter.sort === "desc" ? "↓ Newest First" : "↑ Oldest First"}
          </button>
        </div>
      </div>

      <div class="jobs-kpi-strip">
        <div class="kpi-mini sf-kpi-card" data-sf-kpi-date="today" role="button" tabindex="0" title="Filter Today's scraped jobs">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot green"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><circle cx="12" cy="12" r="9"/><polyline points="12 7 12 12 15 14"/></svg></span>
              <div><div class="kpi-mini-val">${todayTotal}</div><div class="kpi-mini-label">Scraped Today</div></div>
            </div>
            <span class="kpi-pct-pill tone-green">${pctToday}%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${Math.max(todayTotal ? 8 : 0, pctToday)}%;background:#10b981;"></div></div>
        </div>

        <div class="kpi-mini sf-kpi-card" data-sf-kpi-date="yesterday" role="button" tabindex="0" title="Filter Yesterday's scraped jobs">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot sky"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="4" width="18" height="18" rx="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg></span>
              <div><div class="kpi-mini-val">${yesterdayTotal}</div><div class="kpi-mini-label">Yesterday</div></div>
            </div>
            <span class="kpi-pct-pill tone-sky">${pctYest}%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${Math.max(yesterdayTotal ? 8 : 0, pctYest)}%;background:#0ea5e9;"></div></div>
        </div>

        <div class="kpi-mini sf-kpi-card" data-sf-kpi-date="7d" role="button" tabindex="0" title="Filter Last 7 Days">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot blue"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg></span>
              <div><div class="kpi-mini-val">${last7Total}</div><div class="kpi-mini-label">Last 7 Days</div></div>
            </div>
            <span class="kpi-pct-pill">${pct7d}%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${Math.max(last7Total ? 8 : 0, pct7d)}%;background:#2563eb;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot violet"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 2a10 10 0 1 0 10 10"/><path d="M12 6v6l4 2"/><circle cx="19" cy="5" r="3"/></svg></span>
              <div><div class="kpi-mini-val">${escapeHtml(latestLabel)}</div><div class="kpi-mini-label">${distinctSources} Active Sources · ${escapeHtml(latestClock)}</div></div>
            </div>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:100%;background:linear-gradient(90deg,#6366f1,#0ea5e9);"></div></div>
        </div>
      </div>

      <div class="sf-controls">
        <div class="sf-date-row">
          <div class="filter-pills-row" style="margin:0;">${datePillsHtml}</div>
          <div class="sf-date-picker-wrap">
            <label for="sf-exact-date" class="sf-date-label">Pick date</label>
            <input type="date" id="sf-exact-date" class="sf-date-input" value="${escapeHtml(filter.exactDate)}" max="${escapeHtml(todayKey)}" />
            ${
              filter.exactDate
                ? `<button type="button" id="sf-clear-date-btn" class="raw-bulk-ghost-btn" title="Clear exact date">Clear</button>`
                : ""
            }
          </div>
        </div>

        <div class="sf-source-strip" role="group" aria-label="Filter scraped jobs by source">
          ${sourcePillsHtml}
        </div>

        <div class="sf-search-bar-row">
          <div class="sf-search-box">
            <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
            <input type="text" id="sf-search-input" value="${escapeHtml(filter.search)}" placeholder="Filter scraped feed by role, company, location, or skill…" autocomplete="off" />
            ${filter.search ? `<button type="button" id="sf-search-clear" class="sf-search-clear" aria-label="Clear search">×</button>` : ""}
          </div>
          <div class="sf-match-summary">
            Showing <strong>${visibleItems.length}</strong> of <strong>${totalMatched}</strong> matching jobs
            ${filter.source || filter.exactDate || filter.dateRange !== "all" || filter.search ? `<button type="button" id="sf-reset-all-btn" class="raw-bulk-ghost-btn" style="margin-left:8px;">Reset filters</button>` : ""}
          </div>
        </div>
      </div>

      <div class="sf-timeline-stage ${filter.animate ? "sf-animate" : ""}">
        ${
          daySectionsHtml ||
          `<div class="sf-empty-state">
            <svg width="36" height="36" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6"><circle cx="12" cy="12" r="9"/><polyline points="12 7 12 12 15 14"/></svg>
            <strong>No scraped jobs for this filter</strong>
            <p>Try switching to All Dates, selecting another source, or running a fresh scrape.</p>
          </div>`
        }
      </div>

      ${
        remainingCount > 0
          ? `<div class="sf-load-more-wrap">
              <button type="button" id="sf-load-more-btn" class="sf-load-more-btn">Load More (${remainingCount} remaining)</button>
            </div>`
          : ""
      }
    </article>
  `;

  if (hadSearchFocus) {
    const newSearchEl = container.querySelector("#sf-search-input");
    if (newSearchEl) {
      newSearchEl.focus();
      if (prevCaret !== null) {
        newSearchEl.setSelectionRange(prevCaret, prevCaret);
      }
    }
  }

  // Bind interactions
  const update = (patch, animate = true) =>
    handlers.onFilterChange?.({ ...filter, ...patch, animate });

  container.querySelectorAll("[data-sf-date]").forEach((btn) => {
    btn.addEventListener("click", () => {
      update({ dateRange: btn.getAttribute("data-sf-date") || "all", exactDate: "", limit: 60 });
    });
  });

  container.querySelectorAll("[data-sf-kpi-date]").forEach((card) => {
    const go = () => update({ dateRange: card.getAttribute("data-sf-kpi-date") || "all", exactDate: "", limit: 60 });
    card.addEventListener("click", go);
    card.addEventListener("keydown", (e) => {
      if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        go();
      }
    });
  });

  const dateInput = container.querySelector("#sf-exact-date");
  if (dateInput) {
    dateInput.addEventListener("change", () => {
      const val = dateInput.value || "";
      update({ exactDate: val, dateRange: val ? "exact" : "all", limit: 60 });
    });
  }
  const clearDateBtn = container.querySelector("#sf-clear-date-btn");
  if (clearDateBtn) {
    clearDateBtn.addEventListener("click", () => update({ exactDate: "", dateRange: "all", limit: 60 }));
  }

  container.querySelectorAll("[data-sf-source]").forEach((btn) => {
    btn.addEventListener("click", () => {
      update({ source: btn.getAttribute("data-sf-source") || "", limit: 60 });
    });
  });

  const searchInput = container.querySelector("#sf-search-input");
  if (searchInput) {
    searchInput.addEventListener("input", () => {
      update({ search: searchInput.value, limit: 60 }, false);
    });
  }
  const searchClear = container.querySelector("#sf-search-clear");
  if (searchClear) {
    searchClear.addEventListener("click", () => update({ search: "", limit: 60 }));
  }
  const resetAllBtn = container.querySelector("#sf-reset-all-btn");
  if (resetAllBtn) {
    resetAllBtn.addEventListener("click", () =>
      update({ dateRange: "all", exactDate: "", source: "", search: "", limit: 60 })
    );
  }

  const sortBtn = container.querySelector("#sf-sort-btn");
  if (sortBtn) {
    sortBtn.addEventListener("click", () => {
      update({ sort: filter.sort === "desc" ? "asc" : "desc" });
    });
  }

  container.querySelectorAll("[data-sf-day-source]").forEach((chip) => {
    chip.addEventListener("click", (e) => {
      e.stopPropagation();
      const src = chip.getAttribute("data-sf-day-source") || "";
      update({ source: filter.source.toLowerCase() === src.toLowerCase() ? "" : src, limit: 60 });
    });
  });

  container.querySelectorAll("[data-sf-toggle-day]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const dayKey = btn.getAttribute("data-sf-toggle-day");
      if (!dayKey) return;
      const nextCollapsed = new Set(filter.collapsedDays);
      if (nextCollapsed.has(dayKey)) nextCollapsed.delete(dayKey);
      else nextCollapsed.add(dayKey);
      const sec = btn.closest(".sf-day-group");
      if (sec) {
        const isNowCollapsed = nextCollapsed.has(dayKey);
        sec.classList.toggle("collapsed", isNowCollapsed);
        btn.setAttribute("aria-expanded", isNowCollapsed ? "false" : "true");
      }
      handlers.onCollapsedChange?.(nextCollapsed);
    });
  });

  container.querySelectorAll("[data-sf-job-id]").forEach((entry) => {
    entry.addEventListener("click", (e) => {
      if (e.target.closest("a, button")) return;
      const id = Number(entry.getAttribute("data-sf-job-id"));
      const found = visibleItems.find((it) => Number(it.job.id) === id);
      if (found) handlers.onOpenJob?.(found.job);
    });
  });

  const loadMoreBtn = container.querySelector("#sf-load-more-btn");
  if (loadMoreBtn) {
    loadMoreBtn.addEventListener("click", () => {
      update({ limit: filter.limit + 60 });
    });
  }
}
