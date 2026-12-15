/*
 * JobMatch Cambodia Admin Dashboard — Full Job Listing Detail View (EP-08)
 */

import { escapeHtml } from "./api.js";
import { formatJobDescription } from "./job_description_formatter.js";

function resolveLogo(job) {
  const real = String(job?.company_logo_url || "").trim();
  if (real) return real;
  const s = String(job?.source || "").toLowerCase();
  if (s.startsWith("@") || s.includes("telegram")) return "assets/telegram.svg";
  if (s.includes("camhr")) return "https://www.google.com/s2/favicons?domain=camhr.com&sz=128";
  if (s.includes("bongthom")) return "https://www.google.com/s2/favicons?domain=bongthom.com&sz=128";
  if (s.includes("jobify")) return "https://www.google.com/s2/favicons?domain=jobify.works&sz=128";
  if (s.includes("jobnet")) return "https://www.google.com/s2/favicons?domain=jobnet.com.kh&sz=128";
  if (s.includes("linkedin")) return "https://www.google.com/s2/favicons?domain=linkedin.com&sz=128";
  if (s.includes("reliefweb")) return "https://www.google.com/s2/favicons?domain=reliefweb.int&sz=128";
  if (s.includes("cambojob")) return "https://www.google.com/s2/favicons?domain=cambojob.com&sz=128";
  return "";
}

function formatSalary(job) {
  if (job?.salary_min != null) {
    const min = Number(job.salary_min).toLocaleString();
    const max = job.salary_max != null ? Number(job.salary_max).toLocaleString() : "";
    const curr = job.salary_currency || "USD";
    const sym = curr === "USD" ? "$" : `${curr} `;
    const period = job.salary_period ? ` / ${job.salary_period}` : "";
    return max && max !== min ? `${sym}${min} – ${sym}${max}${period}` : `${sym}${min}${period}`;
  }
  return job?.is_negotiable ? "Negotiable" : "Not specified";
}

function formatDate(val) {
  if (!val) return "—";
  return String(val).slice(0, 16).replace("T", " ");
}

