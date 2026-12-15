/*
 * JobMatch Cambodia Admin Dashboard — Bento Card Widgets
 */

import { escapeHtml } from "./api.js";
import { renderRobotSvg } from "./ai_robot.js";

const SOURCE_LOGO_MAP = {
  camhr: { tone: "indigo", abbr: "CH", logoUrl: "https://www.google.com/s2/favicons?domain=camhr.com&sz=128" },
  bongthom: { tone: "green", abbr: "BT", logoUrl: "https://www.google.com/s2/favicons?domain=bongthom.com&sz=128" },
  jobify: { tone: "blue", abbr: "JF", logoUrl: "https://www.google.com/s2/favicons?domain=jobify.works&sz=128" },
  jobnet: { tone: "violet", abbr: "JN", logoUrl: "https://www.google.com/s2/favicons?domain=jobnet.com.kh&sz=128" },
  telegram: { tone: "sky", abbr: "TG", logoUrl: "assets/telegram.svg" },
  cambojob: { tone: "violet", abbr: "CJ", logoUrl: "https://www.google.com/s2/favicons?domain=cambojob.com&sz=128" },
  reliefweb: { tone: "amber", abbr: "RW", logoUrl: "https://www.google.com/s2/favicons?domain=reliefweb.int&sz=128" },
  khmer24: { tone: "amber", abbr: "K24", logoUrl: "https://www.google.com/s2/favicons?domain=khmer24.com&sz=128" },
};

function _resolveSourceBrand(src) {
  const s = String(src || "").trim().toLowerCase();
  if (s.includes("telegram") || s.startsWith("@")) return SOURCE_LOGO_MAP.telegram;
  if (s.includes("jobify")) return SOURCE_LOGO_MAP.jobify;
  if (s.includes("camhr")) return SOURCE_LOGO_MAP.camhr;
  if (s.includes("bongthom")) return SOURCE_LOGO_MAP.bongthom;
  if (s.includes("jobnet")) return SOURCE_LOGO_MAP.jobnet;
  if (s.includes("cambojob")) return SOURCE_LOGO_MAP.cambojob;
  if (s.includes("reliefweb")) return SOURCE_LOGO_MAP.reliefweb;
  if (s.includes("khmer24")) return SOURCE_LOGO_MAP.khmer24;
  return { tone: "slate", abbr: (s.replace("@", "").slice(0, 2) || "JM").toUpperCase(), logoUrl: "" };
}

function _formatSalaryShort(job) {
  if (job.salary_min != null) {
    const min = Number(job.salary_min);
    const max = job.salary_max != null ? Number(job.salary_max) : null;
    const curr = job.salary_currency || "USD";
    const sym = curr === "USD" ? "$" : `${curr} `;
    return max && max !== min ? `${sym}${min.toLocaleString()}–${max.toLocaleString()}` : `${sym}${min.toLocaleString()}`;
  }
  return job.is_negotiable ? "Negotiable" : "";
}

const CHART_PALETTE = [
  { id: "c0", top: "#3b82f6", bottom: "#1d4ed8", solid: "#2563eb" },
  { id: "c1", top: "#6366f1", bottom: "#4338ca", solid: "#4f46e5" },
  { id: "c2", top: "#8b5cf6", bottom: "#6d28d9", solid: "#7c3aed" },
  { id: "c3", top: "#38bdf8", bottom: "#0284c7", solid: "#0284c7" },
  { id: "c4", top: "#34d399", bottom: "#059669", solid: "#10b981" },
  { id: "c5", top: "#2dd4bf", bottom: "#0d9488", solid: "#14b8a6" },
  { id: "c6", top: "#fbbf24", bottom: "#d97706", solid: "#f59e0b" },
];

function _wrapAxisLabel(label, maxChars = 12) {
  const words = String(label || "").split(/\s+/).filter(Boolean);
  if (!words.length) return [""];
  const lines = [];
  let cur = "";
  for (const w of words) {
    if (!cur) cur = w;
    else if ((cur + " " + w).length <= maxChars) cur += " " + w;
    else {
      lines.push(cur);
      cur = w;
    }
  }
  if (cur) lines.push(cur);
  if (lines.length > 2) {
    return [lines[0], `${lines[1].slice(0, maxChars - 1)}…`];
  }
  return lines.map((ln) => (ln.length > maxChars + 2 ? `${ln.slice(0, maxChars + 1)}…` : ln));
}

