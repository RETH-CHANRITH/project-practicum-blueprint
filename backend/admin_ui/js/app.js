/*
 * JobMatch Cambodia Admin Dashboard — Main Application Controller
 */

import {
  createAdminSkill,
  deleteAdminSkill,
  deleteAdminUser,
  deleteJob,
  editJobListing,
  escapeHtml,
  getAdminJobDetail,
  getAdminJobs,
  getAdminStats,
  getAdminUsers,
  getApiBase,
  getCompanies,
  getJobDetail,
  getJobs,
  getMe,
  getRawJobs,
  getScraperSchedule,
  getSkills,
  getSources,
  getToken,
  login,
  processPendingRaw,
  removeCustomScheduleSource,
  retryRawJob,
  retryRawJobsBatch,
  sendChat,
  setApiBase,
  setToken,
  toggleJobStatus,
  triggerScrape,
  updateScraperSchedule,
  updateUserRole,
} from "./api.js";
import { renderCatalogView, renderUsersView } from "./admin_views.js";
import { createAiRobotController } from "./ai_robot.js";
import { openConfirmModal } from "./confirm_modal.js";
import { openDatasetImportModal } from "./dataset_import_modal.js";
import { initGlobalSearch } from "./global_search.js";
import { renderJobDetailView } from "./job_detail_view.js";
import { openJobEditModal } from "./job_edit_modal.js";
import { createAdminRealtimeClient } from "./realtime.js";
import { renderScheduleView, stopScheduleCountdown } from "./schedule_view.js";
import { renderScrapeFeedView } from "./scrape_feed_view.js";
import { initThemeController } from "./theme.js";
import { renderSourceStack, renderTimeline } from "./timeline.js";
import { renderJobsView, renderRawQueueView, renderSourcesView } from "./views.js";
import { renderAiContextStats, renderChatMessages, renderPipelineHealth, renderSkillsDemandChart } from "./widgets.js";

const AUTO_REFRESH_INTERVAL_MS = 6000;
const LIVE_SAFETY_SYNC_MS = 10000;

const state = {
  view: "dashboard",
  user: null,
  isLoading: false,
  pendingRealtimeReload: false,
  lastLoadedAt: 0,
  lastLocalMutationAt: 0,
  realtimeStatus: "disconnected",
  lastDataSignature: "",
  timelineShowAll: false,
  sourcesStatusFilter: "all",
  demandChartMode: "skills",
  demandChartType: "bar",
  stats: null,
  jobs: [],
  adminJobsData: { active_count: 0, hidden_count: 0, trash_count: 0, jobs: [] },
  sources: [],
  scheduleData: null,
  scheduleSaving: false,
  scheduleRunningNow: false,
  rawData: { counts_by_status: {}, items: [] },
  rawStatusFilter: "",
  rawPage: 1,
  rawSwipeDir: "",
  selectedRawIds: new Set(),
  rawBatchRetrying: false,
  feedFilter: {
    dateRange: "all",
    exactDate: "",
    source: "",
    search: "",
    sort: "desc",
    limit: 60,
    collapsedDays: new Set(),
  },
  jobFilter: { search: "", source: "", lifecycle: "active", page: 1 },
  selectedJob: null,
  selectedJobLoading: false,
  jobsSwipeDir: "",
  userData: { total: 0, candidates: 0, admins: 0, items: [] },
  userRoleFilter: "",
  skills: [],
  companies: [],
  catalogTab: "skills",
  catalogCompanyState: { search: "", page: 1, swipeDir: "" },
  chatHistory: [],
  chatDisplay: [],
};

function setTopLoader(active) {
  const bar = document.getElementById("top-load-bar");
  if (!bar) return;
  if (active) {
    bar.classList.remove("done");
    void bar.offsetWidth;
    bar.classList.add("loading");
  } else {
    bar.classList.remove("loading");
    bar.classList.add("done");
    setTimeout(() => bar.classList.remove("done"), 450);
  }
}

function renderDashboardSkeletons() {
  const tl = document.getElementById("timeline-body");
  if (tl && !state.stats) {
    tl.innerHTML = `<div class="skeleton-stack">
      <div class="skeleton-box" style="height:42px;"></div>
      <div class="skeleton-box" style="height:42px;"></div>
      <div class="skeleton-box" style="height:42px;"></div>
      <div class="skeleton-box" style="height:42px;"></div>
    </div>`;
  }
  const demand = document.getElementById("latest-jobs-body");
  if (demand && !state.stats) {
    demand.innerHTML = `<div class="skeleton-stack">
      <div class="skeleton-box" style="height:220px;"></div>
      <div class="skeleton-box" style="height:48px;"></div>
    </div>`;
  }
  const health = document.getElementById("health-body");
  if (health && !state.stats) {
    health.innerHTML = `<div class="skeleton-grid-2" style="grid-column:1/-1;">
      <div class="skeleton-box" style="height:118px;"></div>
      <div class="skeleton-box" style="height:118px;"></div>
      <div class="skeleton-box" style="height:118px;"></div>
      <div class="skeleton-box" style="height:118px;"></div>
    </div>`;
  }
}

function showToast(message, kind = "info", { actionLabel = "", onAction = null, durationMs = 3600 } = {}) {
  const stack = document.getElementById("toast-stack");
  if (!stack) return;
  while (stack.children.length >= 2) {
    stack.firstElementChild.remove();
  }
  const el = document.createElement("div");
  el.className = `toast ${kind}`;
  const msgSpan = document.createElement("span");
  msgSpan.textContent = message;
  el.appendChild(msgSpan);

  let timer = null;
  if (actionLabel && typeof onAction === "function") {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "toast-undo-btn";
    btn.textContent = actionLabel;
    btn.addEventListener("click", async () => {
      if (timer) clearTimeout(timer);
      btn.disabled = true;
      btn.textContent = "Undoing…";
      try {
        await onAction();
      } finally {
        el.remove();
      }
    });
    el.appendChild(btn);
  }

  stack.appendChild(el);
  timer = setTimeout(() => el.remove(), actionLabel ? Math.max(durationMs, 7500) : durationMs);
}

const RENDER_API_URL = "https://jobmatchcambodia.app";

function syncEnvButtons(activeUrl) {
  document.querySelectorAll("[data-env-url]").forEach((btn) => {
    btn.classList.toggle("active", btn.getAttribute("data-env-url") === activeUrl);
  });
}

function showLoginOverlay(errorMsg = "") {
  const overlay = document.getElementById("login-overlay");
  const errEl = document.getElementById("login-error");
  const baseInput = document.getElementById("api-base-input");
  const currentBase = getApiBase();
  const preferredBase =
    window.location.hostname === "localhost" || window.location.hostname === "127.0.0.1"
      ? (localStorage.getItem("jobmatch_admin_api_base") || RENDER_API_URL)
      : currentBase;
  if (baseInput) baseInput.value = preferredBase;
  syncEnvButtons(preferredBase);
  overlay.classList.remove("hidden");
  if (errorMsg) {
    errEl.textContent = errorMsg;
    errEl.classList.remove("hidden");
  } else {
    errEl.classList.add("hidden");
  }
}

function hideLoginOverlay() {
  document.getElementById("login-overlay").classList.add("hidden");
}

const VIEW_ORDER = ["dashboard", "jobs", "raw", "feed", "sources", "schedule", "users", "catalog", "ai"];

