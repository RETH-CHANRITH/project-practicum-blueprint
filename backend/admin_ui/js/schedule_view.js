/*
 * JobMatch Cambodia Admin Dashboard — Auto-Scraper & Schedule Scraping View (EP-35, EP-36)
 * Dedicated modular view with live countdown, cadence presets, source selection matrix,
 * Render Cloud cron status, and unified automated/manual run history.
 */

import { escapeHtml } from "./api.js";

const INTERVAL_PRESETS = [
  { label: "15m", mins: 15 },
  { label: "30m", mins: 30 },
  { label: "1h", mins: 60 },
  { label: "2h", mins: 120 },
  { label: "4h", mins: 240 },
  { label: "6h", mins: 360 },
  { label: "12h", mins: 720 },
  { label: "24h", mins: 1440 },
];

const SOURCE_LOGOS = {
  telegram: "assets/telegram.svg",
  bongthom: "https://www.google.com/s2/favicons?domain=bongthom.com&sz=128",
  camhr: "https://www.google.com/s2/favicons?domain=camhr.com&sz=128",
  jobnet: "https://www.google.com/s2/favicons?domain=jobnet.com.kh&sz=128",
  jobify: "https://www.google.com/s2/favicons?domain=jobify.works&sz=128",
  reliefweb: "https://www.google.com/s2/favicons?domain=reliefweb.int&sz=128",
  linkedin: "https://www.google.com/s2/favicons?domain=linkedin.com&sz=128",
  web: "https://www.google.com/s2/favicons?domain=google.com&sz=128",
};

const SOURCE_LABELS = {
  telegram: "Telegram",
  bongthom: "BongThom",
  camhr: "CamHR",
  jobnet: "JobNet Cambodia",
  jobify: "Jobify",
  reliefweb: "ReliefWeb",
  linkedin: "LinkedIn",
  web: "Custom Web",
  all: "All Sources",
};

function resolveSourceLogo(rawSrc) {
  const s = String(rawSrc || "").trim();
  const low = s.toLowerCase();
  if (SOURCE_LOGOS[low]) return SOURCE_LOGOS[low];
  if (low.startsWith("@") || low.includes("t.me/") || low.includes("telegram")) return "assets/telegram.svg";
  if (low.includes("bongthom")) return SOURCE_LOGOS.bongthom;
  if (low.includes("camhr")) return SOURCE_LOGOS.camhr;
  if (low.includes("jobnet")) return SOURCE_LOGOS.jobnet;
  if (low.includes("jobify")) return SOURCE_LOGOS.jobify;
  if (low.includes("reliefweb")) return SOURCE_LOGOS.reliefweb;
  if (low.includes("linkedin")) return SOURCE_LOGOS.linkedin;
  if (low.startsWith("http://") || low.startsWith("https://")) {
    try {
      const host = new URL(s).hostname.replace(/^www\./, "");
      if (host) return `https://www.google.com/s2/favicons?domain=${encodeURIComponent(host)}&sz=128`;
    } catch {
      // ignore invalid URL
    }
  }
  return "assets/favicon_circle.png";
}

function prettySourceName(rawSrc) {
  const s = String(rawSrc || "").trim();
  const low = s.toLowerCase();
  if (SOURCE_LABELS[low]) return SOURCE_LABELS[low];
  if (low.startsWith("http://") || low.startsWith("https://")) {
    try {
      return new URL(s).hostname.replace(/^www\./, "") || s;
    } catch {
      return s;
    }
  }
  return s || "All Sources";
}

function renderHistoryLogos(sources = []) {
  const list = Array.isArray(sources) && sources.length ? sources : ["all"];
  const shown = list.slice(0, 3);
  const logos = shown
    .map((src) => {
      const url = resolveSourceLogo(src);
      const abbr = prettySourceName(src).replace(/^@/, "").slice(0, 2).toUpperCase();
      return `<span class="sched-hist-logo"><img src="${escapeHtml(url)}" alt="${escapeHtml(prettySourceName(src))}" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" /><span class="sched-src-fb" style="display:none;">${escapeHtml(abbr)}</span></span>`;
    })
    .join("");
  const extra = list.length > 3 ? `<span class="sched-hist-more">+${list.length - 3}</span>` : "";
  return `<span class="sched-hist-logo-stack">${logos}${extra}</span>`;
}

