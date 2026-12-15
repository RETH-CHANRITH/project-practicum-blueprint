/*
 * JobMatch Cambodia Admin Dashboard — Pipeline Ingestion Schedule Timeline
 */

import { escapeHtml } from "./api.js";

const SOURCE_STYLE = {
  camhr: { label: "CamHR", sub: "Job Portal", color: "#7c3aed", tone: "violet", abbr: "CH", logoUrl: "https://www.google.com/s2/favicons?domain=camhr.com&sz=128" },
  bongthom: { label: "BongThom", sub: "Job Portal", color: "#059669", tone: "green", abbr: "BT", logoUrl: "https://www.google.com/s2/favicons?domain=bongthom.com&sz=128" },
  jobify: { label: "Jobify", sub: "Tech Board", color: "#2563eb", tone: "sky", abbr: "JF", logoUrl: "https://www.google.com/s2/favicons?domain=jobify.works&sz=128" },
  jobnet: { label: "JobNet", sub: "Job Portal", color: "#0284c7", tone: "sky", abbr: "JN", logoUrl: "https://www.google.com/s2/favicons?domain=jobnet.com.kh&sz=128" },
  telegram: { label: "Telegram", sub: "Channels", color: "#0ea5e9", tone: "sky", abbr: "TG", logoUrl: "assets/telegram.svg" },
  linkedin: { label: "LinkedIn", sub: "Professional", color: "#0a66c2", tone: "sky", abbr: "IN", logoUrl: "https://www.google.com/s2/favicons?domain=linkedin.com&sz=128" },
  cambojob: { label: "CamboJob", sub: "Job Portal", color: "#6d28d9", tone: "violet", abbr: "CJ", logoUrl: "https://www.google.com/s2/favicons?domain=cambojob.com&sz=128" },
  reliefweb: { label: "ReliefWeb", sub: "UN RSS Feed", color: "#10b981", tone: "green", abbr: "RW", logoUrl: "https://www.google.com/s2/favicons?domain=reliefweb.int&sz=128" },
  khmer24: { label: "Khmer24", sub: "Classifieds", color: "#d97706", tone: "sky", abbr: "K24", logoUrl: "https://www.google.com/s2/favicons?domain=khmer24.com&sz=128" },
  workingna: { label: "Workingna", sub: "Job Portal", color: "#ea580c", tone: "violet", abbr: "WN", logoUrl: "https://www.google.com/s2/favicons?domain=workingna.com&sz=128" },
  aseanworks: { label: "Asean-Works", sub: "Job Portal", color: "#2563eb", tone: "sky", abbr: "AW", logoUrl: "https://www.google.com/s2/favicons?domain=asean-works.com&sz=128" },
};