function setActiveView(viewName) {
  if (state.view === "schedule" && viewName !== "schedule") {
    stopScheduleCountdown();
  }
  const prevIdx = VIEW_ORDER.indexOf(state.view);
  const nextIdx = VIEW_ORDER.indexOf(viewName);
  const dirClass = prevIdx !== -1 && nextIdx !== -1 && prevIdx !== nextIdx
    ? (nextIdx > prevIdx ? "swipe-next" : "swipe-prev")
    : "";

  state.view = viewName;
  if (viewName === "feed") {
    state.feedFilter = { ...state.feedFilter, animate: true };
  }
  state.selectedJob = null;
  state.selectedJobLoading = false;
  document.querySelectorAll("[data-view]").forEach((el) => {
    const isTarget = el.getAttribute("data-view") === viewName;
    if (el.classList.contains("nav-pill") || el.classList.contains("rail-btn")) {
      el.classList.toggle("active", isTarget);
    }
  });
  VIEW_ORDER.forEach((name) => {
    const sec = document.getElementById(`view-${name}`);
    if (!sec) return;
    sec.classList.remove("swipe-next", "swipe-prev");
    const isHidden = name !== viewName;
    sec.classList.toggle("hidden", isHidden);
    if (!isHidden && dirClass) {
      void sec.offsetWidth;
      sec.classList.add(dirClass);
    }
  });
  renderCurrentView();
  if (window.scrollY > 12) {
    window.scrollTo({ top: 0, behavior: "smooth" });
  }
  if (viewName === "ai") {
    const aiInput = document.getElementById("ai-chat-input");
    if (aiInput) aiInput.focus();
  }
  // Auto-refresh fresh data whenever switching to any page
  if (state.user && getToken()) {
    loadAllData({ silent: true });
  }
}

function renderTimelineCardOnly() {
  renderTimeline(
    document.getElementById("timeline-body"),
    state.jobs,
    state.rawData?.items || [],
    state.stats,
    state.sources,
    { showAll: state.timelineShowAll }
  );
  const toggleAllBtn = document.getElementById("timeline-toggle-all-btn");
  if (toggleAllBtn) {
    toggleAllBtn.textContent = state.timelineShowAll ? "Active Only" : "Show All Sources";
    toggleAllBtn.classList.toggle("active", state.timelineShowAll);
  }
  document.querySelectorAll("[data-timeline-source]").forEach((pill) => {
    pill.addEventListener("click", () => {
      const label = pill.getAttribute("data-timeline-source") || "";
      const needle = label.toLowerCase();
      state.jobFilter.source =
        needle === "telegram"
          ? "Telegram"
          : (state.stats?.active_sources || []).find((s) => String(s).toLowerCase().includes(needle)) || "";
      state.jobFilter.page = 1;
      setActiveView("jobs");
    });
  });
}

function renderDemandCardOnly() {
  renderSkillsDemandChart(
    document.getElementById("latest-jobs-body"),
    state.jobs,
    state.skills,
    state.demandChartMode,
    (picked) => {
      state.jobFilter.search = picked;
      state.jobFilter.source = "";
      state.jobFilter.page = 1;
      const searchEl = document.getElementById("global-search");
      if (searchEl) searchEl.value = picked;
      setActiveView("jobs");
    },
    state.demandChartType
  );
  const titleEl = document.getElementById("demand-card-title");
  if (titleEl) {
    titleEl.textContent = state.demandChartMode === "categories" ? "Top Hiring Categories" : "Top In-Demand Skills";
  }
  document.querySelectorAll("[data-demand-mode]").forEach((btn) => {
    btn.classList.toggle("active", btn.getAttribute("data-demand-mode") === state.demandChartMode);
  });
  document.querySelectorAll("[data-chart-type]").forEach((btn) => {
    btn.classList.toggle("active", btn.getAttribute("data-chart-type") === state.demandChartType);
  });
}