export function renderSkillsDemandChart(
  container,
  jobs,
  skillsCatalog = [],
  mode = "skills",
  onPick = null,
  chartType = "bar"
) {
  if (!container) return;
  const list = jobs || [];
  const totalJobs = list.length;
  if (!totalJobs) {
    container.innerHTML = `<p style="color:var(--text-muted);font-size:13px;">No active Job Listings to analyze yet.</p>`;
    return;
  }

  const counts = new Map();
  const catCounts = new Map();
  let jobsWithSkills = 0;

  for (const job of list) {
    const cat = (job.job_category || "Other").trim();
    catCounts.set(cat, (catCounts.get(cat) || 0) + 1);
    const jSkills = job.skills || [];
    if (jSkills.length > 0) jobsWithSkills += 1;
    for (const raw of jSkills) {
      const name = typeof raw === "string" ? raw.trim() : String(raw?.name || "").trim();
      if (!name) continue;
      counts.set(name, (counts.get(name) || 0) + 1);
    }
  }

  const useCategories = mode === "categories" || counts.size === 0;
  const sourceMap = useCategories ? catCounts : counts;
  const ranked = Array.from(sourceMap.entries())
    .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
    .slice(0, 7);

  const maxCount = ranked.length ? ranked[0][1] : 1;
  const topCategory = Array.from(catCounts.entries()).sort((a, b) => b[1] - a[1])[0]?.[0] || "General";

  let chartHtml = "";

  if (chartType === "donut") {
    const totalSlice = ranked.reduce((acc, [, c]) => acc + c, 0) || 1;
    const cx = 110;
    const cy = 110;
    const r = 78;
    const circ = 2 * Math.PI * r;
    let offset = 0;

    const arcsHtml = ranked
      .map(([name, count], idx) => {
        const pal = CHART_PALETTE[idx % CHART_PALETTE.length];
        const frac = count / totalSlice;
        const dash = Math.max(2, frac * circ - 3);
        const gap = Math.max(0, circ - dash);
        const sharePct = Math.round((count / totalJobs) * 100);
        const arc = `
          <circle
            class="donut-arc"
            cx="${cx}" cy="${cy}" r="${r}"
            fill="none"
            stroke="${pal.solid}"
            stroke-width="26"
            stroke-dasharray="${dash.toFixed(2)} ${gap.toFixed(2)}"
            stroke-dashoffset="${(-offset).toFixed(2)}"
            transform="rotate(-90 ${cx} ${cy})"
            data-demand-pick="${escapeHtml(name)}"
            data-hover-name="${escapeHtml(name)}"
            data-hover-val="${count}"
            data-hover-pct="${sharePct}"
          >
            <title>${escapeHtml(name)}: ${count} jobs (${sharePct}%)</title>
          </circle>
        `;
        offset += frac * circ;
        return arc;
      })
      .join("");

    const legendHtml = ranked
      .map(([name, count], idx) => {
        const pal = CHART_PALETTE[idx % CHART_PALETTE.length];
        const sharePct = Math.round((count / totalJobs) * 100);
        return `
          <button type="button" class="donut-legend-row" data-demand-pick="${escapeHtml(name)}" data-hover-name="${escapeHtml(name)}" data-hover-val="${count}" data-hover-pct="${sharePct}">
            <span class="donut-legend-left">
              <i class="donut-dot" style="background:${pal.solid}"></i>
              <span class="donut-legend-name">${escapeHtml(name)}</span>
            </span>
            <span class="donut-legend-right">
              <strong>${count}</strong>
              <span>${sharePct}%</span>
            </span>
          </button>
        `;
      })
      .join("");

    chartHtml = `
      <div class="donut-chart-layout">
        <div class="donut-svg-wrap">
          <svg viewBox="0 0 220 220" class="donut-svg" role="img" aria-label="Demand distribution donut chart">
            <circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="#eef2f7" stroke-width="26" />
            ${arcsHtml}
          </svg>
          <div class="donut-center" id="donut-center-readout">
            <strong>${totalSlice}</strong>
            <span>${useCategories ? "Jobs" : "Mentions"}</span>
          </div>
        </div>
        <div class="donut-legend-list">${legendHtml}</div>
      </div>
    `;
  } else {
    // Crisp full-width SVG Vertical Column Chart with smooth staggered grow animation
    const svgW = 680;
    const svgH = 216;
    const padL = 36;
    const padR = 14;
    const padT = 26;
    const padB = 46;
    const plotW = svgW - padL - padR;
    const plotH = svgH - padT - padB;
    const niceMax = Math.max(4, Math.ceil(maxCount / 5) * 5);
    const gridSteps = 4;

    const defsHtml = CHART_PALETTE.map(
      (p) => `
        <linearGradient id="grad-${p.id}" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stop-color="${p.top}" />
          <stop offset="100%" stop-color="${p.bottom}" />
        </linearGradient>
      `
    ).join("");

    const gridHtml = Array.from({ length: gridSteps + 1 }, (_, i) => {
      const val = Math.round((niceMax / gridSteps) * i);
      const y = padT + plotH - (val / niceMax) * plotH;
      return `
        <line x1="${padL}" y1="${y.toFixed(1)}" x2="${svgW - padR}" y2="${y.toFixed(1)}"
              stroke="${i === 0 ? "#cbd5e1" : "#e2e8f0"}" stroke-width="1" ${i === 0 ? "" : 'stroke-dasharray="4 4"'} />
        <text x="${padL - 8}" y="${(y + 3.5).toFixed(1)}" text-anchor="end" class="svg-axis-y">${val}</text>
      `;
    }).join("");

    const slotW = plotW / Math.max(1, ranked.length);
    const barW = Math.min(54, Math.max(26, slotW * 0.56));

    const barsHtml = ranked
      .map(([name, count], idx) => {
        const pal = CHART_PALETTE[idx % CHART_PALETTE.length];
        const barH = Math.max(6, (count / niceMax) * plotH);
        const x = padL + idx * slotW + (slotW - barW) / 2;
        const y = padT + plotH - barH;
        const cx = x + barW / 2;
        const sharePct = Math.round((count / totalJobs) * 100);
        const labelLines = _wrapAxisLabel(name, 12);
        const xLabelHtml = labelLines
          .map(
            (ln, li) =>
              `<text x="${cx.toFixed(1)}" y="${(padT + plotH + 17 + li * 13).toFixed(1)}" text-anchor="middle" class="svg-axis-x">${escapeHtml(ln)}</text>`
          )
          .join("");

        return `
          <g class="svg-bar-group" style="--bar-delay:${idx * 45}ms;" data-demand-pick="${escapeHtml(name)}" data-hover-name="${escapeHtml(name)}" data-hover-val="${count}" data-hover-pct="${sharePct}">
            <title>${escapeHtml(name)}: ${count} jobs (${sharePct}%) — click to filter</title>
            <rect x="${(x - 4).toFixed(1)}" y="${padT}" width="${(barW + 8).toFixed(1)}" height="${plotH}" rx="10" class="svg-bar-hover-bg" />
            <rect x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="${barW.toFixed(1)}" height="${barH.toFixed(1)}" rx="9" fill="url(#grad-${pal.id})" class="svg-bar-rect" style="transform-origin:${cx.toFixed(1)}px ${(padT + plotH).toFixed(1)}px;" />
            <text x="${cx.toFixed(1)}" y="${(y - 7).toFixed(1)}" text-anchor="middle" class="svg-bar-val">${count}</text>
            ${xLabelHtml}
          </g>
        `;
      })
      .join("");

    chartHtml = `
      <div class="svg-chart-stage">
        <div class="svg-chart-hint" id="demand-hover-hint">
          Hover a bar for details · Click any ${useCategories ? "category" : "skill"} to filter Job Listings
        </div>
        <svg viewBox="0 0 ${svgW} ${svgH}" class="demand-bar-svg" role="img" aria-label="Top in-demand ${useCategories ? "categories" : "skills"} column chart">
          <defs>${defsHtml}</defs>
          ${gridHtml}
          ${barsHtml}
        </svg>
      </div>
    `;
  }

  const footerHtml = `
    <div class="demand-footer">
      <div class="demand-foot-item">
        <span class="demand-foot-lbl">Analyzed</span>
        <strong>${totalJobs} live jobs</strong>
      </div>
      <div class="demand-foot-item">
        <span class="demand-foot-lbl">Tagged Skills</span>
        <strong>${counts.size} unique (${jobsWithSkills} jobs)</strong>
      </div>
      <div class="demand-foot-item">
        <span class="demand-foot-lbl">Leading Sector</span>
        <strong>${escapeHtml(topCategory)}</strong>
      </div>
    </div>
  `;

  container.innerHTML = `${chartHtml}${footerHtml}`;

  // Interactive hover readout
  const hintEl = container.querySelector("#demand-hover-hint");
  const donutCenter = container.querySelector("#donut-center-readout");
  const defaultDonutHtml = donutCenter ? donutCenter.innerHTML : "";

  container.querySelectorAll("[data-hover-name]").forEach((el) => {
    el.addEventListener("mouseenter", () => {
      const n = el.getAttribute("data-hover-name") || "";
      const v = el.getAttribute("data-hover-val") || "0";
      const p = el.getAttribute("data-hover-pct") || "0";
      if (hintEl) {
        hintEl.innerHTML = `<strong>${escapeHtml(n)}</strong> · ${escapeHtml(v)} jobs (${escapeHtml(p)}% of live listings)`;
      }
      if (donutCenter) {
        donutCenter.innerHTML = `<strong>${escapeHtml(v)}</strong><span>${escapeHtml(n.slice(0, 14))}</span>`;
      }
    });
    el.addEventListener("mouseleave", () => {
      if (hintEl) {
        hintEl.textContent = `Hover a bar for details · Click any ${useCategories ? "category" : "skill"} to filter Job Listings`;
      }
      if (donutCenter) {
        donutCenter.innerHTML = defaultDonutHtml;
      }
    });
  });

  if (typeof onPick === "function") {
    container.querySelectorAll("[data-demand-pick]").forEach((el) => {
      el.addEventListener("click", () => {
        const val = el.getAttribute("data-demand-pick") || "";
        if (val) onPick(val, useCategories ? "category" : "skill");
      });
    });
  }
}

