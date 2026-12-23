/*
 * JobMatch Cambodia Admin Dashboard — Universal "Search All" Omnisearch
 *
 * Searches across ALL live entities simultaneously:
 *   1. Pages & Views (quick navigation)
 *   2. Job Listings (Active, Hidden, and Trash — title, company, location, source, skills, #ID)
 *   3. User Profiles (name, email, phone, role, location, skills, #ID)
 *   4. Raw Queue Posts (title, platform, status, reason, URL, #ID)
 *   5. Job Sources & Scheduled Custom Sources (platform, @channel, URL)
 *   6. Normalized Skills (name, category)
 *   7. Companies (name, industry, location)
 */

import { escapeHtml } from "./api.js";

const PAGES = [
  { id: "dashboard", label: "Dashboard", sub: "Pipeline overview, KPIs, 12-day ingestion timeline", keywords: "home overview kpi chart timeline stats" },
  { id: "jobs", label: "Job Listings", sub: "Active, Hidden & Trash jobs with Edit / Undo Restore", keywords: "vacancies active hidden trash listings edit delete" },
  { id: "raw", label: "Raw Queue", sub: "Staged raw scraped posts, duplicates, rejected & failed", keywords: "staging etl pending duplicate rejected failed retry" },
  { id: "feed", label: "Scrape Feed", sub: "Chronological scraped jobs by Today, Yesterday & exact date/time", keywords: "scrape feed stream linkedin timeline today yesterday date time recent activity" },
  { id: "sources", label: "Job Sources", sub: "Registered scrapers, Telegram channels & plug-in status", keywords: "scrapers connectors telegram bongthom jobnet jobify camhr" },
  { id: "schedule", label: "Auto-Scraper Schedule", sub: "Cron interval, custom sources & recent execution log", keywords: "cron timer automatic scheduler interval log" },
  { id: "users", label: "User Profiles", sub: "Candidates & admins directory, role toggle & delete", keywords: "candidates accounts admins profiles members people" },
  { id: "catalog", label: "Skills & Companies Catalog", sub: "Normalized skill taxonomy & employer directory", keywords: "skills tags companies taxonomy employers" },
  { id: "ai", label: "AI Pipeline Assistant", sub: "Ask Gemini live analytics about jobs, skills & sources", keywords: "gemini chat assistant analytics bot" },
];

function highlightMatch(text, query) {
  const safe = escapeHtml(text || "");
  if (!query) return safe;
  const escapedQ = query.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return safe.replace(new RegExp(`(${escapedQ})`, "ig"), "<mark>$1</mark>");
}