function renderCurrentView() {
  const searchTerm = (state.jobFilter.search || "").toLowerCase();
  const lifecycle = state.jobFilter.lifecycle || "active";
  const allAdminJobs = state.adminJobsData?.jobs?.length ? state.adminJobsData.jobs : state.jobs;
  const lifecyclePool = allAdminJobs.filter((j) => {
    if (lifecycle === "active") return j.status === "active";
    if (lifecycle === "hidden") return j.status === "closed";
    if (lifecycle === "trash") return j.status === "expired";
    return true;
  });
  const filteredJobs = lifecyclePool.filter((j) => {
    const skillNames = (j.skills || [])
      .map((s) => (typeof s === "string" ? s : s?.name || ""))
      .join(" ")
      .toLowerCase();
    const matchesSearch =
      !searchTerm ||
      String(j.title || "").toLowerCase().includes(searchTerm) ||
      String(j.company || "").toLowerCase().includes(searchTerm) ||
      String(j.job_category || "").toLowerCase().includes(searchTerm) ||
      String(j.normalized_location || j.location || "").toLowerCase().includes(searchTerm) ||
      skillNames.includes(searchTerm);
    const srcFilter = state.jobFilter.source || "";
    const matchesSource =
      !srcFilter ||
      j.source === srcFilter ||
      (srcFilter.toLowerCase() === "telegram" &&
        (String(j.source || "").startsWith("@") || String(j.source || "").toLowerCase().includes("telegram")));
    return matchesSearch && matchesSource;
  });

  // Always keep the topbar spinning orbital sources widget in sync across ALL 8 pages
  const orbitHost = document.getElementById("topbar-source-stack");
  renderSourceStack(orbitHost, state.stats, state.sources, state.scheduleData);
  orbitHost?.querySelectorAll("[data-orbit-source]").forEach((rowBtn) => {
    rowBtn.onclick = (e) => {
      e.stopPropagation();
      const label = rowBtn.getAttribute("data-orbit-source") || "";
      state.jobFilter.source = label.toLowerCase() === "telegram" ? "Telegram" : label;
      state.jobFilter.lifecycle = "active";
      state.jobFilter.page = 1;
      setActiveView("jobs");
    };
  });

  if (state.view === "dashboard") {
    const chip = document.getElementById("last-scraped-chip");
    if (chip) {
      chip.textContent = state.stats?.last_scraped_at
        ? `Last run: ${String(state.stats.last_scraped_at).slice(0, 16).replace("T", " ")} UTC`
        : "Pipeline ready";
    }
    renderTimelineCardOnly();
    renderDemandCardOnly();
    renderPipelineHealth(document.getElementById("health-body"), state.stats, state.rawData, setActiveView);
  } else if (state.view === "ai") {
    renderAiContextStats(state.stats, state.rawData);
    renderChatMessages(document.getElementById("ai-messages"), state.chatDisplay);
  } else if (state.view === "jobs") {
    if (state.selectedJob) {
      renderJobDetailView(document.getElementById("view-jobs"), state.selectedJob, {
        loading: state.selectedJobLoading,
        onBack: () => {
          state.selectedJob = null;
          state.selectedJobLoading = false;
          renderCurrentView();
        },
        onEditJob: (job) => {
          openJobEditModal(job, { onSave: handleEditJob });
        },
        onToggleJob: async (job, nextActive) => {
          await handleToggleJob(job, nextActive);
          if (state.selectedJob && Number(state.selectedJob.id) === Number(job.id)) {
            state.selectedJob = { ...state.selectedJob, is_active: nextActive, status: nextActive ? "active" : "closed" };
            renderCurrentView();
          }
        },
        onDeleteJob: async (job) => {
          await handleDeleteJob(job);
          const allPool = state.adminJobsData?.jobs?.length ? state.adminJobsData.jobs : state.jobs;
          const stillExists = allPool.find((j) => Number(j.id) === Number(job.id));
          if (state.selectedJob && Number(state.selectedJob.id) === Number(job.id)) {
            state.selectedJob = stillExists ? { ...state.selectedJob, ...stillExists } : null;
            renderCurrentView();
          }
        },
        onFilterSkill: (skillName) => {
          state.selectedJob = null;
          state.jobFilter.search = skillName;
          state.jobFilter.source = "";
          state.jobFilter.page = 1;
          const searchEl = document.getElementById("global-search");
          if (searchEl) searchEl.value = skillName;
          renderCurrentView();
        },
      });
      return;
    }
    const dir = state.jobsSwipeDir;
    state.jobsSwipeDir = "";
    renderJobsView(
      document.getElementById("view-jobs"),
      filteredJobs,
      state.stats,
      state.jobFilter,
      (nextFilter, swipeDir = "") => {
        state.jobFilter = nextFilter;
        state.jobsSwipeDir = swipeDir;
        renderCurrentView();
      },
      dir,
      handleToggleJob,
      handleDeleteJob,
      handleOpenJobDetail,
      state.adminJobsData
    );
  } else if (state.view === "raw") {
    const dir = state.rawSwipeDir;
    state.rawSwipeDir = "";
    const validRetryIds = new Set(
      (state.rawData?.items || [])
        .filter((r) => {
          const s = String(r.processing_status || "").toLowerCase();
          return s === "rejected" || s === "failed" || s === "pending";
        })
        .map((r) => Number(r.id))
    );
    state.selectedRawIds.forEach((id) => {
      if (!validRetryIds.has(id)) state.selectedRawIds.delete(id);
    });
    renderRawQueueView(
      document.getElementById("view-raw"),
      state.rawData,
      state.rawStatusFilter,
      state.rawPage,
      async (statusVal) => {
        state.rawStatusFilter = statusVal;
        state.rawPage = 1;
        state.rawSwipeDir = "";
        state.selectedRawIds.clear();
        await refreshRawOnly();
      },
      (nextPage, swipeDir = "") => {
        state.rawPage = nextPage;
        state.rawSwipeDir = swipeDir;
        renderCurrentView();
      },
      handleProcessPending,
      dir,
      handleRetryRawJob,
      {
        selectedIds: state.selectedRawIds,
        isRetryingBatch: state.rawBatchRetrying,
        onToggleSelect: (id, checked) => {
          if (checked) state.selectedRawIds.add(id);
          else state.selectedRawIds.delete(id);
          renderCurrentView();
        },
        onToggleSelectPage: (ids, checked) => {
          ids.forEach((id) => {
            if (checked) state.selectedRawIds.add(id);
            else state.selectedRawIds.delete(id);
          });
          renderCurrentView();
        },
        onSelectAllLoaded: (ids) => {
          ids.forEach((id) => state.selectedRawIds.add(id));
          renderCurrentView();
        },
        onClearSelection: () => {
          state.selectedRawIds.clear();
          renderCurrentView();
        },
        onRetrySelected: (ids) => handleRetryRawJobsBatch({ rawIds: ids }),
        onRetryAllByStatus: (statusTarget, count) =>
          handleRetryRawJobsBatch({ statusFilter: statusTarget, totalCount: count }),
      }
    );
  } else if (state.view === "feed") {
    const feedPool = state.jobs?.length
      ? state.jobs
      : (state.adminJobsData?.jobs || []).filter((j) => j.is_active !== false);
    const shouldAnimate = state.feedFilter.animate !== false;
    state.feedFilter = { ...state.feedFilter, animate: false };
    renderScrapeFeedView(
      document.getElementById("view-feed"),
      feedPool,
      { ...state.feedFilter, animate: shouldAnimate },
      {
        onFilterChange: (nextFilter) => {
          state.feedFilter = nextFilter;
          renderCurrentView();
        },
        onCollapsedChange: (nextCollapsed) => {
          state.feedFilter = { ...state.feedFilter, collapsedDays: nextCollapsed };
        },
        onOpenJob: (job) => {
          setActiveView("jobs");
          handleOpenJobDetail(job);
        },
      }
    );
  } else if (state.view === "sources") {
    renderSourcesView(
      document.getElementById("view-sources"),
      state.stats,
      state.sources,
      handleQuickScrape,
      state.sourcesStatusFilter,
      (nextStatus) => {
        state.sourcesStatusFilter = nextStatus;
        renderCurrentView();
      },
      ({ sourceKey, sourceLabel }) => {
        openDatasetImportModal({
          sourceKey,
          sourceLabel,
          onImported: async ({ imported, duplicates, failed }) => {
            showToast(
              `${sourceLabel} import: +${imported} added, ${duplicates} duplicate(s)${failed ? `, ${failed} failed` : ""}.`,
              imported > 0 ? "success" : "info"
            );
            await loadAllData();
          },
        });
      }
    );
  } else if (state.view === "schedule") {
    renderScheduleView(document.getElementById("view-schedule"), state.scheduleData, {
      saving: state.scheduleSaving,
      runningNow: state.scheduleRunningNow,
      onSave: handleSaveSchedule,
      onToggleEnabled: handleSaveSchedule,
      onRunNow: handleRunScheduledSourcesNow,
      onRemoveCustomSource: handleRemoveCustomSource,
    });
  } else if (state.view === "users") {
    renderUsersView(
      document.getElementById("view-users"),
      state.userData,
      state.userRoleFilter,
      async (nextRole) => {
        state.userRoleFilter = nextRole;
        try {
          state.userData = await getAdminUsers({ role: nextRole });
          renderCurrentView();
        } catch (err) {
          showToast(err.message, "error");
        }
      },
      {
        currentUserId: state.user?.id ?? null,
        onToggleUserRole: handleToggleUserRole,
        onDeleteUser: handleDeleteUser,
      }
    );
  } else if (state.view === "catalog") {
    const compState = state.catalogCompanyState;
    renderCatalogView(
      document.getElementById("view-catalog"),
      state.skills,
      state.companies,
      state.catalogTab,
      compState,
      (tab) => {
        state.catalogTab = tab;
        renderCurrentView();
      },
      (nextCompState) => {
        state.catalogCompanyState = nextCompState;
        renderCurrentView();
      },
      handleAddSkill,
      handleDeleteSkill
    );
    state.catalogCompanyState = { ...state.catalogCompanyState, swipeDir: "" };
  }
}

async function refreshRawOnly() {
  try {
    state.rawData = await getRawJobs({ status: state.rawStatusFilter, limit: 50 });
    state.lastDataSignature = computeDataSignature();
    renderCurrentView();
  } catch (err) {
    if (err.status === 401) showLoginOverlay("Session expired. Please sign in again.");
    else showToast(err.message, "error");
  }
}

function isTypingInActivePanel() {
  if (state.view === "schedule" && document.querySelector("#sched-dirty-hint.dirty")) {
    return true;
  }
  const active = document.activeElement;
  if (
    !active ||
    !active.matches('input:not([type="checkbox"]):not([type="radio"]):not([type="button"]):not([type="submit"]), textarea, select')
  ) {
    return false;
  }
  return Boolean(active.closest(".view-panel"));
}

function computeDataSignature() {
  const topJob = state.jobs[0];
  const topRaw = state.rawData?.items?.[0];
  const adminJobs = state.adminJobsData?.jobs || [];
  const jobFingerprint = adminJobs
    .slice(0, 12)
    .map((j) => `${j.id}:${j.status}:${j.title}:${j.company}:${j.salary_min || ""}`)
    .join("|");
  const userFingerprint = (state.userData?.items || [])
    .slice(0, 20)
    .map((u) => `${u.id}:${u.role}`)
    .join("|");
  const rawItems = state.rawData?.items || [];
  const rawFingerprint = rawItems
    .slice(0, 10)
    .map((r) => `${r.id}:${r.processing_status}:${r.rejection_reason || r.match_reason || ""}`)
    .join("|");
  return JSON.stringify({
    jTotal: state.stats?.total_jobs || 0,
    cTotal: state.stats?.total_candidates || 0,
    sTotal: state.stats?.total_skills || 0,
    lastRun: state.stats?.last_scraped_at || "",
    bySrc: state.stats?.jobs_by_source || {},
    tgCh: state.stats?.telegram_channels || [],
    topJobId: topJob?.id || 0,
    topJobStatus: topJob?.status || "",
    jobsLen: state.jobs.length,
    adminActive: state.adminJobsData?.active_count || 0,
    adminHidden: state.adminJobsData?.hidden_count || 0,
    adminTrash: state.adminJobsData?.trash_count || 0,
    jobFingerprint,
    rawCounts: state.rawData?.counts_by_status || {},
    rawLen: rawItems.length,
    rawFingerprint,
    topRawId: topRaw?.id || 0,
    topRawStatus: topRaw?.processing_status || "",
    sourcesLen: state.sources.length,
    usersTotal: state.userData?.total || 0,
    usersCand: state.userData?.candidates || 0,
    usersAdm: state.userData?.admins || 0,
    userFingerprint,
    skillsLen: state.skills.length,
    companiesLen: state.companies.length,
    schedEnabled: Boolean(state.scheduleData?.enabled),
    schedInterval: state.scheduleData?.interval_minutes || 0,
    schedRuns: state.scheduleData?.total_runs || 0,
    schedStatus: state.scheduleData?.status || "",
    schedSourcesLen: (state.scheduleData?.available_sources || []).length,
    adminActive: state.adminJobsData?.active_count || 0,
    adminHidden: state.adminJobsData?.hidden_count || 0,
    adminTrash: state.adminJobsData?.trash_count || 0,
  });
}