export function renderLatestJobs(container, jobs) {
  if (!container) return;
  const top = (jobs || []).slice(0, 5);
  if (!top.length) {
    container.innerHTML = `<p style="color:var(--text-muted);font-size:13px;">No active Job Listings found.</p>`;
    return;
  }

  container.innerHTML = top
    .map((job, idx) => {
      const isNewest = idx === 0;
      const dateStr = job.scraped_at ? String(job.scraped_at).slice(0, 10) : "Recent";
      const loc = job.normalized_location || job.location || "Cambodia";
      const src = job.source || "Job Source";
      const company = job.company || "Cambodia Hiring Organization";
      const href = job.application_url || job.source_url || "#";
      const brand = _resolveSourceBrand(src);
      const tone = brand.tone;
      const realLogo = (job.company_logo_url || job.logo_url || "").trim() || brand.logoUrl;
      const fallbackAbbr = brand.abbr;
      const salary = _formatSalaryShort(job);

      const avatarHtml = realLogo
        ? `<div class="event-avatar event-logo-wrap tone-${tone}">
             <img src="${escapeHtml(realLogo)}" alt="${escapeHtml(src)}" class="event-logo-img" loading="lazy" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" />
             <span class="event-logo-fallback" style="display:none;">${escapeHtml(fallbackAbbr)}</span>
           </div>`
        : `<div class="event-avatar tone-${tone}" aria-hidden="true">${escapeHtml(fallbackAbbr)}</div>`;

      return `
        <a class="event-card ${isNewest ? "is-latest" : ""}" href="${escapeHtml(href)}" target="_blank" rel="noopener noreferrer">
          ${avatarHtml}
          <div class="event-body">
            <div class="event-top">
              <h3 class="event-title">${escapeHtml(job.title || "Untitled Job Listing")}</h3>
              ${isNewest ? `<span class="event-new-badge"><i class="event-new-dot"></i>Latest</span>` : ""}
            </div>
            <div class="event-subline">
              <span class="event-company-text">${escapeHtml(company)}</span>
              <span class="event-sep">·</span>
              <span>${escapeHtml(loc)}</span>
              <span class="event-sep">·</span>
              <span>${escapeHtml(dateStr)}</span>
            </div>
          </div>
          <div class="event-right">
            <span class="event-source-pill tone-${tone}">${escapeHtml(src)}</span>
            ${salary ? `<span class="event-salary">${escapeHtml(salary)}</span>` : `<span class="event-open-icon" aria-hidden="true">↗</span>`}
          </div>
        </a>
      `;
    })
    .join("");
}

