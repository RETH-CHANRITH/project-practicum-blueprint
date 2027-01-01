/*
 * JobMatch Cambodia Admin Dashboard — API Client & Security Helpers
 */

const TOKEN_KEY = "jobmatch_admin_token";
const BASE_URL_KEY = "jobmatch_admin_api_base";

export function escapeHtml(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

export function getApiBase() {
  const saved = (localStorage.getItem(BASE_URL_KEY) || "").trim().replace(/\/+$/, "");
  if (saved) return saved;
  return window.location.origin;
}

export function setApiBase(url) {
  const clean = (url || "").trim().replace(/\/+$/, "");
  if (clean) localStorage.setItem(BASE_URL_KEY, clean);
  else localStorage.removeItem(BASE_URL_KEY);
}

export function getToken() {
  return sessionStorage.getItem(TOKEN_KEY) || "";
}

export function setToken(token) {
  if (token) sessionStorage.setItem(TOKEN_KEY, token);
  else sessionStorage.removeItem(TOKEN_KEY);
}

async function apiFetch(path, options = {}) {
  const headers = {
    "Content-Type": "application/json",
    ...(options.headers || {}),
  };
  const token = getToken();
  if (token) headers.Authorization = `Bearer ${token}`;

  const res = await fetch(`${getApiBase()}/api/v1${path}`, {
    cache: "no-store",
    ...options,
    headers,
  });

  if (res.status === 401) {
    setToken("");
    const err = new Error("Unauthorized — please sign in again.");
    err.status = 401;
    throw err;
  }

  let data = null;
  try {
    data = await res.json();
  } catch {
    data = null;
  }

  if (!res.ok) {
    const detail = data?.detail?.error?.message || data?.detail || data?.message || `HTTP ${res.status}`;
    const err = new Error(typeof detail === "string" ? detail : JSON.stringify(detail));
    err.status = res.status;
    throw err;
  }
  return data;
}

export function login(email, password) {
  return apiFetch("/auth/login", {
    method: "POST",
    body: JSON.stringify({ identifier: email, email, password }),
  });
}

export function getMe() {
  return apiFetch("/auth/me");
}

export function getAdminStats() {
  return apiFetch("/admin/stats");
}

export function getJobs(params = {}) {
  const qs = new URLSearchParams();
  if (params.limit != null) qs.set("limit", String(params.limit));
  if (params.skip != null) qs.set("skip", String(params.skip));
  if (params.search) qs.set("search", params.search);
  if (params.source) qs.set("source", params.source);
  const query = qs.toString();
  return apiFetch(`/jobs${query ? `?${query}` : ""}`);
}

export function getJobDetail(jobId) {
  return apiFetch(`/jobs/${jobId}`);
}

export function getRawJobs(params = {}) {
  const qs = new URLSearchParams();
  if (params.status) qs.set("status", params.status);
  if (params.source_platform) qs.set("source_platform", params.source_platform);
  if (params.limit != null) qs.set("limit", String(params.limit));
  if (params.skip != null) qs.set("skip", String(params.skip));
  const query = qs.toString();
  return apiFetch(`/admin/raw-jobs${query ? `?${query}` : ""}`);
}

export function getSources() {
  return apiFetch("/sources");
}

export function triggerScrape(source = "all", dryRun = false, processImmediately = true) {
  return apiFetch("/admin/scrape", {
    method: "POST",
    body: JSON.stringify({ source, dry_run: dryRun, process_immediately: processImmediately }),
  });
}

export function ingestJob(payload) {
  return apiFetch("/jobs/ingest", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function processPendingRaw(limit = 200) {
  return apiFetch("/admin/raw-jobs/process", {
    method: "POST",
    body: JSON.stringify({ limit }),
  });
}

export function sendChat(message, history = [], model = null) {
  const payload = { message, history };
  if (model) payload.model = model;
  return apiFetch("/chat", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function toggleJobStatus(jobId, isActive) {
  return apiFetch(`/admin/jobs/${jobId}/status`, {
    method: "PATCH",
    body: JSON.stringify({ is_active: Boolean(isActive) }),
  });
}

export function deleteJob(jobId, { soft = false } = {}) {
  return apiFetch(`/admin/jobs/${jobId}${soft ? "?soft=true" : ""}`, {
    method: "DELETE",
  });
}

export function getAdminJobs(params = {}) {
  const qs = new URLSearchParams();
  if (params.status) qs.set("status", params.status);
  if (params.limit != null) qs.set("limit", String(params.limit));
  if (params.skip != null) qs.set("skip", String(params.skip));
  const query = qs.toString();
  return apiFetch(`/admin/jobs${query ? `?${query}` : ""}`);
}

export function getAdminJobDetail(jobId) {
  return apiFetch(`/admin/jobs/${encodeURIComponent(jobId)}`);
}

export function getAdminUsers(params = {}) {
  const qs = new URLSearchParams();
  if (params.role) qs.set("role", params.role);
  if (params.search) qs.set("search", params.search);
  const query = qs.toString();
  return apiFetch(`/admin/users${query ? `?${query}` : ""}`);
}

export function getSkills() {
  return apiFetch("/skills");
}

export function createAdminSkill(name, category = "General") {
  return apiFetch("/admin/skills", {
    method: "POST",
    body: JSON.stringify({ name, category }),
  });
}

export function deleteAdminSkill(skillId) {
  return apiFetch(`/admin/skills/${encodeURIComponent(skillId)}`, {
    method: "DELETE",
  });
}

export function getCompanies(params = {}) {
  const qs = new URLSearchParams();
  if (params.limit != null) qs.set("limit", String(params.limit));
  if (params.q) qs.set("q", params.q);
  const query = qs.toString();
  return apiFetch(`/companies${query ? `?${query}` : ""}`);
}

export function getScraperSchedule() {
  return apiFetch("/admin/scraper-schedule");
}

export function updateScraperSchedule(payload) {
  return apiFetch("/admin/scraper-schedule", {
    method: "PUT",
    body: JSON.stringify(payload),
  });
}

export function editJobListing(jobId, payload) {
  return apiFetch(`/admin/jobs/${encodeURIComponent(jobId)}`, {
    method: "PATCH",
    body: JSON.stringify(payload),
  });
}

export function updateUserRole(userId, role) {
  return apiFetch(`/admin/users/${encodeURIComponent(userId)}/role`, {
    method: "PATCH",
    body: JSON.stringify({ role }),
  });
}

export function deleteAdminUser(userId) {
  return apiFetch(`/admin/users/${encodeURIComponent(userId)}`, {
    method: "DELETE",
  });
}

export function retryRawJob(rawId) {
  return apiFetch(`/admin/raw-jobs/${encodeURIComponent(rawId)}/retry`, {
    method: "POST",
  });
}

export function retryRawJobsBatch({ rawIds = null, statusFilter = null, limit = 100 } = {}) {
  const payload = { limit };
  if (Array.isArray(rawIds) && rawIds.length) {
    payload.raw_ids = rawIds;
  } else if (statusFilter) {
    payload.status_filter = statusFilter;
  }
  return apiFetch("/admin/raw-jobs/retry-batch", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function removeCustomScheduleSource(key) {
  return apiFetch(`/admin/scraper-schedule/sources?key=${encodeURIComponent(key)}`, {
    method: "DELETE",
  });
}