let countdownIntervalId = null;

export function stopScheduleCountdown() {
  if (countdownIntervalId !== null) {
    clearInterval(countdownIntervalId);
    countdownIntervalId = null;
  }
}

function formatCronPreview(mins) {
  const m = Math.max(5, Math.min(1440, Number(mins) || 120));
  if (m < 60) return `*/${m} * * * *`;
  if (m === 60) return "0 * * * *";
  if (m === 1440) return "0 0 * * *";
  if (m % 60 === 0) return `0 */${m / 60} * * *`;
  return `*/${m} * * * *`;
}

function formatIntervalLabel(mins) {
  const m = Number(mins) || 120;
  if (m < 60) return `Every ${m} min`;
  if (m === 60) return "Every 1 hour";
  if (m === 1440) return "Daily (24h)";
  if (m % 60 === 0) return `Every ${m / 60} hours`;
  return `Every ${m} min`;
}

function formatShortTime(iso) {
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

function formatCountdown(nextIso) {
  if (!nextIso) return "Paused";
  const target = new Date(nextIso).getTime();
  if (Number.isNaN(target)) return "Scheduled";
  const diffSec = Math.max(0, Math.floor((target - Date.now()) / 1000));
  if (diffSec <= 0) return "Running soon…";
  const hrs = Math.floor(diffSec / 3600);
  const mins = Math.floor((diffSec % 3600) / 60);
  const secs = diffSec % 60;
  const pad = (n) => String(n).padStart(2, "0");
  return `${pad(hrs)}:${pad(mins)}:${pad(secs)}`;
}

export function renderScheduleView(
  container,
  scheduleData,
  { saving = false, runningNow = false, onSave, onToggleEnabled, onRunNow, onRemoveCustomSource } = {}
) {
  if (!container) return;
  stopScheduleCountdown();

  if (!scheduleData) {
    container.innerHTML = `
      <div class="card">
        <div class="skeleton-stack">
          <div class="skeleton-box" style="height:44px;width:45%;"></div>
          <div class="skeleton-grid-2">
            <div class="skeleton-box" style="height:105px;"></div>
            <div class="skeleton-box" style="height:105px;"></div>
          </div>
          <div class="skeleton-box" style="height:260px;"></div>
        </div>
      </div>
    `;
    return;
  }

  const enabled = Boolean(scheduleData.enabled);
  const status = String(scheduleData.status || (enabled ? "scheduled" : "paused"));
  const intervalMins = Number(scheduleData.interval_minutes || 120);
  const processNow = scheduleData.process_immediately !== false;
  const availableSources = Array.isArray(scheduleData.available_sources) ? scheduleData.available_sources : [];
  const selectedSet = new Set(scheduleData.selected_sources || []);
  const history = Array.isArray(scheduleData.run_history) ? scheduleData.run_history : [];

  const statusTone = status === "running" ? "duplicate" : enabled ? "active" : "standby";
  const statusText = status === "running" ? "● Running Now" : enabled ? "● Auto Active" : "Paused";
  const selectedPct = availableSources.length
    ? Math.round((selectedSet.size / availableSources.length) * 100)
    : 0;

  const presetButtonsHtml = INTERVAL_PRESETS.map(
    (p) => `
      <button type="button" class="sched-preset-btn ${intervalMins === p.mins ? "active" : ""}" data-sched-preset="${p.mins}">
        ${escapeHtml(p.label)}
      </button>
    `
  ).join("");

  const sourceCardsHtml = availableSources
    .map((src) => {
      const checked = selectedSet.has(src.key);
      const logo = src.logo_url || SOURCE_LOGOS[src.key] || "";
      const abbr = src.label.replace(/^@/, "").slice(0, 2).toUpperCase();
      const removeBtnHtml = src.is_custom
        ? `<span role="button" tabindex="0" class="sched-src-remove" data-remove-custom-source="${escapeHtml(src.key)}" data-remove-custom-label="${escapeHtml(src.label)}" title="Remove ${escapeHtml(src.label)} from schedule" aria-label="Remove ${escapeHtml(src.label)}">×</span>`
        : "";
      return `
        <button type="button" class="sched-src-card ${checked ? "selected" : ""}" data-sched-source="${escapeHtml(src.key)}" aria-pressed="${checked ? "true" : "false"}">
          <span class="sched-src-logo">
            ${
              logo
                ? `<img src="${escapeHtml(logo)}" alt="${escapeHtml(src.label)}" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" /><span class="sched-src-fb" style="display:none;">${escapeHtml(abbr)}</span>`
                : `<span class="sched-src-fb">${escapeHtml(abbr)}</span>`
            }
          </span>
          <span class="sched-src-info">
            <strong>${escapeHtml(src.label)}</strong>
            <small>${escapeHtml(src.category)} · ${Number(src.total_jobs || 0).toLocaleString()} live</small>
          </span>
          ${removeBtnHtml}
          <span class="sched-src-check" aria-hidden="true">
            <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3"><polyline points="20 6 9 17 4 12"/></svg>
          </span>
        </button>
      `;
    })
    .join("");

  const historyHtml = history.length
    ? history
        .map((item) => {
          const st = String(item.status || "success").toLowerCase();
          const badgeCls = st === "success" ? "active" : st === "partial" ? "pending" : "failed";
          const trigCls = item.trigger === "auto" ? "auto" : "manual";
          const srcList = Array.isArray(item.sources) && item.sources.length ? item.sources : ["all"];
          const srcLabel =
            srcList.length > 2
              ? `${srcList.length} sources`
              : srcList.map(prettySourceName).join(", ");
          return `
            <div class="sched-history-row">
              <div class="sched-history-top">
                <div class="sched-history-left">
                  ${renderHistoryLogos(srcList)}
                  <strong class="sched-history-src">${escapeHtml(srcLabel)}</strong>
                  <span class="sched-trig-pill ${trigCls}">${item.trigger === "auto" ? "Auto" : "Manual"}</span>
                </div>
                <span class="status-badge ${badgeCls}">${escapeHtml(st)}</span>
              </div>
              <p class="sched-history-msg">${escapeHtml(item.message || "Cycle completed.")}</p>
              <div class="sched-history-meta">
                <span>${escapeHtml(formatShortTime(item.finished_at || item.started_at))}</span>
                <span class="sched-history-chips">
                  <span class="sched-mini-chip green">+${Number(item.processed || 0)} new</span>
                  <span class="sched-mini-chip blue">${Number(item.duplicates || 0)} dup</span>
                  <span class="sched-mini-chip slate">${Number(item.rejected || 0)} rej</span>
                </span>
              </div>
            </div>
          `;
        })
        .join("")
    : `
      <div class="sched-empty-history">
        <div class="sched-empty-icon">
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><polyline points="12 7 12 12 15 14"/></svg>
        </div>
        <strong>No runs logged in this session yet</strong>
        <p>Enable the Auto-Scraper toggle or click <strong>Run Cycle Now</strong> to execute and log a live pipeline run.</p>
      </div>
    `;

  container.innerHTML = `
    <div class="schedule-page">
      <article class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title-xl">Auto Scraper &amp; Schedule</h2>
            <p style="margin:4px 0 0;font-size:13px;color:var(--text-secondary);">Configure automated multi-source ingestion cadence, active sources, and monitor live cycles</p>
          </div>
          <div class="sched-head-actions">
            <span class="status-badge ${statusTone}">${statusText}</span>
            <button type="button" id="sched-run-now-btn" class="btn-primary-pill solid" ${runningNow ? "disabled" : ""}>
              ${runningNow ? "Running Cycle…" : "▶ Run Cycle Now"}
            </button>
          </div>
        </div>

        <!-- 4 Executive KPI Cards (matching Job Listings & Raw Queue design) -->
        <div class="jobs-kpi-strip">
          <div class="kpi-mini">
            <div class="kpi-mini-top">
              <div class="kpi-mini-left">
                <span class="kpi-icon-dot blue">
                  <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M21 12a9 9 0 1 1-2.64-6.36"/><polyline points="21 3 21 9 15 9"/></svg>
                </span>
                <div>
                  <div class="kpi-mini-val" id="sched-kpi-cadence" style="font-size:19px;">${escapeHtml(formatIntervalLabel(intervalMins))}</div>
                  <div class="kpi-mini-label">Cron: <code id="sched-kpi-cron">${escapeHtml(scheduleData.cron_expression || formatCronPreview(intervalMins))}</code></div>
                </div>
              </div>
              <span class="kpi-pct-pill ${enabled ? "tone-green" : ""}">${enabled ? "Active" : "Paused"}</span>
            </div>
            <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${enabled ? "100%" : "24%"};background:${enabled ? "#10b981" : "#94a3b8"};"></div></div>
          </div>

          <div class="kpi-mini">
            <div class="kpi-mini-top">
              <div class="kpi-mini-left">
                <span class="kpi-icon-dot green">
                  <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><polyline points="12 7 12 12 15 14"/></svg>
                </span>
                <div>
                  <div class="kpi-mini-val tabular-nums" id="sched-countdown" style="font-size:19px;">${escapeHtml(enabled ? formatCountdown(scheduleData.next_run_at) : "Paused")}</div>
                  <div class="kpi-mini-label">${enabled && scheduleData.next_run_at ? escapeHtml(formatShortTime(scheduleData.next_run_at)) : "Turn on switch to start"}</div>
                </div>
              </div>
              <span class="kpi-pct-pill ${enabled ? "tone-green" : ""}">${enabled ? "Next Run" : "Standby"}</span>
            </div>
            <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${enabled ? "78%" : "0%"};background:#2563eb;"></div></div>
          </div>

          <div class="kpi-mini">
            <div class="kpi-mini-top">
              <div class="kpi-mini-left">
                <span class="kpi-icon-dot violet">
                  <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 2L2 7l10 5 10-5-10-5z"/><path d="M2 17l10 5 10-5"/><path d="M2 12l10 5 10-5"/></svg>
                </span>
                <div>
                  <div class="kpi-mini-val" style="font-size:19px;"><span id="sched-selected-count">${selectedSet.size}</span> / ${availableSources.length}</div>
                  <div class="kpi-mini-label">Active Sources Selected</div>
                </div>
              </div>
              <span class="kpi-pct-pill" id="sched-selected-pct">${selectedPct}%</span>
            </div>
            <div class="kpi-bar"><div class="kpi-bar-fill" id="sched-selected-bar" style="width:${selectedPct}%;background:#7c3aed;"></div></div>
          </div>

          <div class="kpi-mini">
            <div class="kpi-mini-top">
              <div class="kpi-mini-left">
                <span class="kpi-icon-dot amber">
                  <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg>
                </span>
                <div>
                  <div class="kpi-mini-val" style="font-size:19px;">${Number(scheduleData.total_runs || 0).toLocaleString()}</div>
                  <div class="kpi-mini-label">Last: ${escapeHtml(formatShortTime(scheduleData.last_run_at))}</div>
                </div>
              </div>
              <span class="kpi-pct-pill">Logged</span>
            </div>
            <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${scheduleData.total_runs ? "100%" : "18%"};background:#f59e0b;"></div></div>
          </div>
        </div>
      </article>

      <!-- 2-Column Interactive Workspace -->
      <div class="sched-workspace-grid">
        <!-- Left: Schedule Control & Source Matrix -->
        <section class="card sched-config-card">
          <div class="sched-master-bar">
            <div class="sched-master-copy">
              <h3>Automatic Pipeline Scheduler</h3>
              <p>Runs the shared 4-stage pipeline automatically on your chosen cadence without overlapping cycles.</p>
            </div>
            <label class="sched-switch" title="Enable or pause automatic scraping">
              <input type="checkbox" id="sched-master-toggle" ${enabled ? "checked" : ""} />
              <span class="sched-switch-track">
                <span class="sched-switch-thumb"></span>
              </span>
            </label>
          </div>

          <div class="sched-block">
            <div class="sched-block-head">
              <h4>Scrape Cadence</h4>
              <span class="sched-cron-pill" id="sched-cron-preview">${escapeHtml(formatCronPreview(intervalMins))}</span>
            </div>
            <div class="sched-preset-row">${presetButtonsHtml}</div>
            <div class="sched-custom-row">
              <label for="sched-custom-mins">Custom interval (minutes, 5–1440)</label>
              <input id="sched-custom-mins" type="number" min="5" max="1440" step="5" value="${intervalMins}" />
            </div>
          </div>

          <div class="sched-block">
            <div class="sched-block-head">
              <h4>Sources Included in Schedule</h4>
              <div class="sched-quick-links">
                <button type="button" id="sched-select-all" class="link-btn">Select All</button>
                <span>·</span>
                <button type="button" id="sched-select-core" class="link-btn">Core 6</button>
              </div>
            </div>
            <div class="sched-source-grid">${sourceCardsHtml}</div>
          </div>

          <div class="sched-etl-row">
            <div>
              <strong>Immediate Stage 2–4 ETL Normalization</strong>
              <p>Parse, classify, deduplicate, and publish to Job Listings right after staging raw posts.</p>
            </div>
            <label class="sched-switch compact">
              <input type="checkbox" id="sched-etl-toggle" ${processNow ? "checked" : ""} />
              <span class="sched-switch-track">
                <span class="sched-switch-thumb"></span>
              </span>
            </label>
          </div>

          <div class="sched-save-bar">
            <span class="sched-save-hint" id="sched-dirty-hint">All changes synced with server.</span>
            <button type="button" id="sched-save-btn" class="btn-primary-pill solid" ${saving ? "disabled" : ""}>
              ${saving ? "Saving…" : "Save Schedule"}
            </button>
          </div>
        </section>

        <!-- Right: Render Cloud Cron + Live Run History -->
        <aside class="sched-side-col">
          <section class="card sched-cloud-card">
            <div class="sched-cloud-head">
              <span class="sched-cloud-icon">
                <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z"/></svg>
              </span>
              <div>
                <h4>Render Cloud Cron Worker</h4>
                <small>24/7 independent background service</small>
              </div>
              <span class="status-badge active">24/7</span>
            </div>
            <dl class="detail-meta-list">
              <div><dt>Service</dt><dd>jobmatch-scraper</dd></div>
              <div><dt>Cloud Cron</dt><dd><code>${escapeHtml(scheduleData.render_cron_schedule || "0 */2 * * *")}</code></dd></div>
              <div><dt>Region</dt><dd>Singapore (SG)</dd></div>
              <div><dt>Command</dt><dd><code>python -m app.worker --once</code></dd></div>
            </dl>
          </section>

          <section class="card sched-history-card">
            <div class="sched-block-head" style="margin-bottom:12px;">
              <h4>Recent Execution Log</h4>
              <span class="desc-clean-pill">${history.length} runs</span>
            </div>
            <div class="sched-history-list">${historyHtml}</div>
          </section>
        </aside>
      </div>
    </div>
  `;

  // Live 1-second countdown ticker when Auto-Scraper is active
  if (enabled && scheduleData.next_run_at) {
    const cdEl = container.querySelector("#sched-countdown");
    countdownIntervalId = setInterval(() => {
      if (!cdEl || !document.body.contains(cdEl)) {
        stopScheduleCountdown();
        return;
      }
      cdEl.textContent = formatCountdown(scheduleData.next_run_at);
    }, 1000);
  }

  // Local draft state for smooth instant UI feedback before clicking Save
  let draftInterval = intervalMins;
  const draftSources = new Set(selectedSet);
  const customInput = container.querySelector("#sched-custom-mins");
  const cronPreview = container.querySelector("#sched-cron-preview");
  const dirtyHint = container.querySelector("#sched-dirty-hint");
  const selCountEl = container.querySelector("#sched-selected-count");
  const selPctEl = container.querySelector("#sched-selected-pct");
  const selBarEl = container.querySelector("#sched-selected-bar");

  const markDirty = () => {
    if (dirtyHint) {
      dirtyHint.textContent = "Unsaved changes — click Save Schedule to apply.";
      dirtyHint.classList.add("dirty");
    }
  };

  const syncSelectionIndicators = () => {
    const pct = availableSources.length ? Math.round((draftSources.size / availableSources.length) * 100) : 0;
    if (selCountEl) selCountEl.textContent = String(draftSources.size);
    if (selPctEl) selPctEl.textContent = `${pct}%`;
    if (selBarEl) selBarEl.style.width = `${pct}%`;
  };

  const kpiCadenceEl = container.querySelector("#sched-kpi-cadence");
  const kpiCronEl = container.querySelector("#sched-kpi-cron");

  const applyIntervalDraft = (val) => {
    const clamped = Math.max(5, Math.min(1440, Number(val) || 120));
    const cron = formatCronPreview(clamped);
    draftInterval = clamped;
    if (customInput) customInput.value = String(clamped);
    if (cronPreview) cronPreview.textContent = cron;
    if (kpiCadenceEl) kpiCadenceEl.textContent = formatIntervalLabel(clamped);
    if (kpiCronEl) kpiCronEl.textContent = cron;
    container.querySelectorAll("[data-sched-preset]").forEach((b) => {
      b.classList.toggle("active", Number(b.getAttribute("data-sched-preset")) === clamped);
    });
    markDirty();
  };

  container.querySelectorAll("[data-sched-preset]").forEach((btn) => {
    btn.addEventListener("click", () => applyIntervalDraft(btn.getAttribute("data-sched-preset")));
  });

  customInput?.addEventListener("input", () => {
    const v = Number(customInput.value);
    if (!Number.isNaN(v) && v >= 5 && v <= 1440) {
      draftInterval = v;
      if (cronPreview) cronPreview.textContent = formatCronPreview(v);
      container.querySelectorAll("[data-sched-preset]").forEach((b) => {
        b.classList.toggle("active", Number(b.getAttribute("data-sched-preset")) === v);
      });
      markDirty();
    }
  });

  container.querySelectorAll("[data-remove-custom-source]").forEach((btn) => {
    btn.addEventListener("click", (e) => {
      e.stopPropagation();
      const key = btn.getAttribute("data-remove-custom-source");
      const label = btn.getAttribute("data-remove-custom-label") || key;
      if (key) onRemoveCustomSource?.({ key, label });
    });
  });

  container.querySelectorAll("[data-sched-source]").forEach((card) => {
    card.addEventListener("click", (e) => {
      if (e.target.closest("[data-remove-custom-source]")) return;
      const key = card.getAttribute("data-sched-source");
      if (!key) return;
      if (draftSources.has(key)) {
        if (draftSources.size <= 1) return; // keep at least 1 source selected
        draftSources.delete(key);
        card.classList.remove("selected");
        card.setAttribute("aria-pressed", "false");
      } else {
        draftSources.add(key);
        card.classList.add("selected");
        card.setAttribute("aria-pressed", "true");
      }
      syncSelectionIndicators();
      markDirty();
    });
  });

  container.querySelector("#sched-select-all")?.addEventListener("click", () => {
    availableSources.forEach((s) => draftSources.add(s.key));
    container.querySelectorAll("[data-sched-source]").forEach((c) => {
      c.classList.add("selected");
      c.setAttribute("aria-pressed", "true");
    });
    syncSelectionIndicators();
    markDirty();
  });

  container.querySelector("#sched-select-core")?.addEventListener("click", () => {
    const core = new Set(["telegram", "bongthom", "camhr", "jobnet", "jobify", "reliefweb"]);
    draftSources.clear();
    availableSources.forEach((s) => {
      if (core.has(s.key)) draftSources.add(s.key);
    });
    container.querySelectorAll("[data-sched-source]").forEach((c) => {
      const active = draftSources.has(c.getAttribute("data-sched-source"));
      c.classList.toggle("selected", active);
      c.setAttribute("aria-pressed", active ? "true" : "false");
    });
    syncSelectionIndicators();
    markDirty();
  });

  container.querySelector("#sched-etl-toggle")?.addEventListener("change", () => markDirty());

  // Master toggle saves immediately for effortless instant activation/pause
  container.querySelector("#sched-master-toggle")?.addEventListener("change", (e) => {
    const nextEnabled = Boolean(e.target.checked);
    const etl = Boolean(container.querySelector("#sched-etl-toggle")?.checked);
    onToggleEnabled?.({
      enabled: nextEnabled,
      interval_minutes: draftInterval,
      selected_sources: Array.from(draftSources),
      process_immediately: etl,
    });
  });

  container.querySelector("#sched-save-btn")?.addEventListener("click", () => {
    const masterEnabled = Boolean(container.querySelector("#sched-master-toggle")?.checked);
    const etl = Boolean(container.querySelector("#sched-etl-toggle")?.checked);
    onSave?.({
      enabled: masterEnabled,
      interval_minutes: draftInterval,
      selected_sources: Array.from(draftSources),
      process_immediately: etl,
    });
  });

  container.querySelector("#sched-run-now-btn")?.addEventListener("click", () => {
    const etl = Boolean(container.querySelector("#sched-etl-toggle")?.checked);
    onRunNow?.({ sources: Array.from(draftSources), processImmediately: etl });
  });
}