const _lastHealthCounts = {};

function animateCount(el, target, key = "", duration = 480) {
  const end = Number(target || 0);
  if (!el || Number.isNaN(end)) return;
  const start = key && Object.prototype.hasOwnProperty.call(_lastHealthCounts, key)
    ? _lastHealthCounts[key]
    : 0;
  if (key) _lastHealthCounts[key] = end;
  if (start === end) {
    el.textContent = end.toLocaleString();
    return;
  }
  const startTime = performance.now();
  function step(now) {
    const progress = Math.min(1, (now - startTime) / duration);
    const eased = 1 - Math.pow(1 - progress, 3);
    const current = Math.round(start + (end - start) * eased);
    el.textContent = current.toLocaleString();
    if (progress < 1) requestAnimationFrame(step);
  }
  requestAnimationFrame(step);
}

export function renderPipelineHealth(container, stats, rawData, onNavigate = null) {
  if (!container) return;
  const counts = rawData?.counts_by_status || {};
  const processed = Number(counts.processed || 0);
  const duplicate = Number(counts.duplicate || 0);
  const pending = Number(counts.pending || 0);
  const rejected = Number(counts.rejected || 0);
  const totalRaw = processed + duplicate + pending + rejected;
  const activeSources = (stats?.active_sources || []).length;
  const totalJobs = Number(stats?.total_jobs || 0);
  const totalCandidates = Number(stats?.total_candidates || 0);
  const totalSkills = Number(stats?.total_skills || 0);

  const processedPct = totalRaw > 0 ? Math.round((processed / totalRaw) * 100) : 100;
  const duplicatePct = totalRaw > 0 ? Math.round((duplicate / totalRaw) * 100) : 0;
  const pendingPct = totalRaw > 0 ? Math.round((pending / totalRaw) * 100) : 0;
  const rejectedPct = totalRaw > 0 ? Math.max(0, 100 - processedPct - duplicatePct - pendingPct) : 0;

  const tiles = [
    {
      view: "jobs",
      icon: `<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="7" width="18" height="13" rx="2"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/></svg>`,
      tone: "blue",
      pillTone: "blue",
      value: totalJobs,
      label: "Job Listings",
      sub: "Live & indexed vacancies",
      pill: `${activeSources} active sources`,
      barPct: Math.min(100, Math.max(18, Math.round((activeSources / 10) * 100))),
    },
    {
      view: "raw",
      icon: `<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 17 12 22 22 17"/><polyline points="2 12 12 17 22 12"/></svg>`,
      tone: "amber",
      pillTone: pending > 0 ? "amber" : "green",
      value: totalRaw,
      label: "Raw Queue",
      sub: `${processed.toLocaleString()} processed · ${duplicate.toLocaleString()} dup`,
      pill: pending > 0 ? `${pending} pending` : "All caught up",
      barPct: totalRaw > 0 ? Math.max(12, processedPct) : 100,
    },
    {
      view: "users",
      icon: `<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>`,
      tone: "violet",
      pillTone: "violet",
      value: totalCandidates,
      label: "User Profiles",
      sub: "Registered job seekers",
      pill: "Candidate role",
      barPct: totalCandidates > 0 ? Math.min(100, Math.max(24, totalCandidates * 10)) : 12,
    },
    {
      view: "catalog",
      icon: `<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M20.59 13.41 13.42 20.58a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82z"/><line x1="7" y1="7" x2="7.01" y2="7"/></svg>`,
      tone: "green",
      pillTone: "green",
      value: totalSkills,
      label: "Normalized Skills",
      sub: "AI matching taxonomy",
      pill: "Tag catalog",
      barPct: totalSkills > 0 ? Math.min(100, Math.max(30, totalSkills)) : 15,
    },
  ];

  const tilesHtml = tiles
    .map(
      (t) => `
        <button type="button" class="health-tile tone-${t.tone}" data-health-view="${t.view}">
          <div class="health-tile-top">
            <div class="health-icon ${t.tone}">${t.icon}</div>
            <span class="health-pill tone-${t.pillTone}">${escapeHtml(t.pill)}</span>
          </div>
          <div class="health-tile-mid">
            <div class="health-value" data-count-target="${t.value}" data-count-key="${t.view}">${t.value.toLocaleString()}</div>
            <span class="health-arrow" aria-hidden="true">→</span>
          </div>
          <div class="health-tile-meta">
            <div class="health-label">${escapeHtml(t.label)}</div>
            <div class="health-sub">${escapeHtml(t.sub)}</div>
          </div>
          <div class="health-bar-track" aria-hidden="true">
            <div class="health-bar-fill ${t.tone}" style="width:${t.barPct}%"></div>
          </div>
        </button>
      `
    )
    .join("");

  const breakdownHtml = `
    <div class="health-breakdown">
      <div class="health-breakdown-head">
        <span class="health-breakdown-title">Stage 1–4 Ingestion Breakdown</span>
        <span class="health-breakdown-pct">${processedPct}% processed</span>
      </div>
      <div class="health-seg-bar" role="img" aria-label="Pipeline status breakdown">
        ${processed > 0 ? `<span class="seg seg-processed" style="width:${processedPct}%" title="Processed: ${processed}"></span>` : ""}
        ${duplicate > 0 ? `<span class="seg seg-duplicate" style="width:${duplicatePct}%" title="Duplicate: ${duplicate}"></span>` : ""}
        ${pending > 0 ? `<span class="seg seg-pending" style="width:${pendingPct}%" title="Pending: ${pending}"></span>` : ""}
        ${rejected > 0 ? `<span class="seg seg-rejected" style="width:${rejectedPct}%" title="Rejected: ${rejected}"></span>` : ""}
      </div>
      <div class="health-legend">
        <span><i class="dot processed"></i>Processed <b>${processed.toLocaleString()}</b></span>
        <span><i class="dot duplicate"></i>Duplicate <b>${duplicate.toLocaleString()}</b></span>
        <span><i class="dot pending"></i>Pending <b>${pending.toLocaleString()}</b></span>
        <span><i class="dot rejected"></i>Rejected <b>${rejected.toLocaleString()}</b></span>
      </div>
    </div>
  `;

  container.innerHTML = tilesHtml + breakdownHtml;

  container.querySelectorAll("[data-count-target]").forEach((el) => {
    animateCount(el, el.getAttribute("data-count-target"), el.getAttribute("data-count-key") || "");
  });

  if (typeof onNavigate === "function") {
    container.querySelectorAll("[data-health-view]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const target = btn.getAttribute("data-health-view");
        if (target) onNavigate(target);
      });
    });
  }
}