function normalizeSourceKey(rawSource) {
  const s = String(rawSource || "").trim().toLowerCase();
  if (!s) return "other";
  if (s.startsWith("@") || s.includes("telegram") || s.includes("t.me")) return "telegram";
  if (s.includes("linkedin")) return "linkedin";
  if (s.includes("camhr")) return "camhr";
  if (s.includes("bongthom")) return "bongthom";
  if (s.includes("jobify")) return "jobify";
  if (s.includes("jobnet")) return "jobnet";
  if (s.includes("cambojob")) return "cambojob";
  if (s.includes("reliefweb")) return "reliefweb";
  if (s.includes("khmer24")) return "khmer24";
  if (s.includes("workingna")) return "workingna";
  if (s.includes("asean")) return "aseanworks";
  return s.replace(/^https?:\/\//, "").replace(/^www\./, "").split("/")[0] || s;
}

function buildDynamicMeta(key, sourceObj = null) {
  if (SOURCE_STYLE[key]) return SOURCE_STYLE[key];
  const rawName = (sourceObj?.name || key || "Source").trim();
  let logoUrl = "";
  const urlCandidate = sourceObj?.base_url || (key.includes(".") ? `https://${key}` : "");
  if (urlCandidate) {
    try {
      const host = new URL(urlCandidate).hostname.replace(/^www\./, "");
      if (host) logoUrl = `https://www.google.com/s2/favicons?domain=${encodeURIComponent(host)}&sz=128`;
    } catch {
      // ignore invalid URL
    }
  }
  const cleanLabel = rawName.length > 20 ? `${rawName.slice(0, 18)}…` : rawName;
  return {
    label: cleanLabel,
    sub: "Custom Source",
    color: "#475569",
    tone: "sky",
    abbr: rawName.replace(/[^a-zA-Z0-9]/g, "").slice(0, 2).toUpperCase() || "JS",
    logoUrl,
  };
}

function toLocalDateKey(dateObj) {
  const y = dateObj.getFullYear();
  const m = String(dateObj.getMonth() + 1).padStart(2, "0");
  const d = String(dateObj.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function isoDateKey(value) {
  if (!value) return "";
  const str = String(value).trim();
  if (/^\d{4}-\d{2}-\d{2}$/.test(str)) return str;
  const parsed = new Date(str.includes("T") && !/[zZ]|[+-]\d{2}:?\d{2}$/.test(str) ? `${str}Z` : str);
  if (!Number.isNaN(parsed.getTime())) {
    return toLocalDateKey(parsed);
  }
  return str.length >= 10 ? str.slice(0, 10) : "";
}

function buildLastDays(count = 12) {
  const days = [];
  const weekdayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  const now = new Date();
  for (let offset = count - 1; offset >= 0; offset--) {
    const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() - offset);
    const dowIdx = d.getDay();
    days.push({
      key: toLocalDateKey(d),
      dow: weekdayNames[dowIdx],
      num: d.getDate(),
      isWeekend: dowIdx === 0 || dowIdx === 6,
      isToday: offset === 0,
    });
  }
  return days;
}

export function renderSourceStack(container, stats) {
  if (!container) return;
  const counts = stats?.jobs_by_source || {};
  const keys = Array.from(new Set(Object.keys(counts).map(normalizeSourceKey))).filter((k) => k !== "other");
  const shown = keys.slice(0, 4);
  const extra = Math.max(0, keys.length - shown.length);

  container.setAttribute("data-view", "sources");
  container.style.cursor = "pointer";
  container.innerHTML =
    shown
      .map((k) => {
        const meta = SOURCE_STYLE[k] || { color: "#64748b", abbr: k.slice(0, 2).toUpperCase(), label: k, logoUrl: "" };
        if (meta.logoUrl) {
          return `<span class="stack-chip logo-chip" title="${escapeHtml(meta.label)}"><img src="${escapeHtml(meta.logoUrl)}" alt="${escapeHtml(meta.label)}" class="source-logo-img" onerror="this.style.display='none';this.parentElement.style.background='${meta.color}';this.nextElementSibling.style.display='inline-flex';" /><span class="source-logo-fallback" style="display:none;background:${meta.color};border-radius:50%;font-size:9px;">${escapeHtml(meta.abbr)}</span></span>`;
        }
        return `<span class="stack-chip" style="background:${meta.color}" title="${escapeHtml(meta.label)}">${escapeHtml(meta.abbr)}</span>`;
      })
      .join("") + (extra > 0 ? `<span class="stack-chip c-more" title="View all Job Sources">+${extra}</span>` : "");
}

export function renderTimeline(container, jobs, rawJobs, stats = null, sources = [], { showAll = false } = {}) {
  if (!container) return;
  const days = buildLastDays(12);
  const countsBySourceDay = {};
  const totalBySource = {};
  const sourceObjByKey = {};

  for (const srcObj of sources || []) {
    const key = normalizeSourceKey(srcObj.code || srcObj.name || srcObj.base_url);
    if (key && key !== "other" && !sourceObjByKey[key]) {
      sourceObjByKey[key] = srcObj;
    }
  }

  for (const [rawName, cnt] of Object.entries(stats?.jobs_by_source || {})) {
    const key = normalizeSourceKey(rawName);
    if (key && key !== "other") {
      totalBySource[key] = (totalBySource[key] || 0) + Number(cnt || 0);
    }
  }

  for (const job of jobs || []) {
    const key = normalizeSourceKey(job.source);
    const day = isoDateKey(job.scraped_at || job.posted_at);
    if (!day || key === "other") continue;
    countsBySourceDay[key] = countsBySourceDay[key] || {};
    countsBySourceDay[key][day] = (countsBySourceDay[key][day] || 0) + 1;
  }

  const pendingBySource = {};
  for (const raw of rawJobs || []) {
    if (raw.processing_status === "pending") {
      const key = normalizeSourceKey(raw.source_platform || raw.source_name);
      if (key && key !== "other") {
        pendingBySource[key] = (pendingBySource[key] || 0) + 1;
      }
    }
  }

  // Dynamically discover EVERY active source (from stats, jobs, raw queue) + optional Standby sources
  const discoveredKeys = new Set([
    ...Object.keys(totalBySource),
    ...Object.keys(countsBySourceDay),
    ...Object.keys(pendingBySource),
  ]);
  if (showAll) {
    Object.keys(sourceObjByKey).forEach((k) => discoveredKeys.add(k));
    Object.keys(SOURCE_STYLE).forEach((k) => discoveredKeys.add(k));
  } else if (discoveredKeys.size === 0) {
    ["telegram", "bongthom", "camhr", "jobnet", "jobify"].forEach((k) => discoveredKeys.add(k));
  }

  const activeRows = Array.from(discoveredKeys)
    .filter((k) => k && k !== "other")
    .filter((k) => showAll || (totalBySource[k] || 0) > 0 || Boolean(countsBySourceDay[k]) || (pendingBySource[k] || 0) > 0)
    .sort((a, b) => {
      const scoreA = (totalBySource[a] || 0) * 10 + (pendingBySource[a] || 0);
      const scoreB = (totalBySource[b] || 0) * 10 + (pendingBySource[b] || 0);
      if (scoreB !== scoreA) return scoreB - scoreA;
      return a.localeCompare(b);
    });

  const headHtml = days
    .map(
      (d) =>
        `<div class="tl-day-head ${d.isWeekend ? "weekend" : ""} ${d.isToday ? "today" : ""}">${escapeHtml(d.dow)}<span class="day-num">${d.num}</span></div>`
    )
    .join("");

  let totalWindowJobs = 0;
  let liveTodaySources = 0;

  const rowsHtml = activeRows
    .map((key) => {
      const meta = buildDynamicMeta(key, sourceObjByKey[key]);
      const dayMap = countsBySourceDay[key] || {};
      const totalRecent = days.reduce((acc, d) => acc + (dayMap[d.key] || 0), 0);
      totalWindowJobs += totalRecent;
      const todayKey = days[days.length - 1]?.key || "";
      const ranToday = (dayMap[todayKey] || 0) > 0;
      if (ranToday) liveTodaySources += 1;
      const totalAllTime = totalBySource[key] || totalRecent;
      const pendingCount = pendingBySource[key] || 0;
      const tgChannelCount = key === "telegram" ? (stats?.telegram_channels || []).length : 0;
      const subBase = key === "telegram" && tgChannelCount > 0 ? `${tgChannelCount} Channels` : meta.sub;
      const subText = totalAllTime > 0 ? subBase : `${subBase} · Standby`;

      // Build background cells (uniform columns; diagonal hatch ONLY on weekends)
      const bgCells = days
        .map(
          (d) =>
            `<div class="tl-bg-cell ${d.isWeekend ? "weekend-hatch" : ""} ${d.isToday ? "today-col" : ""}"></div>`
        )
        .join("");

      // Merge consecutive active days into smooth spanning pills (matching reference UI)
      const spans = [];
      let i = 0;
      while (i < days.length) {
        const count = dayMap[days[i].key] || 0;
        if (count > 0) {
          let j = i;
          let sum = 0;
          while (j < days.length && (dayMap[days[j].key] || 0) > 0) {
            sum += dayMap[days[j].key] || 0;
            j++;
          }
          const spanLen = j - i;
          const includesToday = days.slice(i, j).some((d) => d.isToday);
          spans.push({
            start: i + 1,
            len: spanLen,
            total: sum,
            badge: includesToday ? "Live" : "OK",
            tone: meta.tone,
            rangeLabel: spanLen > 1 ? `${days[i].key.slice(5)}–${days[j - 1].key.slice(5)}` : days[i].key,
          });
          i = j;
        } else {
          i++;
        }
      }

      if (!spans.length && pendingCount > 0) {
        spans.push({
          start: days.length,
          len: 1,
          total: pendingCount,
          badge: "Pending",
          tone: "sky",
          rangeLabel: `${pendingCount} pending in Raw Queue`,
        });
      }

      const pillsHtml = spans
        .map((sp, spIdx) => {
          const leftPct = ((sp.start - 1) / days.length) * 100;
          const widthPct = (sp.len / days.length) * 100;
          const isSingle = sp.len === 1;
          const text = isSingle
            ? `+${sp.total}`
            : sp.len === 2
              ? `+${sp.total} jobs`
              : `${meta.label} · +${sp.total} jobs`;
          const delayMs = spIdx * 60 + 40;
          const iconSvg = !isSingle
            ? `<span class="tl-span-icon" aria-hidden="true"><svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4"><path d="M5 12l5 5L20 7"/></svg></span>`
            : "";
          return `
            <div class="tl-span-pill ${sp.tone} ${isSingle ? "single-day" : ""}"
                 data-timeline-source="${escapeHtml(meta.label)}"
                 style="left:calc(${leftPct}% + 3px);width:calc(${widthPct}% - 6px);--delay:${delayMs}ms;"
                 title="${escapeHtml(meta.label)} (${escapeHtml(sp.rangeLabel)}): ${sp.total} jobs — click to filter">
              <span class="tl-span-left">${iconSvg}<span class="tl-span-label">${escapeHtml(text)}</span></span>
              <span class="tl-span-badge"><span class="tl-span-dot ${sp.badge === "Live" ? "live" : ""}"></span>${escapeHtml(sp.badge)}</span>
            </div>
          `;
        })
        .join("");

      const logoInner = meta.logoUrl
        ? `<img src="${escapeHtml(meta.logoUrl)}" alt="${escapeHtml(meta.label)}" class="source-logo-img" loading="lazy" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" /><span class="source-logo-fallback" style="display:none;background:${meta.color};">${escapeHtml(meta.abbr)}</span>`
        : `<span class="source-logo-fallback" style="background:${meta.color};">${escapeHtml(meta.abbr)}</span>`;

      return `
        <div class="tl-row">
          <div class="source-cell ${ranToday ? "is-live-today" : ""}" data-timeline-source="${escapeHtml(meta.label)}" style="cursor:pointer;" title="Filter Job Listings by ${escapeHtml(meta.label)}">
            <span class="source-logo-box" style="width:36px;height:36px;border-radius:10px;padding:5px;">${logoInner}</span>
            <div class="source-cell-text">
              <div class="source-name-row">
                <span class="source-name">${escapeHtml(meta.label)}</span>
                ${ranToday ? `<i class="source-live-dot" title="Ingested today"></i>` : ""}
              </div>
              <div class="source-sub">${escapeHtml(subText)}</div>
            </div>
            <span class="source-count-badge ${totalAllTime > 0 ? "" : "muted"}">${totalAllTime.toLocaleString()}</span>
          </div>
          <div class="tl-track">
            <div class="tl-bg-grid" style="grid-template-columns:repeat(${days.length},minmax(0,1fr));">
              ${bgCells}
            </div>
            <div class="tl-today-line" style="left:calc(${((days.length - 0.5) / days.length) * 100}%);"></div>
            ${pillsHtml}
          </div>
        </div>
      `;
    })
    .join("");

  const subtitleEl = document.getElementById("timeline-subtitle");
  if (subtitleEl) {
    const totalAll = Number(stats?.total_jobs || 0);
    subtitleEl.textContent = `Last 12 days · ${activeRows.length} sources shown · ${liveTodaySources} live today · ${totalAll.toLocaleString()} total jobs`;
  }

  container.innerHTML = `
    <div class="tl-wrapper">
      <div class="tl-header-row">
        <div class="timeline-source-head">Job Sources</div>
        <div class="tl-days-grid" style="grid-template-columns:repeat(${days.length},minmax(0,1fr));">
          ${headHtml}
        </div>
      </div>
      <div class="tl-rows">${rowsHtml}</div>
      <div class="tl-footer-bar">
        <div class="tl-legend">
          <span><i class="tl-leg-dot live"></i>Live Today</span>
          <span><i class="tl-leg-dot ok"></i>Completed Run</span>
          <span><i class="tl-leg-swatch"></i>Weekend</span>
        </div>
        <div class="tl-window-total">
          <strong>+${totalWindowJobs.toLocaleString()} jobs</strong> ingested in the last 12 days
        </div>
      </div>
    </div>
  `;
}
