/*
 * JobMatch Cambodia Admin Dashboard — User Profiles & Catalog Management Views
 */

import { escapeHtml, getApiBase } from "./api.js";
import { animateDynamicPillCounts, renderDynamicCountBadge } from "./pill_counter.js";

const ROLE_COLORS = {
  admin: "#7c3aed",
  user: "#2563eb",
};

export function renderUsersView(
  container,
  userData,
  roleFilter,
  onRoleChange,
  { currentUserId = null, onToggleUserRole = null, onDeleteUser = null } = {}
) {
  if (!container) return;
  const items = userData?.items || [];
  const total = Number(userData?.total || items.length);
  const candidates = Number(userData?.candidates || 0);
  const admins = Number(userData?.admins || 0);
  const withSkills = items.filter((u) => (u.skills || []).length > 0).length;
  const denom = Math.max(1, total);

  const pills = [
    { role: "", label: "All", count: total },
    { role: "user", label: "Candidates", count: candidates },
    { role: "admin", label: "Admins", count: admins },
  ]
    .map(
      (item) =>
        `<button type="button" class="filter-pill ${roleFilter === item.role ? "active" : ""}" data-role-pill="${escapeHtml(item.role)}"><span class="filter-pill-label">${escapeHtml(item.label)}</span>${renderDynamicCountBadge(`users:${item.role || "all"}`, item.count)}</button>`
    )
    .join("");

  const cards = items
    .map((u) => {
      const name = u.full_name || (u.email || "User").split("@")[0];
      const initials = name.slice(0, 2).toUpperCase();
      const color = ROLE_COLORS[u.role] || "#2563eb";
      const rawAvatar = String(u.avatar_url || "").trim();
      const resolvedAvatar = rawAvatar
        ? rawAvatar.startsWith("http://") || rawAvatar.startsWith("https://") || rawAvatar.startsWith("data:")
          ? rawAvatar
          : `${getApiBase()}${rawAvatar.startsWith("/") ? "" : "/"}${rawAvatar}`
        : "";
      const avatarHtml = resolvedAvatar
        ? `<span class="source-avatar" style="background:${color};width:42px;height:42px;font-size:13px;overflow:hidden;padding:0;border:2px solid #ffffff;box-shadow:0 3px 10px rgba(15,23,42,0.12);"><img src="${escapeHtml(resolvedAvatar)}" alt="${escapeHtml(name)}" referrerpolicy="no-referrer" loading="lazy" style="width:100%;height:100%;object-fit:cover;display:block;" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" /><span style="display:none;width:100%;height:100%;align-items:center;justify-content:center;">${escapeHtml(initials)}</span></span>`
        : `<span class="source-avatar" style="background:${color};width:42px;height:42px;font-size:13px;">${escapeHtml(initials)}</span>`;
      const skillsHtml = (u.skills || []).length
        ? u.skills.slice(0, 6).map((s) => `<span class="job-cat-pill">${escapeHtml(s)}</span>`).join("")
        : `<span style="font-size:11.5px;color:var(--text-muted);">No skills added yet</span>`;
      const extraSkills = (u.skills || []).length > 6 ? `<span class="job-date-pill">+${u.skills.length - 6}</span>` : "";
      const roleMeta = [u.preferred_role, u.preferred_location, u.experience_level].filter(Boolean).join(" · ") || "Profile incomplete";
      const isSelf = currentUserId != null && Number(u.id) === Number(currentUserId);
      const nextRole = u.role === "admin" ? "user" : "admin";
      const actionsHtml = isSelf
        ? `<div class="user-card-foot"><span class="desc-clean-pill">Current Session (You)</span></div>`
        : `
          <div class="user-card-foot">
            <span class="user-id-muted">ID #${escapeHtml(u.id)}</span>
            <div class="user-card-actions">
              <button type="button" class="job-act-btn" data-user-role-id="${escapeHtml(u.id)}" data-user-next-role="${nextRole}" data-user-label="${escapeHtml(name)}">${u.role === "admin" ? "Make Candidate" : "Make Admin"}</button>
              <button type="button" class="job-act-btn danger" data-delete-user-id="${escapeHtml(u.id)}" data-user-label="${escapeHtml(name)}">Delete</button>
            </div>
          </div>
        `;
      return `
        <article class="user-card" style="--src-color:${color};">
          <div class="user-card-head">
            <div style="display:flex;align-items:center;gap:12px;min-width:0;">
              ${avatarHtml}
              <div style="min-width:0;">
                <div class="raw-source-name">${escapeHtml(name)}</div>
                <div style="font-size:11.5px;color:var(--text-muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">${escapeHtml(u.email || u.phone_number || "No contact")}</div>
              </div>
            </div>
            <div style="display:flex;align-items:center;gap:6px;flex-shrink:0;">
              <span class="job-date-pill">${escapeHtml(u.auth_provider || "email")}</span>
              <span class="status-badge ${u.role === "admin" ? "duplicate" : "processed"}">${escapeHtml(u.role)}</span>
            </div>
          </div>
          <div style="font-size:12px;color:var(--text-secondary);">${escapeHtml(roleMeta)}</div>
          <div class="job-card-tags">${skillsHtml}${extraSkills}</div>
          ${actionsHtml}
        </article>
      `;
    })
    .join("");

  container.innerHTML = `
    <article class="card">
      <div class="card-header">
        <div>
          <h2 class="card-title-xl">User Profiles</h2>
          <p style="margin:4px 0 0;font-size:13px;color:var(--text-secondary);">Strictly 2-role directory (<strong>user</strong> &amp; <strong>admin</strong>) · manage roles or remove test accounts (no password hashes exposed)</p>
        </div>
      </div>

      <div class="jobs-kpi-strip">
        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot blue"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/></svg></span>
              <div><div class="kpi-mini-val">${total}</div><div class="kpi-mini-label">Total Accounts</div></div>
            </div>
            <span class="kpi-pct-pill">100%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:100%;background:#2563eb;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot green"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="8" r="4"/><path d="M4 20c0-4 4-6 8-6s8 2 8 6"/></svg></span>
              <div><div class="kpi-mini-val">${candidates}</div><div class="kpi-mini-label">Candidates</div></div>
            </div>
            <span class="kpi-pct-pill">${Math.round((candidates / denom) * 100)}%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${Math.round((candidates / denom) * 100)}%;background:#10b981;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot violet"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 2 4 5v6c0 5 3.5 9.5 8 11 4.5-1.5 8-6 8-11V5l-8-3z"/></svg></span>
              <div><div class="kpi-mini-val">${admins}</div><div class="kpi-mini-label">Admins</div></div>
            </div>
            <span class="kpi-pct-pill">${Math.round((admins / denom) * 100)}%</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${Math.round((admins / denom) * 100)}%;background:#7c3aed;"></div></div>
        </div>

        <div class="kpi-mini">
          <div class="kpi-mini-top">
            <div class="kpi-mini-left">
              <span class="kpi-icon-dot amber"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M20.59 13.41 13.42 20.58a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82z"/><line x1="7" y1="7" x2="7.01" y2="7"/></svg></span>
              <div><div class="kpi-mini-val">${withSkills}</div><div class="kpi-mini-label">With Skills</div></div>
            </div>
            <span class="kpi-pct-pill">Ready</span>
          </div>
          <div class="kpi-bar"><div class="kpi-bar-fill" style="width:${Math.round((withSkills / denom) * 100)}%;background:#f59e0b;"></div></div>
        </div>
      </div>

      <div class="filter-pills-row">${pills}</div>

      <div class="raw-cards-grid">
        ${cards || `<p style="color:var(--text-muted);font-size:13px;padding:12px;">No users match this filter.</p>`}
      </div>
    </article>
  `;

  container.querySelectorAll("[data-role-pill]").forEach((btn) => {
    btn.addEventListener("click", () => onRoleChange(btn.getAttribute("data-role-pill") || ""));
  });
  animateDynamicPillCounts(container);
  if (typeof onToggleUserRole === "function") {
    container.querySelectorAll("[data-user-role-id]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const id = Number(btn.getAttribute("data-user-role-id"));
        const nextRole = btn.getAttribute("data-user-next-role");
        const label = btn.getAttribute("data-user-label") || `User #${id}`;
        if (id && nextRole) onToggleUserRole({ id, nextRole, label });
      });
    });
  }
  if (typeof onDeleteUser === "function") {
    container.querySelectorAll("[data-delete-user-id]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const id = Number(btn.getAttribute("data-delete-user-id"));
        const label = btn.getAttribute("data-user-label") || `User #${id}`;
        if (id) onDeleteUser({ id, label });
      });
    });
  }
}