export function initGlobalSearch({
  inputEl,
  clearBtnEl,
  dropdownEl,
  getState,
  onNavigateView,
  onOpenJobDetail,
  onFilterJobs,
  onFilterRawStatus,
  onOpenUserSearch,
}) {
  if (!inputEl || !dropdownEl) return { close: () => {}, clear: () => {} };

  let debounceTimer = null;
  let activeIndex = -1;
  let actionRegistry = [];

  function close() {
    dropdownEl.classList.add("hidden");
    activeIndex = -1;
  }

  function clear() {
    inputEl.value = "";
    if (clearBtnEl) clearBtnEl.classList.add("hidden");
    close();
  }

  function setHighlight(nextIdx) {
    const items = dropdownEl.querySelectorAll(".search-dd-item[data-dd-idx]");
    if (!items.length) {
      activeIndex = -1;
      return;
    }
    activeIndex = ((nextIdx % items.length) + items.length) % items.length;
    items.forEach((el, idx) => {
      const isCurrent = idx === activeIndex;
      el.classList.toggle("is-active", isCurrent);
      el.setAttribute("aria-selected", isCurrent ? "true" : "false");
      if (isCurrent) {
        el.scrollIntoView({ block: "nearest" });
      }
    });
  }

  function runAction(idx) {
    const fn = actionRegistry[idx];
    if (typeof fn === "function") {
      close();
      fn();
      return true;
    }
    return false;
  }

  function registerAction(fn) {
    const idx = actionRegistry.length;
    actionRegistry.push(fn);
    return idx;
  }

  function renderQuickPalette() {
    const st = getState();
    const allJobs = (st.adminJobsData?.jobs?.length ? st.adminJobsData.jobs : st.jobs) || [];
    const rawTotal = st.rawData?.items?.length || 0;
    const usersTotal = st.userData?.items?.length || 0;
    const skillsTotal = st.skills?.length || 0;
    const sourcesTotal = st.sources?.length || 0;

    actionRegistry = [];
    activeIndex = -1;

    const chipsHtml = PAGES.map((p) => {
      const idx = registerAction(() => onNavigateView(p.id));
      return `<button type="button" class="search-dd-chip" data-dd-idx="${idx}">${escapeHtml(p.label)}</button>`;
    }).join("");

    dropdownEl.innerHTML = `
      <div class="search-dd-header">
        <span><strong>Search Everything</strong> · ${allJobs.length} jobs · ${usersTotal} users · ${rawTotal} raw · ${skillsTotal} skills · ${sourcesTotal} sources</span>
        <span>↑↓ · ↵</span>
      </div>
      <div class="search-dd-group-title">Quick Jump to Page</div>
      <div class="search-dd-chips">${chipsHtml}</div>
      <div class="search-dd-hint">Tip: Type a job title, <code>#ID</code>, company, email, phone, Telegram <code>@channel</code>, skill, or status (e.g. <code>failed</code>, <code>trash</code>).</div>
    `;
    dropdownEl.classList.remove("hidden");
    bindClicks();
  }

  function renderResults(rawQuery) {
    const q = (rawQuery || "").trim();
    if (!q) {
      renderQuickPalette();
      return;
    }

    const st = getState();
    const needle = q.toLowerCase();
    const numericNeedle = needle.startsWith("#") ? needle.slice(1) : needle;
    const isIdQuery = /^\d+$/.test(numericNeedle);

    const allJobs = (st.adminJobsData?.jobs?.length ? st.adminJobsData.jobs : st.jobs) || [];
    const rawItems = st.rawData?.items || [];
    const users = st.userData?.items || [];
    const sources = st.sources || [];
    const schedSources = st.scheduleData?.available_sources || [];
    const skills = st.skills || [];
    const companies = st.companies || [];

    // 1. Pages
    const matchedPages = PAGES.filter(
      (p) =>
        p.label.toLowerCase().includes(needle) ||
        p.sub.toLowerCase().includes(needle) ||
        p.keywords.includes(needle)
    ).slice(0, 4);

    // 2. Jobs (Active + Hidden + Trash)
    const matchedJobs = allJobs.filter((j) => {
      if (isIdQuery && String(j.id) === numericNeedle) return true;
      const skillNames = (j.skills || [])
        .map((s) => (typeof s === "string" ? s : s?.name || ""))
        .join(" ")
        .toLowerCase();
      const lifecycle =
        j.status === "expired" && j.is_active === false
          ? "trash expired"
          : j.is_active === false || j.status === "closed"
          ? "hidden closed"
          : "active";
      return (
        String(j.id || "").includes(numericNeedle) ||
        String(j.title || "").toLowerCase().includes(needle) ||
        String(j.company || "").toLowerCase().includes(needle) ||
        String(j.job_category || "").toLowerCase().includes(needle) ||
        String(j.normalized_location || j.location || "").toLowerCase().includes(needle) ||
        String(j.source || "").toLowerCase().includes(needle) ||
        lifecycle.includes(needle) ||
        skillNames.includes(needle)
      );
    });

    // 3. Users (Candidates + Admins)
    const matchedUsers = users.filter((u) => {
      if (isIdQuery && String(u.id) === numericNeedle) return true;
      const uSkills = (u.skills || []).join(" ").toLowerCase();
      return (
        String(u.full_name || "").toLowerCase().includes(needle) ||
        String(u.email || "").toLowerCase().includes(needle) ||
        String(u.phone_number || "").toLowerCase().includes(needle) ||
        String(u.role || "").toLowerCase().includes(needle) ||
        String(u.preferred_role || "").toLowerCase().includes(needle) ||
        String(u.preferred_location || "").toLowerCase().includes(needle) ||
        uSkills.includes(needle)
      );
    });

    // 4. Raw Queue Posts
    const matchedRaw = rawItems.filter((r) => {
      if (isIdQuery && (String(r.id) === numericNeedle || String(r.processed_job_id || "") === numericNeedle)) {
        return true;
      }
      return (
        String(r.raw_title || "").toLowerCase().includes(needle) ||
        String(r.source_platform || "").toLowerCase().includes(needle) ||
        String(r.processing_status || "").toLowerCase().includes(needle) ||
        String(r.rejection_reason || "").toLowerCase().includes(needle) ||
        String(r.source_url || "").toLowerCase().includes(needle)
      );
    });

    // 5. Job Sources + Scheduled Sources (deduped by key/name)
    const seenSourceKeys = new Set();
    const combinedSources = [];
    for (const s of sources) {
      const k = String(s.code || s.name || "").toLowerCase();
      if (!k || seenSourceKeys.has(k)) continue;
      seenSourceKeys.add(k);
      combinedSources.push({
        label: s.name || s.code,
        sub: `${s.platform_type || "web"} · ${s.active_job_count ?? s.job_count ?? 0} jobs`,
        badge: s.is_active === false ? "Paused" : "Source",
        targetView: "sources",
        haystack: `${s.name || ""} ${s.code || ""} ${s.platform_type || ""} ${s.base_url || ""}`.toLowerCase(),
      });
    }
    for (const sc of schedSources) {
      const k = String(sc.key || sc.label || "").toLowerCase();
      if (!k || seenSourceKeys.has(k)) continue;
      seenSourceKeys.add(k);
      combinedSources.push({
        label: sc.label || sc.key,
        sub: sc.is_custom ? `Custom scheduled source (${sc.key})` : `Scheduled source (${sc.platform || "web"})`,
        badge: sc.is_custom ? "Custom" : "Schedule",
        targetView: "schedule",
        haystack: `${sc.label || ""} ${sc.key || ""} ${sc.platform || ""}`.toLowerCase(),
      });
    }
    const matchedSources = combinedSources.filter((s) => s.haystack.includes(needle)).slice(0, 5);

    // 6. Skills
    const matchedSkills = skills
      .filter(
        (s) =>
          String(s?.name || "").toLowerCase().includes(needle) ||
          String(s?.category || "").toLowerCase().includes(needle)
      )
      .slice(0, 8);

    // 7. Companies
    const matchedCompanies = companies
      .filter(
        (c) =>
          String(c?.name || "").toLowerCase().includes(needle) ||
          String(c?.industry || "").toLowerCase().includes(needle) ||
          String(c?.location || "").toLowerCase().includes(needle)
      )
      .slice(0, 6);

    const totalHits =
      matchedPages.length +
      matchedJobs.length +
      matchedUsers.length +
      matchedRaw.length +
      matchedSources.length +
      matchedSkills.length +
      matchedCompanies.length;

    actionRegistry = [];
    activeIndex = -1;

    if (totalHits === 0) {
      dropdownEl.innerHTML = `<div class="search-dd-empty">No matching jobs, users, raw posts, sources, skills, or companies for "<strong>${escapeHtml(q)}</strong>"</div>`;
      dropdownEl.classList.remove("hidden");
      return;
    }

    const sectionCount = [
      matchedPages.length,
      matchedJobs.length,
      matchedUsers.length,
      matchedRaw.length,
      matchedSources.length,
      matchedSkills.length,
      matchedCompanies.length,
    ].filter(Boolean).length;

    let html = `
      <div class="search-dd-header">
        <span><strong>${totalHits}</strong> match${totalHits === 1 ? "" : "es"} across <strong>${sectionCount}</strong> section${sectionCount === 1 ? "" : "s"}</span>
        <span>↑↓ Navigate · ↵ Open</span>
      </div>
    `;

    // Section 1: Jobs
    if (matchedJobs.length) {
      html += `<div class="search-dd-group-title">Job Listings (${matchedJobs.length})</div>`;
      html += matchedJobs
        .slice(0, 5)
        .map((j) => {
          const idx = registerAction(() => onOpenJobDetail(j));
          const isTrash = j.status === "expired" && j.is_active === false;
          const isHidden = !isTrash && (j.is_active === false || j.status === "closed");
          const stateTag = isTrash ? " · Trash" : isHidden ? " · Hidden" : "";
          return `
            <button type="button" class="search-dd-item" data-dd-idx="${idx}">
              <span class="search-dd-main">
                <span class="search-dd-title">${highlightMatch(j.title || "Untitled Job", q)} <span class="search-dd-id">#${j.id}</span></span>
                <span class="search-dd-sub">${highlightMatch(j.company || "Cambodia Hiring Org", q)} · ${highlightMatch(j.normalized_location || j.location || "Cambodia", q)}${stateTag}</span>
              </span>
              <span class="search-dd-pill">${escapeHtml(j.source || "Job")}</span>
            </button>
          `;
        })
        .join("");
    }

    // Section 2: Users
    if (matchedUsers.length) {
      html += `<div class="search-dd-group-title">User Profiles (${matchedUsers.length})</div>`;
      html += matchedUsers
        .slice(0, 4)
        .map((u) => {
          const idx = registerAction(() => onOpenUserSearch(u.full_name || u.email || q));
          const label = u.full_name || u.email || u.phone_number || `User #${u.id}`;
          const contact = [u.email, u.phone_number, u.preferred_location].filter(Boolean).join(" · ");
          return `
            <button type="button" class="search-dd-item" data-dd-idx="${idx}">
              <span class="search-dd-main">
                <span class="search-dd-title">${highlightMatch(label, q)} <span class="search-dd-id">#${u.id}</span></span>
                <span class="search-dd-sub">${highlightMatch(contact || "Registered account", q)}</span>
              </span>
              <span class="search-dd-pill ${u.role === "admin" ? "pill-admin" : "pill-user"}">${escapeHtml(u.role === "admin" ? "Admin" : "Candidate")}</span>
            </button>
          `;
        })
        .join("");
    }

    // Section 3: Raw Queue
    if (matchedRaw.length) {
      html += `<div class="search-dd-group-title">Raw Queue (${matchedRaw.length})</div>`;
      html += matchedRaw
        .slice(0, 4)
        .map((r) => {
          const idx = registerAction(() => onFilterRawStatus(r.processing_status || ""));
          const stLabel = r.processing_status || "pending";
          return `
            <button type="button" class="search-dd-item" data-dd-idx="${idx}">
              <span class="search-dd-main">
                <span class="search-dd-title">${highlightMatch(r.raw_title || `Raw Post #${r.id}`, q)} <span class="search-dd-id">#${r.id}</span></span>
                <span class="search-dd-sub">${highlightMatch(r.source_platform || "source", q)}${r.rejection_reason ? ` · ${highlightMatch(r.rejection_reason, q)}` : ""}</span>
              </span>
              <span class="search-dd-pill pill-raw-${escapeHtml(stLabel)}">${escapeHtml(stLabel)}</span>
            </button>
          `;
        })
        .join("");
    }

    // Section 4: Sources & Schedule
    if (matchedSources.length) {
      html += `<div class="search-dd-group-title">Sources & Schedule (${matchedSources.length})</div>`;
      html += matchedSources
        .map((s) => {
          const idx = registerAction(() => onNavigateView(s.targetView));
          return `
            <button type="button" class="search-dd-item" data-dd-idx="${idx}">
              <span class="search-dd-main">
                <span class="search-dd-title">${highlightMatch(s.label, q)}</span>
                <span class="search-dd-sub">${highlightMatch(s.sub, q)}</span>
              </span>
              <span class="search-dd-pill">${escapeHtml(s.badge)}</span>
            </button>
          `;
        })
        .join("");
    }

    // Section 5: Skills
    if (matchedSkills.length) {
      html += `<div class="search-dd-group-title">Normalized Skills (${matchedSkills.length})</div><div class="search-dd-chips">`;
      html += matchedSkills
        .map((s) => {
          const idx = registerAction(() => onFilterJobs(s.name));
          return `<button type="button" class="search-dd-chip" data-dd-idx="${idx}">${highlightMatch(s.name, q)}</button>`;
        })
        .join("");
      html += `</div>`;
    }

    // Section 6: Companies
    if (matchedCompanies.length) {
      html += `<div class="search-dd-group-title">Companies (${matchedCompanies.length})</div><div class="search-dd-chips">`;
      html += matchedCompanies
        .map((c) => {
          const idx = registerAction(() => onFilterJobs(c.name));
          return `<button type="button" class="search-dd-chip" data-dd-idx="${idx}">${highlightMatch(c.name, q)}</button>`;
        })
        .join("");
      html += `</div>`;
    }

    // Section 7: Pages
    if (matchedPages.length) {
      html += `<div class="search-dd-group-title">Pages</div>`;
      html += matchedPages
        .map((p) => {
          const idx = registerAction(() => onNavigateView(p.id));
          return `
            <button type="button" class="search-dd-item" data-dd-idx="${idx}">
              <span class="search-dd-main">
                <span class="search-dd-title">${highlightMatch(p.label, q)}</span>
                <span class="search-dd-sub">${highlightMatch(p.sub, q)}</span>
              </span>
              <span class="search-dd-pill">Page →</span>
            </button>
          `;
        })
        .join("");
    }

    if (matchedJobs.length > 0) {
      const idx = registerAction(() => onFilterJobs(q));
      html += `<button type="button" class="search-dd-footer" data-dd-idx="${idx}">View all ${matchedJobs.length} matching jobs in Job Listings →</button>`;
    }

    dropdownEl.innerHTML = html;
    dropdownEl.classList.remove("hidden");
    bindClicks();
  }

  function bindClicks() {
    dropdownEl.querySelectorAll("[data-dd-idx]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const idx = Number(btn.getAttribute("data-dd-idx"));
        runAction(idx);
      });
    });
  }

  inputEl.addEventListener("input", (e) => {
    const val = e.target.value;
    if (clearBtnEl) clearBtnEl.classList.toggle("hidden", !val.trim());
    clearTimeout(debounceTimer);
    debounceTimer = setTimeout(() => {
      renderResults(val);
    }, 90);
  });

  inputEl.addEventListener("focus", () => {
    renderResults(inputEl.value);
  });

  inputEl.addEventListener("keydown", (e) => {
    const isOpen = !dropdownEl.classList.contains("hidden");
    if (e.key === "ArrowDown") {
      e.preventDefault();
      if (!isOpen) renderResults(inputEl.value);
      setHighlight(activeIndex + 1);
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      if (isOpen) setHighlight(activeIndex - 1);
    } else if (e.key === "Enter") {
      e.preventDefault();
      if (isOpen && activeIndex >= 0) {
        const highlighted = dropdownEl.querySelector(".search-dd-item.is-active");
        if (highlighted) {
          runAction(Number(highlighted.getAttribute("data-dd-idx")));
          return;
        }
      }
      const val = inputEl.value.trim();
      close();
      if (val) onFilterJobs(val);
    } else if (e.key === "Escape") {
      if (isOpen) {
        close();
      } else if (inputEl.value) {
        clear();
        onFilterJobs("");
      }
    }
  });

  if (clearBtnEl) {
    clearBtnEl.addEventListener("click", () => {
      clear();
      onFilterJobs("");
      inputEl.focus();
    });
  }

  return { close, clear };
}