function recomputeAdminJobCounts() {
  const list = state.adminJobsData?.jobs || [];
  let active = 0;
  let hidden = 0;
  let trash = 0;
  for (const j of list) {
    if (j.status === "expired" && j.is_active === false) trash += 1;
    else if (j.status === "closed" || j.is_active === false) hidden += 1;
    else active += 1;
  }
  state.adminJobsData.active_count = active;
  state.adminJobsData.hidden_count = hidden;
  state.adminJobsData.trash_count = trash;
  state.jobs = list.filter((j) => j.status === "active" && j.is_active !== false);
}

function patchJobInState(jobId, patch) {
  const targetId = Number(jobId);
  if (Array.isArray(state.adminJobsData?.jobs)) {
    state.adminJobsData.jobs = state.adminJobsData.jobs.map((j) =>
      Number(j.id) === targetId ? { ...j, ...patch } : j
    );
  }
  if (state.selectedJob && Number(state.selectedJob.id) === targetId) {
    state.selectedJob = { ...state.selectedJob, ...patch };
  }
  recomputeAdminJobCounts();
  state.lastDataSignature = computeDataSignature();
}

function removeJobFromState(jobId) {
  const targetId = Number(jobId);
  if (Array.isArray(state.adminJobsData?.jobs)) {
    state.adminJobsData.jobs = state.adminJobsData.jobs.filter((j) => Number(j.id) !== targetId);
  }
  if (state.selectedJob && Number(state.selectedJob.id) === targetId) {
    state.selectedJob = null;
  }
  recomputeAdminJobCounts();
  state.lastDataSignature = computeDataSignature();
}

async function fetchAllActiveJobs(totalExpected = 100) {
  const firstPage = await getJobs({ limit: 100, skip: 0 });
  const items = Array.isArray(firstPage?.jobs) ? [...firstPage.jobs] : [];
  const total = Math.min(500, Number(firstPage?.total || totalExpected || items.length));
  if (items.length < 100 || total <= items.length) return items;

  const extraCalls = [];
  for (let skip = 100; skip < total; skip += 100) {
    extraCalls.push(getJobs({ limit: 100, skip }).catch(() => ({ jobs: [] })));
  }
  const extraPages = await Promise.all(extraCalls);
  for (const p of extraPages) {
    if (Array.isArray(p?.jobs)) items.push(...p.jobs);
  }
  return items;
}

async function loadAllData({ silent = false, fromRealtime = false } = {}) {
  if (state.isLoading) {
    if (fromRealtime) state.pendingRealtimeReload = true;
    return;
  }
  if (!getToken()) return;
  state.isLoading = true;
  state.pendingRealtimeReload = false;
  if (!silent) setTopLoader(true);
  if (!state.stats) renderDashboardSkeletons();
  const refreshBtn = document.getElementById("refresh-btn");
  if (refreshBtn && !silent) refreshBtn.classList.add("spinning");
  try {
    const [stats, rawRes, sources, userRes, skillsRes, companiesRes, schedRes, adminJobsRes] = await Promise.all([
      getAdminStats(),
      getRawJobs({ status: state.rawStatusFilter, limit: 50 }),
      getSources(),
      getAdminUsers({ role: state.userRoleFilter }).catch(() => ({ total: 0, candidates: 0, admins: 0, items: [] })),
      getSkills().catch(() => []),
      getCompanies({ limit: 100 }).catch(() => []),
      getScraperSchedule().catch(() => null),
      getAdminJobs({ status: "all", limit: 500 }).catch(() => null),
    ]);
    const allJobs = await fetchAllActiveJobs(stats?.total_jobs || 100);
    state.stats = stats;
    state.jobs = allJobs;
    if (adminJobsRes && Array.isArray(adminJobsRes.jobs)) {
      state.adminJobsData = adminJobsRes;
    } else {
      state.adminJobsData = { active_count: allJobs.length, hidden_count: 0, trash_count: 0, jobs: allJobs };
    }
    state.rawData = rawRes || { counts_by_status: {}, items: [] };
    state.sources = Array.isArray(sources) ? sources : [];
    state.userData = userRes || { total: 0, candidates: 0, admins: 0, items: [] };
    state.skills = Array.isArray(skillsRes) ? skillsRes : [];
    state.companies = Array.isArray(companiesRes) ? companiesRes : [];
    if (schedRes) state.scheduleData = schedRes;
    state.lastLoadedAt = Date.now();

    if (refreshBtn) {
      const hhmmss = new Date(state.lastLoadedAt).toTimeString().slice(0, 8);
      const modeLabel = realtimeClient?.isLive() ? "Real-Time SSE connected" : "Auto-sync active";
      refreshBtn.title = `${modeLabel} · synced at ${hhmmss} — click to refresh now`;
    }

    const nextSig = computeDataSignature();
    const changed = nextSig !== state.lastDataSignature;
    state.lastDataSignature = nextSig;

    // Skip DOM rebuild on silent polls when nothing changed (zero flicker / scroll jump)
    if ((!silent || changed) && (!silent || !isTypingInActivePanel())) {
      const prevScrollY = window.scrollY;
      renderCurrentView();
      if (silent && prevScrollY > 0) {
        window.scrollTo({ top: prevScrollY, behavior: "instant" });
      }
      if (fromRealtime && changed) {
        animateLiveSyncPulse();
      }
    }
  } catch (err) {
    if (err.status === 401) {
      realtimeClient?.stop();
      showLoginOverlay("Session expired. Please sign in again.");
    } else if (!silent) {
      showToast(`Failed to load dashboard: ${err.message}`, "error");
    }
  } finally {
    state.isLoading = false;
    if (!silent) setTopLoader(false);
    if (refreshBtn) refreshBtn.classList.remove("spinning");
    if (state.pendingRealtimeReload && state.user && getToken()) {
      state.pendingRealtimeReload = false;
      setTimeout(() => loadAllData({ silent: true, fromRealtime: true }), 120);
    }
  }
}

async function handleProcessPending() {
  try {
    state.lastLocalMutationAt = Date.now();
    const res = await processPendingRaw(200);
    showToast(
      `Processed: ${res.processed || 0} saved, ${res.duplicates || 0} dup, ${res.rejected || 0} rejected.`,
      "success"
    );
    await loadAllData();
  } catch (err) {
    showToast(err.message, "error");
  }
}

async function handleQuickScrape(source = "all", dryRun = false) {
  try {
    state.lastLocalMutationAt = Date.now();
    showToast(`Running pipeline for ${source}…`);
    const res = await triggerScrape(source, dryRun);
    showToast(res.message || `Scrape completed (${res.new_jobs_added || 0} added).`, "success");
    await loadAllData();
  } catch (err) {
    showToast(err.message, "error");
  }
}

async function handleSaveSchedule(payload) {
  if (state.scheduleSaving) return;
  state.scheduleSaving = true;
  if (state.view === "schedule") renderCurrentView();
  try {
    state.lastLocalMutationAt = Date.now();
    const updated = await updateScraperSchedule(payload);
    state.scheduleData = updated;
    const statusText = updated.enabled
      ? `Auto-Scraper active (${updated.cron_expression})`
      : "Auto-Scraper paused";
    showToast(`${statusText} — schedule saved.`, "success");
  } catch (err) {
    showToast(`Failed to save schedule: ${err.message}`, "error");
  } finally {
    state.scheduleSaving = false;
    if (state.view === "schedule") renderCurrentView();
  }
}