const KNOWN_COMPANY_DOMAINS = [
  ["aba bank", "ababank.com"],
  ["acleda", "acledabank.com.kh"],
  ["wing", "wingbank.com.kh"],
  ["smart axiata", "smart.com.kh"],
  ["cellcard", "cellcard.com.kh"],
  ["metfone", "metfone.com.kh"],
  ["maersk", "maersk.com"],
  ["byd", "byd.com"],
  ["actionaid", "actionaid.org"],
  ["ajinomoto", "ajinomoto.com"],
  ["aupp", "aupp.edu.kh"],
  ["borey peng huoth", "boreypenghuoth.com"],
  ["lolc", "lolc.com.kh"],
  ["ppc bank", "ppcbank.com.kh"],
  ["ppcbank", "ppcbank.com.kh"],
  ["canadia", "canadiabank.com.kh"],
  ["chip mong", "chipmong.com"],
  ["prince bank", "princebank.com.kh"],
  ["sathapana", "sathapana.com.kh"],
  ["vattanac", "vattanacbank.com"],
  ["grab", "grab.com"],
  ["foodpanda", "foodpanda.com.kh"],
  ["ezecom", "ezecom.com.kh"],
  ["bvm", "bvmpetroleum.com"],
  ["bangkok insurance", "bangkokinsurance.com"],
  ["fortek", "fortek.com"],
  ["capred", "capred.org"],
  ["amret", "amret.com.kh"],
  ["prasac", "prasac.com.kh"],
  ["hattha", "hatthabank.com"],
];