export function renderJobDetailView(
  container,
  job,
  { loading = false, onBack, onEditJob, onToggleJob, onDeleteJob, onFilterSkill } = {}
) {
  if (!container || !job) return;
  const logoUrl = resolveLogo(job);
  const abbr = (String(job.company || job.source || "JM").replace(/[^a-zA-Z0-9]/g, "").slice(0, 2) || "JM").toUpperCase();
  const isTrashed = job.status === "expired" && job.is_active === false;
  const isClosed = !isTrashed && (job.status === "closed" || job.is_active === false);
  const statusBadgeCls = isTrashed ? "failed" : isClosed ? "pending" : "active";
  const statusBadgeTxt = isTrashed ? "In Trash" : isClosed ? "Hidden" : "● Active";
  const salaryText = formatSalary(job);
  const extUrl = job.application_url || job.source_url || "";
  const loc = job.normalized_location || job.location || "Cambodia";

  const skills = (job.skills || []).map((s) => (typeof s === "string" ? s : s?.name || "")).filter(Boolean);
  const skillsHtml = skills.length
    ? skills
        .map((sk) => `<button type="button" class="detail-skill-chip" data-detail-skill="${escapeHtml(sk)}">${escapeHtml(sk)}</button>`)
        .join("")
    : `<span class="detail-muted">No normalized skills linked to this vacancy.</span>`;

  const formatted = !loading ? formatJobDescription(job.description, job.title) : null;
  const descBadge =
    formatted && formatted.positionCount > 1
      ? `${formatted.positionCount} Positions · Cleaned`
      : formatted && formatted.rawText
        ? "Structured"
        : "";

  const descriptionHtml = loading
    ? `<div class="skeleton-stack">
         <div class="skeleton-box" style="height:16px;width:92%;"></div>
         <div class="skeleton-box" style="height:16px;width:86%;"></div>
         <div class="skeleton-box" style="height:16px;width:78%;"></div>
         <div class="skeleton-box" style="height:16px;width:64%;"></div>
       </div>`
    : formatted && formatted.rawText
      ? `
        <div id="desc-formatted-view" class="desc-collapse-wrap ${formatted.isLong ? "collapsed" : ""}">
          <div class="desc-collapse-inner">${formatted.html}</div>
          ${
            formatted.isLong
              ? `<div class="desc-collapse-fade"></div>
                 <button type="button" id="desc-expand-btn" class="desc-expand-btn">Show full description ↓</button>`
              : ""
          }
        </div>
        <pre id="desc-raw-view" class="detail-desc-raw hidden">${escapeHtml(formatted.rawText)}</pre>
      `
      : `<p class="detail-muted">No description text stored for this posting. Use "Open Original" to inspect the source listing.</p>`;

  const contactItems = [];
  if (job.apply_email) {
    contactItems.push(`<a class="detail-contact-item" href="mailto:${escapeHtml(job.apply_email)}"><span>Email</span><strong>${escapeHtml(job.apply_email)}</strong></a>`);
  }
  if (job.apply_phone) {
    contactItems.push(`<a class="detail-contact-item" href="tel:${escapeHtml(job.apply_phone)}"><span>Phone</span><strong>${escapeHtml(job.apply_phone)}</strong></a>`);
  }
  if (job.apply_telegram) {
    const tgClean = String(job.apply_telegram).replace(/^@/, "");
    const tgHref = tgClean.startsWith("http") ? tgClean : `https://t.me/${tgClean}`;
    contactItems.push(`<a class="detail-contact-item" href="${escapeHtml(tgHref)}" target="_blank" rel="noopener noreferrer"><span>Telegram</span><strong>${escapeHtml(job.apply_telegram)} ↗</strong></a>`);
  }
  if (extUrl) {
    contactItems.push(`<a class="detail-contact-item" href="${escapeHtml(extUrl)}" target="_blank" rel="noopener noreferrer"><span>Original Post</span><strong>Open Source Link ↗</strong></a>`);
  }

  const confidencePct =
    job.classification_confidence != null ? `${Math.round(Number(job.classification_confidence) * 100)}%` : "—";

  const logoHtml = logoUrl
    ? `<span class="detail-logo-box"><img src="${escapeHtml(logoUrl)}" alt="${escapeHtml(job.company || job.source || "")}" onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" /><span class="detail-logo-fb" style="display:none;">${escapeHtml(abbr)}</span></span>`
    : `<span class="detail-logo-box"><span class="detail-logo-fb">${escapeHtml(abbr)}</span></span>`;

  container.innerHTML = `
    <article class="card job-detail-page">
      <div class="detail-top-bar">
        <button type="button" id="job-detail-back-btn" class="btn-primary-pill">← Back to Job Listings</button>
        <div class="detail-top-actions">
          <button type="button" id="detail-edit-btn" class="job-act-btn">Edit</button>
          <button type="button" id="detail-toggle-btn" class="job-act-btn">${isClosed || isTrashed ? "Restore" : "Hide"}</button>
          <button type="button" id="detail-delete-btn" class="job-act-btn danger">${isTrashed ? "Delete Forever" : "Move to Trash"}</button>
          ${extUrl ? `<a class="btn-primary-pill solid" href="${escapeHtml(extUrl)}" target="_blank" rel="noopener noreferrer">Open Original ↗</a>` : ""}
        </div>
      </div>

      <header class="detail-hero">
        ${logoHtml}
        <div class="detail-hero-main">
          <div class="detail-badges">
            <span class="status-badge ${statusBadgeCls}">${statusBadgeTxt}</span>
            <span class="job-cat-pill">${escapeHtml(job.source || "Job Source")}</span>
            ${job.job_category ? `<span class="job-date-pill">${escapeHtml(job.job_category)}</span>` : ""}
            <span class="job-salary-pill">${escapeHtml(salaryText)}</span>
          </div>
          <h1 class="detail-title">${escapeHtml(job.title || "Untitled Job Listing")}</h1>
          <p class="detail-company-row">
            <strong>${escapeHtml(job.company || "Cambodia Hiring Organization")}</strong>
            <span>·</span>
            <span>${escapeHtml(loc)}</span>
            <span>·</span>
            <span>ID #${escapeHtml(job.id)}</span>
          </p>
        </div>
      </header>

      <div class="detail-grid">
        <div class="detail-main-col">
          <section class="detail-section">
            <div class="detail-sec-head">
              <div class="detail-sec-title-row">
                <h3 class="detail-sec-title">Job Description &amp; Requirements</h3>
                ${descBadge ? `<span class="desc-clean-pill">${escapeHtml(descBadge)}</span>` : ""}
              </div>
              ${
                formatted && formatted.rawText
                  ? `<div class="desc-mode-switch" role="group" aria-label="Description format">
                       <button type="button" class="desc-mode-btn active" data-desc-mode="formatted">Formatted</button>
                       <button type="button" class="desc-mode-btn" data-desc-mode="raw">Raw</button>
                     </div>`
                  : ""
              }
            </div>
            ${descriptionHtml}
          </section>

          <section class="detail-section">
            <h3 class="detail-sec-title">Normalized Skill Tags (${skills.length})</h3>
            <div class="detail-skills-wrap">${skillsHtml}</div>
          </section>
        </div>

        <aside class="detail-side-col">
          <section class="detail-section">
            <h3 class="detail-sec-title">Vacancy Overview</h3>
            <dl class="detail-meta-list">
              <div><dt>Category</dt><dd>${escapeHtml(job.job_category || "General")}${job.job_subcategory ? ` · ${escapeHtml(job.job_subcategory)}` : ""}</dd></div>
              <div><dt>Job Level</dt><dd>${escapeHtml(job.job_level || job.experience_level || "Not specified")}</dd></div>
              <div><dt>Job Type</dt><dd>${escapeHtml(String(job.job_type || "full_time").replace("_", " "))}</dd></div>
              <div><dt>Work Mode</dt><dd>${escapeHtml(job.work_arrangement || "on-site")}</dd></div>
              <div><dt>Salary</dt><dd>${escapeHtml(salaryText)}</dd></div>
              <div><dt>Openings</dt><dd>${escapeHtml(job.openings != null ? job.openings : "1")}</dd></div>
              <div><dt>Deadline</dt><dd>${escapeHtml(job.deadline ? String(job.deadline).slice(0, 10) : "Open until filled")}</dd></div>
              <div><dt>Scraped At</dt><dd>${escapeHtml(formatDate(job.scraped_at || job.created_at))} UTC</dd></div>
            </dl>
          </section>

          <section class="detail-section">
            <h3 class="detail-sec-title">Apply &amp; Contact</h3>
            <div class="detail-contact-list">
              ${contactItems.length ? contactItems.join("") : `<span class="detail-muted">No direct contact info extracted.</span>`}
            </div>
          </section>

          <section class="detail-section">
            <h3 class="detail-sec-title">Pipeline Classification</h3>
            <dl class="detail-meta-list">
              <div><dt>Classifier</dt><dd>${escapeHtml(job.classification_source || "rules")}</dd></div>
              <div><dt>Confidence</dt><dd>${escapeHtml(confidencePct)}</dd></div>
              ${job.raw_title && job.raw_title !== job.title ? `<div><dt>Raw Title</dt><dd>${escapeHtml(job.raw_title)}</dd></div>` : ""}
              ${job.dedup_hash ? `<div><dt>Dedup Hash</dt><dd><code>${escapeHtml(String(job.dedup_hash).slice(0, 14))}…</code></dd></div>` : ""}
            </dl>
          </section>
        </aside>
      </div>
    </article>
  `;

  container.querySelector("#job-detail-back-btn")?.addEventListener("click", () => onBack?.());
  container.querySelector("#detail-edit-btn")?.addEventListener("click", () => onEditJob?.(job));
  container.querySelector("#detail-toggle-btn")?.addEventListener("click", () => onToggleJob?.(job, isClosed || isTrashed));
  container.querySelector("#detail-delete-btn")?.addEventListener("click", () => onDeleteJob?.(job));
  container.querySelectorAll("[data-detail-skill]").forEach((btn) => {
    btn.addEventListener("click", () => onFilterSkill?.(btn.getAttribute("data-detail-skill") || ""));
  });

  // Formatted <-> Raw toggle
  const formattedBox = container.querySelector("#desc-formatted-view");
  const rawBox = container.querySelector("#desc-raw-view");
  container.querySelectorAll("[data-desc-mode]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const mode = btn.getAttribute("data-desc-mode");
      container.querySelectorAll("[data-desc-mode]").forEach((b) => b.classList.toggle("active", b === btn));
      formattedBox?.classList.toggle("hidden", mode === "raw");
      rawBox?.classList.toggle("hidden", mode !== "raw");
    });
  });

  // Multi-position tab switching (e.g. BongThom announcements with multiple roles)
  container.querySelectorAll("[data-pos-tab]").forEach((tab) => {
    tab.addEventListener("click", () => {
      const idx = tab.getAttribute("data-pos-tab");
      container.querySelectorAll("[data-pos-tab]").forEach((t) => {
        const active = t === tab;
        t.classList.toggle("active", active);
        t.setAttribute("aria-selected", active ? "true" : "false");
      });
      container.querySelectorAll("[data-pos-panel]").forEach((panel) => {
        panel.classList.toggle("active", panel.getAttribute("data-pos-panel") === idx);
      });
    });
  });

  // Long description expand / collapse
  const expandBtn = container.querySelector("#desc-expand-btn");
  if (expandBtn && formattedBox) {
    expandBtn.addEventListener("click", () => {
      const isNowCollapsed = formattedBox.classList.toggle("collapsed");
      expandBtn.textContent = isNowCollapsed ? "Show full description ↓" : "Show less ↑";
    });
  }
}