async function handleRunScheduledSourcesNow({ sources = [], processImmediately = true } = {}) {
  if (state.scheduleRunningNow) return;
  const targets = Array.isArray(sources) && sources.length ? sources : ["all"];
  state.scheduleRunningNow = true;
  if (state.view === "schedule") renderCurrentView();
  try {
    const isAll = targets.includes("all");
    showToast(`Running live scrape cycle (${isAll ? "all sources" : `${targets.length} selected sources`})…`);
    let added = 0;
    if (isAll) {
      const res = await triggerScrape("all", false, processImmediately);
      added += Number(res.new_jobs_added || 0);
    } else {
      for (const s of targets) {
        const res = await triggerScrape(s, false, processImmediately);
        added += Number(res.new_jobs_added || 0);
      }
    }
    showToast(
      processImmediately
        ? `Scheduled cycle completed (+${added} new jobs indexed).`
        : "Scheduled cycle staged to Raw Queue (pending ETL).",
      "success"
    );
    await loadAllData();
  } catch (err) {
    showToast(`Cycle error: ${err.message}`, "error");
  } finally {
    state.scheduleRunningNow = false;
    if (state.view === "schedule") renderCurrentView();
  }
}

async function handleOpenJobDetail(job) {
  if (!job?.id) return;
  state.selectedJob = { ...job };
  state.selectedJobLoading = true;
  renderCurrentView();
  window.scrollTo({ top: 0, behavior: "smooth" });
  try {
    const full = await getAdminJobDetail(job.id).catch(() => getJobDetail(job.id));
    if (state.selectedJob && Number(state.selectedJob.id) === Number(job.id)) {
      state.selectedJob = { ...job, ...full };
      state.selectedJobLoading = false;
      renderCurrentView();
    }
  } catch (err) {
    if (state.selectedJob && Number(state.selectedJob.id) === Number(job.id)) {
      state.selectedJobLoading = false;
      renderCurrentView();
    }
    showToast(`Could not load full job details: ${err.message}`, "error");
  }
}

async function handleToggleJob(job, nextActive) {
  try {
    state.lastLocalMutationAt = Date.now();
    await toggleJobStatus(job.id, nextActive);
    patchJobInState(job.id, { is_active: Boolean(nextActive), status: nextActive ? "active" : "closed" });
    renderCurrentView();
    if (!nextActive) {
      showToast(`Hidden "${job.title}" (moved to Hidden tab).`, "info", {
        actionLabel: "Undo",
        onAction: async () => {
          state.lastLocalMutationAt = Date.now();
          await toggleJobStatus(job.id, true);
          patchJobInState(job.id, { is_active: true, status: "active" });
          renderCurrentView();
          showToast(`Restored "${job.title}" to Active.`, "success");
          loadAllData({ silent: true });
        },
      });
    } else {
      showToast(`Restored "${job.title}" to Active.`, "success");
    }
    loadAllData({ silent: true });
  } catch (err) {
    showToast(err.message, "error");
  }
}

async function handleDeleteJob(job) {
  const alreadyInTrash = job.status === "expired";
  const confirmed = await openConfirmModal({
    title: alreadyInTrash ? "Delete Job Forever?" : "Move Job to Trash?",
    highlight: `${job.title} (#${job.id})`,
    message: alreadyInTrash
      ? "This permanently erases the job from PostgreSQL. Linked raw posts stay preserved in Raw Queue."
      : "The job will be hidden from candidates and moved to Trash. You can Undo or Restore it anytime.",
    confirmLabel: alreadyInTrash ? "Delete Forever" : "Move to Trash",
    cancelLabel: "Cancel",
    tone: "danger",
  });
  if (!confirmed) return;
  try {
    state.lastLocalMutationAt = Date.now();
    const res = await deleteJob(job.id, { soft: !alreadyInTrash });
    if (!alreadyInTrash) {
      patchJobInState(job.id, { is_active: false, status: "expired" });
      renderCurrentView();
      showToast(`Moved "${job.title}" to Trash.`, "info", {
        actionLabel: "Undo",
        onAction: async () => {
          state.lastLocalMutationAt = Date.now();
          await toggleJobStatus(job.id, true);
          patchJobInState(job.id, { is_active: true, status: "active" });
          renderCurrentView();
          showToast(`Restored "${job.title}" from Trash.`, "success");
          loadAllData({ silent: true });
        },
      });
    } else {
      removeJobFromState(job.id);
      renderCurrentView();
      showToast(res.message || "Job permanently deleted.", "success");
    }
    loadAllData({ silent: true });
  } catch (err) {
    showToast(err.message, "error");
  }
}

async function handleAddSkill(name, category) {
  try {
    state.lastLocalMutationAt = Date.now();
    const created = await createAdminSkill(name, category);
    state.skills = [...(state.skills || []), created];
    state.lastDataSignature = computeDataSignature();
    renderCurrentView();
    showToast(`Added skill "${created.name}" (${created.category}).`, "success");
    loadAllData({ silent: true });
  } catch (err) {
    showToast(err.message, "error");
  }
}

async function handleDeleteSkill(skill) {
  if (!skill?.id) return;
  const confirmed = await openConfirmModal({
    title: "Delete Normalized Skill?",
    highlight: skill.name,
    message: "Linked job and candidate profile tags will be unlinked cleanly before removing this skill from the catalog.",
    confirmLabel: "Delete Skill",
    cancelLabel: "Cancel",
    tone: "danger",
  });
  if (!confirmed) return;
  try {
    state.lastLocalMutationAt = Date.now();
    const res = await deleteAdminSkill(skill.id);
    state.skills = (state.skills || []).filter((s) => Number(s.id) !== Number(skill.id));
    state.lastDataSignature = computeDataSignature();
    renderCurrentView();
    showToast(res.message || `Deleted skill "${skill.name}".`, "success");
    loadAllData({ silent: true });
  } catch (err) {
    showToast(err.message, "error");
  }
}

async function handleEditJob(jobId, payload) {
  try {
    state.lastLocalMutationAt = Date.now();
    const updated = await editJobListing(jobId, payload);
    patchJobInState(jobId, updated);
    renderCurrentView();
    showToast(`Saved changes to Job #${jobId}.`, "success");
    loadAllData({ silent: true });
  } catch (err) {
    showToast(`Could not save job: ${err.message}`, "error");
    throw err;
  }
}

async function handleToggleUserRole({ id, nextRole, label }) {
  const confirmed = await openConfirmModal({
    title: nextRole === "admin" ? "Promote to Admin?" : "Change to Candidate?",
    highlight: `${label} (#${id})`,
    message:
      nextRole === "admin"
        ? "This account will gain full Admin Dashboard & pipeline control."
        : "This account will become a regular job seeker (candidate) with no admin access.",
    confirmLabel: nextRole === "admin" ? "Promote to Admin" : "Set as Candidate",
    cancelLabel: "Cancel",
    tone: "info",
  });
  if (!confirmed) return;
  try {
    state.lastLocalMutationAt = Date.now();
    const updated = await updateUserRole(id, nextRole);
    const items = (state.userData?.items || []).map((u) => (Number(u.id) === Number(id) ? { ...u, ...updated } : u));
    state.userData = {
      ...state.userData,
      items,
      admins: items.filter((u) => u.role === "admin").length,
      candidates: items.filter((u) => u.role !== "admin").length,
    };
    state.lastDataSignature = computeDataSignature();
    renderCurrentView();
    showToast(`Updated ${label} to role "${nextRole}".`, "success");
    loadAllData({ silent: true });
  } catch (err) {
    showToast(err.message, "error");
  }
}

async function handleDeleteUser({ id, label }) {
  const confirmed = await openConfirmModal({
    title: "Delete User Account?",
    highlight: `${label} (#${id})`,
    message: "This permanently removes the user account, profile, skills, and saved jobs. This cannot be undone.",
    confirmLabel: "Delete User",
    cancelLabel: "Cancel",
    tone: "danger",
  });
  if (!confirmed) return;
  try {
    state.lastLocalMutationAt = Date.now();
    const res = await deleteAdminUser(id);
    const items = (state.userData?.items || []).filter((u) => Number(u.id) !== Number(id));
    state.userData = {
      ...state.userData,
      total: Math.max(0, Number(state.userData?.total || items.length) - 1),
      items,
      admins: items.filter((u) => u.role === "admin").length,
      candidates: items.filter((u) => u.role !== "admin").length,
    };
    state.lastDataSignature = computeDataSignature();
    renderCurrentView();
    showToast(res.message || `Deleted user "${label}".`, "success");
    loadAllData({ silent: true });
  } catch (err) {
    showToast(err.message, "error");
  }
}