const PALETTE = ["#2563eb", "#7c3aed", "#059669", "#0284c7", "#ea580c", "#db2777", "#4f46e5", "#0d9488"];

function hashColor(name) {
  let h = 0;
  const s = String(name || "");
  for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0;
  return PALETTE[h % PALETTE.length];
}

function resolveCompanyBrand(company) {
  const name = String(company?.name || "").trim();
  const low = name.toLowerCase();
  const color = hashColor(name);
  const words = name.replace(/[^\p{L}\p{N}\s]/gu, "").trim().split(/\s+/).filter(Boolean);
  const abbr = words.length >= 2
    ? (words[0][0] + words[1][0]).toUpperCase()
    : (name.slice(0, 2) || "CO").toUpperCase();

  let logoUrl = String(company?.logo_url || "").trim();
  let domain = "";

  const rawSite = String(company?.website || "").trim();
  if (rawSite) {
    try {
      domain = new URL(rawSite.startsWith("http") ? rawSite : `https://${rawSite}`).hostname.replace(/^www\./, "");
    } catch {
      domain = "";
    }
  }
  if (!domain) {
    for (const [needle, dom] of KNOWN_COMPANY_DOMAINS) {
      if (low.includes(needle)) {
        domain = dom;
        break;
      }
    }
  }
  if (!logoUrl && domain) {
    logoUrl = `https://www.google.com/s2/favicons?domain=${encodeURIComponent(domain)}&sz=128`;
  }
  return { abbr, color, domain, logoUrl };
}

function renderCompanyLogo(company, size = 40) {
  const brand = resolveCompanyBrand(company);
  const inner = brand.logoUrl
    ? `<img src="${escapeHtml(brand.logoUrl)}" alt="${escapeHtml(company?.name || "")}" class="source-logo-img" loading="lazy" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" /><span class="source-logo-fallback" style="display:none;background:${brand.color};">${escapeHtml(brand.abbr)}</span>`
    : `<span class="source-logo-fallback" style="background:${brand.color};">${escapeHtml(brand.abbr)}</span>`;
  return {
    color: brand.color,
    domain: brand.domain,
    html: `<span class="source-logo-box" style="width:${size}px;height:${size}px;border-radius:12px;padding:5px;">${inner}</span>`,
  };
}

const COMPANIES_PAGE_SIZE = 15;