export function renderAiContextStats(stats, rawData) {
  const counts = rawData?.counts_by_status || {};
  const setVal = (id, val) => {
    const el = document.getElementById(id);
    if (el) el.textContent = Number(val || 0).toLocaleString();
  };
  setVal("ai-ctx-jobs", stats?.total_jobs || 0);
  setVal("ai-ctx-skills", stats?.total_skills || 0);
  setVal("ai-ctx-sources", (stats?.active_sources || []).length);
  setVal("ai-ctx-pending", counts.pending || 0);
}

function formatInlineMarkdown(safeText) {
  return safeText
    .replace(/`([^`]+)`/g, '<code class="chat-code">$1</code>')
    .replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>")
    .replace(
      /(https?:\/\/[^\s<]+)/g,
      '<a class="chat-link" href="$1" target="_blank" rel="noopener noreferrer">$1</a>'
    );
}

function formatChatMarkdown(rawText) {
  const lines = String(rawText || "").replace(/\r\n/g, "\n").split("\n");
  const out = [];
  let inUl = false;
  let inOl = false;

  const closeLists = () => {
    if (inUl) {
      out.push("</ul>");
      inUl = false;
    }
    if (inOl) {
      out.push("</ol>");
      inOl = false;
    }
  };

  for (const rawLine of lines) {
    const trimmed = rawLine.trim();
    if (!trimmed) {
      closeLists();
      continue;
    }

    const headingMatch = trimmed.match(/^#{1,4}\s+(.+)$/);
    if (headingMatch) {
      closeLists();
      const title = formatInlineMarkdown(escapeHtml(headingMatch[1].replace(/^\*\*|\*\*$/g, "")));
      out.push(`<h4 class="chat-h">${title}</h4>`);
      continue;
    }

    const ulMatch = trimmed.match(/^[-*•]\s+(.+)$/);
    if (ulMatch) {
      if (inOl) {
        out.push("</ol>");
        inOl = false;
      }
      if (!inUl) {
        out.push('<ul class="chat-list">');
        inUl = true;
      }
      out.push(`<li>${formatInlineMarkdown(escapeHtml(ulMatch[1]))}</li>`);
      continue;
    }

    const olMatch = trimmed.match(/^\d+\.\s+(.+)$/);
    if (olMatch) {
      if (inUl) {
        out.push("</ul>");
        inUl = false;
      }
      if (!inOl) {
        out.push('<ol class="chat-list ordered">');
        inOl = true;
      }
      out.push(`<li>${formatInlineMarkdown(escapeHtml(olMatch[1]))}</li>`);
      continue;
    }

    closeLists();
    out.push(`<p class="chat-p">${formatInlineMarkdown(escapeHtml(trimmed))}</p>`);
  }

  closeLists();
  return out.join("");
}

let _lastChatSignature = "";

function wireChatScrollControls(container) {
  if (!container || container.dataset.scrollWired === "1") return;
  container.dataset.scrollWired = "1";
  const scrollBtn = document.getElementById("ai-scroll-bottom-btn");

  const syncBtn = () => {
    if (!scrollBtn) return;
    const distFromBottom = container.scrollHeight - container.scrollTop - container.clientHeight;
    scrollBtn.classList.toggle("hidden", distFromBottom < 80);
  };

  container.addEventListener("scroll", syncBtn, { passive: true });
  scrollBtn?.addEventListener("click", () => {
    container.scrollTo({ top: container.scrollHeight, behavior: "smooth" });
  });
}

export function renderChatMessages(container, messages) {
  if (!container) return;
  wireChatScrollControls(container);

  const shell = document.getElementById("ai-assistant-card");
  if (shell) shell.classList.toggle("has-messages", messages.length > 0);
  const scrollBtn = document.getElementById("ai-scroll-bottom-btn");

  const sig = JSON.stringify(messages.map((m) => [m.role, m.thinking ? 1 : 0, m.text || "", m.meta || ""]));
  if (sig === _lastChatSignature) {
    return; // Skip DOM rebuild on silent background polls so user's scroll position stays untouched
  }
  _lastChatSignature = sig;

  if (!messages.length) {
    container.innerHTML = "";
    scrollBtn?.classList.add("hidden");
    return;
  }
  container.innerHTML = messages
    .map((m, idx) => {
      if (m.thinking) {
        return `
          <div class="chat-row ai">
            <span class="chat-ai-avatar robot-avatar" aria-hidden="true">${renderRobotSvg("thinking", { size: 30, showDots: false, gradId: `chatBotGrad_${idx}` })}</span>
            <div class="chat-bubble ai"><span class="typing-dots"><span></span><span></span><span></span></span></div>
          </div>
        `;
      }
      if (m.role === "user") {
        return `
          <div class="chat-row user">
            <div class="chat-bubble user">${escapeHtml(m.text)}</div>
          </div>
        `;
      }
      const metaLabel = m.meta ? `<span class="chat-model-chip">${escapeHtml(m.meta)}</span>` : "";
      return `
        <div class="chat-row ai">
          <span class="chat-ai-avatar robot-avatar" aria-hidden="true">${renderRobotSvg("happy", { size: 30, showDots: false, gradId: `chatBotGrad_${idx}` })}</span>
          <div class="chat-bubble ai formatted">
            <div class="chat-rich-body">${formatChatMarkdown(m.text)}</div>
            <div class="chat-bubble-foot">
              ${metaLabel}
              <button type="button" class="chat-copy-btn" data-copy-idx="${idx}" title="Copy response">Copy</button>
            </div>
          </div>
        </div>
      `;
    })
    .join("");

  container.querySelectorAll("[data-copy-idx]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const idx = Number(btn.getAttribute("data-copy-idx"));
      const msg = messages[idx];
      if (!msg?.text) return;
      try {
        await navigator.clipboard.writeText(msg.text);
        btn.textContent = "Copied ✓";
        setTimeout(() => (btn.textContent = "Copy"), 1600);
      } catch {
        btn.textContent = "Copy";
      }
    });
  });

  requestAnimationFrame(() => {
    container.scrollTo({ top: container.scrollHeight, behavior: "smooth" });
    scrollBtn?.classList.add("hidden");
  });
}