async function handleRetryRawJob(rawId) {
  try {
    state.lastLocalMutationAt = Date.now();
    const res = await retryRawJob(rawId);
    state.selectedRawIds.delete(Number(rawId));
    if (Array.isArray(state.rawData?.items)) {
      const targetRow = state.rawData.items.find((r) => Number(r.id) === Number(rawId));
      const oldSt = String(targetRow?.processing_status || "").toLowerCase();
      const newSt = String(res.processing_status || "").toLowerCase();
      if (state.rawData.counts_by_status && oldSt && newSt && oldSt !== newSt) {
        state.rawData.counts_by_status[oldSt] = Math.max(
          0,
          Number(state.rawData.counts_by_status[oldSt] || 0) - 1
        );
        state.rawData.counts_by_status[newSt] = Number(state.rawData.counts_by_status[newSt] || 0) + 1;
      }
      state.rawData.items = state.rawData.items
        .map((r) =>
          Number(r.id) === Number(rawId)
            ? {
                ...r,
                processing_status: res.processing_status,
                processed_job_id: res.processed_job_id,
                rejection_reason: res.rejection_reason,
              }
            : r
        )
        .filter(
          (r) =>
            !state.rawStatusFilter ||
            String(r.processing_status || "").toLowerCase() === state.rawStatusFilter
        );
      state.lastDataSignature = computeDataSignature();
      renderCurrentView();
    }
    const kind = res.processing_status === "processed" ? "success" : "info";
    showToast(res.message || `Raw #${rawId} -> ${res.processing_status}`, kind);
    loadAllData({ silent: true });
  } catch (err) {
    showToast(`Retry failed: ${err.message}`, "error");
  }
}

async function handleRetryRawJobsBatch({ rawIds = null, statusFilter = null, totalCount = 0 } = {}) {
  if (state.rawBatchRetrying) return;
  const count = Array.isArray(rawIds) && rawIds.length ? rawIds.length : Number(totalCount || 0);
  if (count === 0) return;

  if (count > 10) {
    const batchCap = Math.min(count, 200);
    const label =
      Array.isArray(rawIds) && rawIds.length
        ? `${batchCap} selected raw rows`
        : statusFilter === "rejected"
        ? `up to ${batchCap} rejected raw rows`
        : statusFilter === "failed"
        ? `up to ${batchCap} failed raw rows`
        : `up to ${batchCap} rejected/failed raw rows`;
    const confirmed = await openConfirmModal({
      title: "Batch Retry ETL?",
      highlight: label,
      message:
        "This resets the chosen rows to pending and re-runs Stage 2–4 parsing, Hybrid AI Vision (for poster-only Telegram jobs), normalization, and quality validation.",
      confirmLabel: "Retry Now",
      cancelLabel: "Cancel",
      tone: "primary",
    });
    if (!confirmed) return;
  }

  state.rawBatchRetrying = true;
  renderCurrentView();
  setTopLoader(true);
  try {
    state.lastLocalMutationAt = Date.now();
    // Resolve explicit ID list so we can chunk into 5-row batches and NEVER
    // hit Cloudflare's 100s gateway timeout when Hybrid Vision reads posters.
    let idsToRetry = [];
    if (Array.isArray(rawIds) && rawIds.length) {
      idsToRetry = Array.from(new Set(rawIds.map((id) => Number(id)).filter((id) => id > 0))).slice(0, 200);
    } else if (statusFilter) {
      const cap = Math.min(200, Math.max(1, count));
      const fetchStatusIds = async (st, maxItems) => {
        const collected = [];
        for (let skip = 0; skip < maxItems; skip += 100) {
          const pageLimit = Math.min(100, maxItems - skip);
          const res = await getRawJobs({ status: st, skip, limit: pageLimit });
          const batch = res?.items || [];
          collected.push(...batch.map((r) => Number(r.id)).filter((id) => id > 0));
          if (batch.length < pageLimit) break;
        }
        return collected;
      };
      if (statusFilter === "all_retryable") {
        const [rejIds, failIds, pendIds] = await Promise.all([
          fetchStatusIds("rejected", cap),
          fetchStatusIds("failed", cap),
          fetchStatusIds("pending", cap),
        ]);
        idsToRetry = Array.from(new Set([...rejIds, ...failIds, ...pendIds])).slice(0, cap);
      } else {
        idsToRetry = Array.from(new Set(await fetchStatusIds(statusFilter, cap))).slice(0, cap);
      }
    }

    if (!idsToRetry.length) {
      showToast("No matching raw rows found to retry.", "info");
      return;
    }

    const CHUNK_SIZE = 5;
    let totalRetried = 0;
    let totalProcessed = 0;
    let totalDuplicates = 0;
    let totalRejected = 0;
    let totalFailed = 0;

    for (let i = 0; i < idsToRetry.length; i += CHUNK_SIZE) {
      const chunk = idsToRetry.slice(i, i + CHUNK_SIZE);
      state.lastLocalMutationAt = Date.now();
      const res = await retryRawJobsBatch({ rawIds: chunk, limit: chunk.length });
      chunk.forEach((id) => state.selectedRawIds.delete(id));
      totalRetried += Number(res.retried || 0);
      totalProcessed += Number(res.processed || 0);
      totalDuplicates += Number(res.duplicates || 0);
      totalRejected += Number(res.rejected || 0);
      totalFailed += Number(res.failed || 0);

      if (idsToRetry.length > CHUNK_SIZE) {
        const doneSoFar = Math.min(i + chunk.length, idsToRetry.length);
        showToast(
          `Retrying ${doneSoFar}/${idsToRetry.length}… (${totalProcessed} rescued so far)`,
          "info"
        );
        await loadAllData({ silent: true });
      }
    }

    if (!Array.isArray(rawIds)) {
      state.selectedRawIds.clear();
    }
    const kind = totalProcessed > 0 ? "success" : "info";
    showToast(
      `Retried ${totalRetried} raw row(s): ${totalProcessed} processed, ${totalDuplicates} duplicate, ${totalRejected} rejected, ${totalFailed} failed.`,
      kind
    );
    await loadAllData({ silent: true });
  } catch (err) {
    showToast(`Batch retry failed: ${err.message}`, "error");
  } finally {
    state.rawBatchRetrying = false;
    setTopLoader(false);
    renderCurrentView();
  }
}

async function handleRemoveCustomSource({ key, label }) {
  const confirmed = await openConfirmModal({
    title: "Remove Custom Source?",
    highlight: label || key,
    message: "This removes the custom Telegram channel or website URL from your Auto-Scraper schedule. Already-scraped jobs remain safe.",
    confirmLabel: "Remove Source",
    cancelLabel: "Cancel",
    tone: "danger",
  });
  if (!confirmed) return;
  try {
    state.lastLocalMutationAt = Date.now();
    state.scheduleData = await removeCustomScheduleSource(key);
    showToast(`Removed "${label || key}" from Auto-Scraper schedule.`, "success");
    renderCurrentView();
  } catch (err) {
    showToast(err.message, "error");
  }
}

let aiRobot = null;

async function handleChatSend(messageText) {
  const clean = (messageText || "").trim();
  if (!clean) return;
  const sendBtn = document.getElementById("ai-send-btn");
  const input = document.getElementById("ai-chat-input");

  state.chatDisplay.push({ role: "user", text: clean });
  state.chatDisplay.push({ role: "ai", thinking: true });
  aiRobot?.setThinking(true);
  renderChatMessages(document.getElementById("ai-messages"), state.chatDisplay);
  if (input) input.value = "";
  if (sendBtn) sendBtn.disabled = true;

  const rawModel = document.getElementById("ai-model-select")?.value || "auto";
  const selectedModel = rawModel === "auto" ? null : rawModel;
  try {
    const res = await sendChat(clean, state.chatHistory.slice(-6), selectedModel);
    state.chatDisplay = state.chatDisplay.filter((m) => !m.thinking);
    state.chatHistory.push({ role: "user", content: clean });
    state.chatHistory.push({ role: "assistant", content: res.reply });
    state.chatDisplay.push({
      role: "ai",
      text: res.reply,
      meta: `${res.model || "assistant"} · ${res.source || "live"}`,
    });
    renderChatMessages(document.getElementById("ai-messages"), state.chatDisplay);
  } catch (err) {
    state.chatDisplay = state.chatDisplay.filter((m) => !m.thinking);
    renderChatMessages(document.getElementById("ai-messages"), state.chatDisplay);
    showToast(`AI chat failed: ${err.message}`, "error");
  } finally {
    aiRobot?.setThinking(false);
    if (sendBtn) sendBtn.disabled = false;
  }
}