export function renderCatalogView(
  container,
  skills,
  companies,
  activeTab,
  companyState,
  onTabChange,
  onCompanyStateChange,
  onAddSkill,
  onDeleteSkill = null
) {
  if (!container) return;
  const skillList = skills || [];
  const allCompanies = [...(companies || [])].sort((a, b) => {
    const diff = Number(b.active_jobs_count || 0) - Number(a.active_jobs_count || 0);
    if (diff !== 0) return diff;
    return String(a.name || "").localeCompare(String(b.name || ""));
  });

  const grouped = {};
  for (const s of skillList) {
    const cat = s.category || "General";
    grouped[cat] = grouped[cat] || [];
    grouped[cat].push(s);
  }
  const catNames = Object.keys(grouped).sort();

  const skillsBody = `
    <form id="add-skill-form" class="catalog-add-form">
      <input id="new-skill-name" type="text" required placeholder="New skill name (e.g. FastAPI)" />
      <input id="new-skill-category" type="text" list="skill-cat-list" placeholder="Category (e.g. Backend)" />
      <datalist id="skill-cat-list">${catNames.map((c) => `<option value="${escapeHtml(c)}"></option>`).join("")}</datalist>
      <button type="submit" class="btn-primary-pill solid">+ Add Skill</button>
    </form>
    <div class="skills-cards-grid" style="margin-top:14px;">
      ${catNames
        .map((cat) => {
          const color = hashColor(cat);
          const count = grouped[cat].length;
          return `
            <div class="skill-group-card" style="--src-color:${color};">
              <div style="display:flex;justify-content:space-between;align-items:center;gap:10px;">
                <div style="display:flex;align-items:center;gap:10px;min-width:0;">
                  <span class="skill-cat-icon" style="background:${color}18;color:${color};">
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M20.59 13.41 13.42 20.58a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82z"/><line x1="7" y1="7" x2="7.01" y2="7"/></svg>
                  </span>
                  <strong style="font-size:14.5px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">${escapeHtml(cat)}</strong>
                </div>
                <span class="job-date-pill">${count} ${count === 1 ? "tag" : "tags"}</span>
              </div>
              <div class="job-card-tags" style="margin-top:2px;">
                ${grouped[cat]
                  .map(
                    (sk) => `
                      <span class="job-cat-pill skill-pill-removable">
                        <span>${escapeHtml(sk.name)}</span>
                        <button type="button" class="skill-pill-del-btn" data-delete-skill-id="${escapeHtml(sk.id)}" data-delete-skill-name="${escapeHtml(sk.name)}" title="Delete ${escapeHtml(sk.name)}" aria-label="Delete ${escapeHtml(sk.name)}">×</button>
                      </span>
                    `
                  )
                  .join("")}
              </div>
            </div>
          `;
        })
        .join("") || `<p style="color:var(--text-muted);font-size:13px;">No normalized skills yet.</p>`}
    </div>
  `;

  const searchTerm = (companyState?.search || "").trim().toLowerCase();
  const filteredCompanies = allCompanies.filter((c) => {
    if (!searchTerm) return true;
    return (
      String(c.name || "").toLowerCase().includes(searchTerm) ||
      String(c.industry || "").toLowerCase().includes(searchTerm)
    );
  });
  const totalPages = Math.max(1, Math.ceil(filteredCompanies.length / COMPANIES_PAGE_SIZE));
  const currentPage = Math.min(totalPages, Math.max(1, Number(companyState?.page || 1)));
  const startIdx = (currentPage - 1) * COMPANIES_PAGE_SIZE;
  const pageCompanies = filteredCompanies.slice(startIdx, startIdx + COMPANIES_PAGE_SIZE);
  const swipeDir = companyState?.swipeDir || "";

  const companiesBody = `
    <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap;margin-bottom:12px;">
      <div class="search-pill" style="box-shadow:none;">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#64748b" stroke-width="2.2"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
        <input id="companies-search-input" type="search" placeholder="Search company or industry…" value="${escapeHtml(companyState?.search || "")}" style="width:220px;" />
      </div>
      <span style="font-size:12px;color:var(--text-muted);font-weight:600;">Sorted by active jobs · ${filteredCompanies.length} companies</span>
    </div>

    <div class="jobs-cards-grid swipe-stage ${swipeDir ? `swipe-${swipeDir}` : ""}">
      ${pageCompanies
        .map((c) => {
          const activeCount = Number(c.active_jobs_count || 0);
          const logo = renderCompanyLogo(c, 40);
          return `
            <div class="job-card" style="--src-color:${logo.color};">
              <div style="display:flex;justify-content:space-between;align-items:center;gap:10px;">
                <div style="display:flex;align-items:center;gap:11px;min-width:0;">
                  ${logo.html}
                  <div style="min-width:0;">
                    <div class="source-card-title" title="${escapeHtml(c.name)}">${escapeHtml(c.name)}</div>
                    <div class="source-card-domain">${escapeHtml(c.industry || logo.domain || "General")}</div>
                  </div>
                </div>
                <span class="status-badge ${c.is_verified ? "active" : "standby"}">${c.is_verified ? "Verified" : "Resolved"}</span>
              </div>
              <div class="job-card-footer">
                <span style="font-size:12px;color:${activeCount > 0 ? "#047857" : "var(--text-secondary)"};font-weight:700;">${activeCount} active ${activeCount === 1 ? "job" : "jobs"}</span>
                <span class="job-date-pill">#${escapeHtml(c.id)}</span>
              </div>
            </div>
          `;
        })
        .join("") || `<p style="color:var(--text-muted);font-size:13px;">No matching companies.</p>`}
    </div>

    <div class="pagination-bar">
      <span>Showing ${filteredCompanies.length ? startIdx + 1 : 0}–${Math.min(startIdx + COMPANIES_PAGE_SIZE, filteredCompanies.length)} of ${filteredCompanies.length}</span>
      <div class="page-btns">
        <button type="button" class="page-btn" id="comp-prev-btn" ${currentPage <= 1 ? "disabled" : ""}>← Prev</button>
        <span style="font-weight:700;">Page ${currentPage} / ${totalPages}</span>
        <button type="button" class="page-btn" id="comp-next-btn" ${currentPage >= totalPages ? "disabled" : ""}>Next →</button>
      </div>
    </div>
  `;

  container.innerHTML = `
    <article class="card">
      <div class="card-header">
        <div>
          <h2 class="card-title-xl">Skills &amp; Companies Catalog</h2>
          <p style="margin:4px 0 0;font-size:13px;color:var(--text-secondary);">Manage normalized Skill tags (<code>EP-34</code> / <code>EP-37</code>) and inspect resolved hiring Companies with real logos</p>
        </div>
        <div class="env-segment" style="min-width:260px;">
          <button type="button" class="env-btn ${activeTab === "skills" ? "active" : ""}" data-cat-tab="skills">Skills (${skillList.length})</button>
          <button type="button" class="env-btn ${activeTab === "companies" ? "active" : ""}" data-cat-tab="companies">Companies (${allCompanies.length})</button>
        </div>
      </div>
      ${activeTab === "skills" ? skillsBody : companiesBody}
    </article>
  `;

  container.querySelectorAll("[data-cat-tab]").forEach((btn) => {
    btn.addEventListener("click", () => onTabChange(btn.getAttribute("data-cat-tab")));
  });

  const form = container.querySelector("#add-skill-form");
  if (form) {
    form.addEventListener("submit", async (e) => {
      e.preventDefault();
      const name = form.querySelector("#new-skill-name").value.trim();
      const category = form.querySelector("#new-skill-category").value.trim() || "General";
      if (name) await onAddSkill(name, category);
    });
  }

  if (typeof onDeleteSkill === "function") {
    container.querySelectorAll("[data-delete-skill-id]").forEach((btn) => {
      btn.addEventListener("click", async () => {
        const id = Number(btn.getAttribute("data-delete-skill-id"));
        const name = btn.getAttribute("data-delete-skill-name") || "this skill";
        if (id) await onDeleteSkill({ id, name });
      });
    });
  }

  const cSearch = container.querySelector("#companies-search-input");
  if (cSearch) {
    cSearch.addEventListener("change", () =>
      onCompanyStateChange({ search: cSearch.value.trim(), page: 1, swipeDir: "" })
    );
  }
  const cPrev = container.querySelector("#comp-prev-btn");
  const cNext = container.querySelector("#comp-next-btn");
  if (cPrev) cPrev.addEventListener("click", () => onCompanyStateChange({ ...companyState, page: currentPage - 1, swipeDir: "prev" }));
  if (cNext) cNext.addEventListener("click", () => onCompanyStateChange({ ...companyState, page: currentPage + 1, swipeDir: "next" }));
}