function updateAdminHeader(user) {
  const email = user?.email || "admin@jobmatch.com";
  const label = email.split("@")[0] || "Admin";
  const initials = label.slice(0, 2).toUpperCase();
  const avatar = document.getElementById("admin-avatar");
  const nameEl = document.getElementById("admin-name-label");
  const emailEl = document.getElementById("admin-email-label");
  const menuEmailEl = document.getElementById("admin-menu-email");
  const menuEnvEl = document.getElementById("admin-menu-env");
  const welcome = document.getElementById("ai-welcome-title");
  if (avatar) avatar.textContent = initials;
  if (nameEl) nameEl.textContent = label;
  if (emailEl) emailEl.textContent = email;
  if (menuEmailEl) menuEmailEl.textContent = email;
  if (menuEnvEl) menuEnvEl.textContent = `Backend: ${getApiBase()}`;
  if (welcome) welcome.textContent = `Welcome, ${label}`;
}

function bindEvents() {
  const pwdInput = document.getElementById("login-password");
  const togglePwdBtn = document.getElementById("toggle-password-btn");
  if (togglePwdBtn && pwdInput) {
    togglePwdBtn.addEventListener("click", () => {
      pwdInput.type = pwdInput.type === "password" ? "text" : "password";
    });
  }

  document.querySelectorAll("[data-env-url]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const url = btn.getAttribute("data-env-url") || "";
      document.getElementById("api-base-input").value = url;
      setApiBase(url);
      syncEnvButtons(url);
    });
  });

  const customUrlBtn = document.getElementById("toggle-custom-url-btn");
  const customUrlWrap = document.getElementById("custom-url-wrap");
  if (customUrlBtn && customUrlWrap) {
    customUrlBtn.addEventListener("click", () => {
      customUrlWrap.classList.toggle("hidden");
      if (!customUrlWrap.classList.contains("hidden")) {
        document.getElementById("api-base-input").focus();
      }
    });
  }

  document.getElementById("login-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const email = document.getElementById("login-email").value.trim();
    const password = document.getElementById("login-password").value;
    const baseInput = document.getElementById("api-base-input").value.trim();
    const submitBtn = document.getElementById("login-submit");

    setApiBase(baseInput);
    submitBtn.disabled = true;
    try {
      const auth = await login(email, password);
      const token = auth?.access_token || auth?.token;
      if (!token) throw new Error("No access token returned.");
      setToken(token);
      const me = await getMe();
      if (me?.role !== "admin") {
        setToken("");
        throw new Error("Admin privileges required. Standard candidate accounts cannot access this dashboard.");
      }
      state.user = me;
      updateAdminHeader(me);
      hideLoginOverlay();
      realtimeClient.start();
      await loadAllData();
    } catch (err) {
      showLoginOverlay(err.message);
    } finally {
      submitBtn.disabled = false;
    }
  });

  document.querySelectorAll("[data-view]").forEach((el) => {
    el.addEventListener("click", () => setActiveView(el.getAttribute("data-view")));
  });

  document.getElementById("quick-raw-btn").addEventListener("click", () => setActiveView("raw"));
  const aiProcessBtn = document.getElementById("ai-process-pending-btn");
  if (aiProcessBtn) aiProcessBtn.addEventListener("click", handleProcessPending);
  const aiOpenScrapeBtn = document.getElementById("ai-open-scrape-btn");
  if (aiOpenScrapeBtn) {
    aiOpenScrapeBtn.addEventListener("click", () => {
      document.getElementById("scrape-modal")?.classList.remove("hidden");
    });
  }
  const aiClearBtn = document.getElementById("ai-clear-btn");
  if (aiClearBtn) {
    aiClearBtn.addEventListener("click", () => {
      state.chatHistory = [];
      state.chatDisplay = [];
      renderChatMessages(document.getElementById("ai-messages"), state.chatDisplay);
      const aiInput = document.getElementById("ai-chat-input");
      if (aiInput) aiInput.focus();
      showToast("Started a new AI conversation.");
    });
  }
  document.getElementById("timeline-process-btn").addEventListener("click", handleProcessPending);
  const timelineToggleBtn = document.getElementById("timeline-toggle-all-btn");
  if (timelineToggleBtn) {
    timelineToggleBtn.addEventListener("click", () => {
      state.timelineShowAll = !state.timelineShowAll;
      renderTimelineCardOnly();
    });
  }
  document.querySelectorAll("[data-demand-mode]").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.demandChartMode = btn.getAttribute("data-demand-mode") || "skills";
      renderDemandCardOnly();
    });
  });
  document.querySelectorAll("[data-chart-type]").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.demandChartType = btn.getAttribute("data-chart-type") || "bar";
      renderDemandCardOnly();
    });
  });
  document.getElementById("refresh-btn").addEventListener("click", () => {
    loadAllData();
    showToast("Refreshed live pipeline data.");
  });

  const performLogout = () => {
    realtimeClient.stop();
    setToken("");
    state.user = null;
    state.lastDataSignature = "";
    state.chatHistory = [];
    state.chatDisplay = [];
    state.jobFilter = { search: "", source: "", lifecycle: "active", page: 1 };
    const searchEl = document.getElementById("global-search");
    if (searchEl) searchEl.value = "";
    document.getElementById("admin-profile-menu")?.classList.add("hidden");
    showLoginOverlay();
  };

  document.getElementById("logout-btn").addEventListener("click", performLogout);
  document.getElementById("admin-menu-logout")?.addEventListener("click", performLogout);

  const profileBtn = document.getElementById("admin-profile-btn");
  const profileMenu = document.getElementById("admin-profile-menu");
  if (profileBtn && profileMenu) {
    profileBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      const willOpen = profileMenu.classList.contains("hidden");
      profileMenu.classList.toggle("hidden", !willOpen);
      profileBtn.setAttribute("aria-expanded", String(willOpen));
    });
    document.addEventListener("click", (e) => {
      if (!profileMenu.classList.contains("hidden") && !e.target.closest(".admin-profile-wrap")) {
        profileMenu.classList.add("hidden");
        profileBtn.setAttribute("aria-expanded", "false");
      }
    });
  }

  const searchInput = document.getElementById("global-search");
  const searchClearBtn = document.getElementById("global-search-clear");
  const searchDropdown = document.getElementById("global-search-dropdown");

  const globalSearch = initGlobalSearch({
    inputEl: searchInput,
    clearBtnEl: searchClearBtn,
    dropdownEl: searchDropdown,
    getState: () => state,
    onNavigateView: (viewId) => setActiveView(viewId),
    onOpenJobDetail: (job) => {
      const isTrash = job.status === "expired" && job.is_active === false;
      const isHidden = !isTrash && (job.is_active === false || job.status === "closed");
      state.jobFilter.lifecycle = isTrash ? "trash" : isHidden ? "hidden" : "active";
      setActiveView("jobs");
      handleOpenJobDetail(job);
    },
    onFilterJobs: (term) => {
      state.jobFilter.search = term;
      state.jobFilter.source = "";
      state.jobFilter.page = 1;
      if (term) {
        if (searchInput) searchInput.value = term;
        if (searchClearBtn) searchClearBtn.classList.remove("hidden");
        setActiveView("jobs");
      } else if (state.view === "jobs") {
        renderCurrentView();
      }
    },
    onFilterRawStatus: (st) => {
      state.rawStatusFilter = st || "";
      state.rawPage = 1;
      setActiveView("raw");
    },
    onOpenUserSearch: () => {
      state.userRoleFilter = "";
      setActiveView("users");
    },
  });

  document.addEventListener("click", (e) => {
    if (searchDropdown && !searchDropdown.classList.contains("hidden") && !e.target.closest(".search-wrap")) {
      globalSearch.close();
    }
  });

  const modal = document.getElementById("scrape-modal");
  const closeModal = () => modal.classList.add("hidden");
  document.getElementById("open-scrape-btn").addEventListener("click", () => modal.classList.remove("hidden"));
  document.getElementById("close-scrape-btn").addEventListener("click", closeModal);
  const closeX = document.getElementById("close-scrape-x");
  if (closeX) closeX.addEventListener("click", closeModal);
  modal.addEventListener("click", (e) => {
    if (e.target === modal) closeModal();
  });
  document.querySelectorAll("[data-pick-source]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const val = btn.getAttribute("data-pick-source") || "all";
      document.getElementById("scrape-source").value = val;
      document.querySelectorAll("[data-pick-source]").forEach((b) => b.classList.toggle("active", b === btn));
      const customEl = document.getElementById("scrape-custom-target");
      if (customEl) customEl.value = "";
    });
  });
  document.getElementById("scrape-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const customTarget = (document.getElementById("scrape-custom-target")?.value || "").trim();
    const src = customTarget || document.getElementById("scrape-source").value;
    const dryRun = document.getElementById("scrape-dry-run").checked;
    closeModal();
    const customInput = document.getElementById("scrape-custom-target");
    if (customInput) customInput.value = "";
    await handleQuickScrape(src, dryRun);
  });

  document.querySelectorAll("[data-prompt]").forEach((btn) => {
    btn.addEventListener("click", () => handleChatSend(btn.getAttribute("data-prompt")));
  });

  const aiInput = document.getElementById("ai-chat-input");
  const aiCount = document.getElementById("ai-char-count");
  if (aiInput && aiCount) {
    aiInput.addEventListener("input", () => {
      aiCount.textContent = `${aiInput.value.length}/300`;
    });
  }

  document.getElementById("ai-chat-form").addEventListener("submit", (e) => {
    e.preventDefault();
    handleChatSend(document.getElementById("ai-chat-input").value);
    if (aiCount) aiCount.textContent = "0/300";
  });

  // Keyboard shortcuts: Cmd/Ctrl+K to search, ArrowLeft/ArrowRight page swipe
  document.addEventListener("keydown", (e) => {
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
      e.preventDefault();
      if (state.user) {
        const s = document.getElementById("global-search");
        if (s) {
          s.focus();
          s.select();
        }
      }
      return;
    }
    if (e.target.closest("input, textarea, select")) return;
    if (!state.user) return;
    if (e.key === "Escape" && state.view === "jobs" && state.selectedJob) {
      state.selectedJob = null;
      state.selectedJobLoading = false;
      renderCurrentView();
      return;
    }
    if (e.key === "ArrowRight") {
      if (state.view === "jobs") document.getElementById("jobs-next-btn")?.click();
      else if (state.view === "raw") document.getElementById("raw-next-btn")?.click();
    } else if (e.key === "ArrowLeft") {
      if (state.view === "jobs") document.getElementById("jobs-prev-btn")?.click();
      else if (state.view === "raw") document.getElementById("raw-prev-btn")?.click();
    }
  });
}

async function boot() {
  initThemeController("theme-toggle-btn");
  bindEvents();
  aiRobot = createAiRobotController([
    { el: "ai-hero-robot", size: 96, showDots: true },
    { el: "ai-mini-robot", size: 36, showDots: false },
  ]);
  if (!getToken()) {
    showLoginOverlay();
    return;
  }
  try {
    const me = await getMe();
    if (me?.role !== "admin") {
      setToken("");
      showLoginOverlay("Admin privileges required.");
      return;
    }
    state.user = me;
    updateAdminHeader(me);
    hideLoginOverlay();
    realtimeClient.start();
    await loadAllData();
  } catch {
    realtimeClient.stop();
    showLoginOverlay();
  }
}

let realtimeSyncTimer = null;
let liveFlashTimer = null;

function updateRealtimeIndicators(status) {
  state.realtimeStatus = status;
  const badge = document.getElementById("topbar-live-badge");
  const pill = document.getElementById("live-stream-pill");
  const isLive = status === "live";
  const isSync = status === "connecting" || status === "reconnecting";

  if (badge) {
    badge.classList.remove("live", "connecting", "reconnecting", "disconnected");
    badge.classList.add(status);
    const label = badge.querySelector(".live-badge-text");
    if (label) label.textContent = isLive ? "Live" : isSync ? "Sync" : "Off";
    badge.title = isLive
      ? "Real-time SSE connected · instant (<100ms) live updates active"
      : isSync
      ? "Reconnecting real-time SSE stream (8s fallback sync active)"
      : "Real-time stream disconnected";
  }

  if (pill) {
    const label = pill.querySelector(".live-inline-text");
    if (label) label.textContent = isLive ? "Live SSE" : isSync ? "Syncing…" : "Real-time";
  }
}

function flashLiveIndicators() {
  const badge = document.getElementById("topbar-live-badge");
  const pill = document.getElementById("live-stream-pill");
  [badge, pill].forEach((el) => {
    if (!el) return;
    el.classList.remove("sse-flash");
    void el.offsetWidth;
    el.classList.add("sse-flash");
  });
  if (liveFlashTimer) clearTimeout(liveFlashTimer);
  liveFlashTimer = setTimeout(() => {
    badge?.classList.remove("sse-flash");
    pill?.classList.remove("sse-flash");
  }, 1100);
}

function animateLiveSyncPulse() {
  const activeSection = document.querySelector(`#view-${state.view}`);
  if (activeSection) {
    activeSection.classList.remove("live-panel-sync");
    void activeSection.offsetWidth;
    activeSection.classList.add("live-panel-sync");
    activeSection.querySelectorAll(".kpi-mini strong, .donut-center strong, .stat-value").forEach((node) => {
      node.classList.remove("live-kpi-bump");
      void node.offsetWidth;
      node.classList.add("live-kpi-bump");
    });
  }
}

const realtimeClient = createAdminRealtimeClient({
  onStatus: (status) => updateRealtimeIndicators(status),
  onEvent: (evt) => {
    if (!state.user || !getToken()) return;
    flashLiveIndicators();

    // Show sleek live activity toast for external events (mobile signups, cron scrapes, other admin tabs)
    const isRecentOwnEcho =
      evt?.actor_id != null &&
      Number(evt.actor_id) === Number(state.user?.id) &&
      Date.now() - state.lastLocalMutationAt < 2500;
    if (!isRecentOwnEcho && evt?.summary) {
      showToast(`⚡ ${evt.summary}`, "info", { durationMs: 3600 });
    }

    // Coalesce burst events within 180ms into one smooth zero-flicker update
    if (realtimeSyncTimer) clearTimeout(realtimeSyncTimer);
    realtimeSyncTimer = setTimeout(() => {
      loadAllData({ silent: true, fromRealtime: true });
    }, 180);
  },
  onAuthError: () => {
    showLoginOverlay("Session expired. Please sign in again.");
  },
});

boot();

// Fallback & safety-net sync:
// - When SSE is LIVE: lightweight 30s reconciliation check
// - When SSE is reconnecting: fast 8s fallback polling
setInterval(() => {
  if (!state.user || !getToken() || document.visibilityState !== "visible") return;
  const elapsed = Date.now() - state.lastLoadedAt;
  if (realtimeClient.isLive()) {
    if (elapsed >= LIVE_SAFETY_SYNC_MS) {
      loadAllData({ silent: true, fromRealtime: true });
    }
  } else {
    loadAllData({ silent: true });
  }
}, AUTO_REFRESH_INTERVAL_MS);

// Immediately reconcile when returning to the browser tab or window
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible" && state.user && getToken()) {
    loadAllData({ silent: true, fromRealtime: true });
  }
});

window.addEventListener("focus", () => {
  if (state.user && getToken() && Date.now() - state.lastLoadedAt > 3000) {
    loadAllData({ silent: true, fromRealtime: true });
  }
});
