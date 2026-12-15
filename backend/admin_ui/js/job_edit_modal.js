/*
 * JobMatch Cambodia Admin Dashboard — Frosted-Glass Edit Job Listing Modal (EP-38)
 */

import { escapeHtml } from "./api.js";

export function openJobEditModal(job, { onSave } = {}) {
  if (!job) return;
  document.getElementById("admin-job-edit-overlay")?.remove();

  const overlay = document.createElement("div");
  overlay.id = "admin-job-edit-overlay";
  overlay.className = "confirm-backdrop";
  overlay.setAttribute("role", "dialog");
  overlay.setAttribute("aria-modal", "true");
  overlay.setAttribute("aria-labelledby", "job-edit-modal-title");

  const deadlineVal = job.deadline ? String(job.deadline).slice(0, 10) : "";

  overlay.innerHTML = `
    <form id="job-edit-form" class="job-edit-card">
      <div class="job-edit-head">
        <div>
          <span class="desc-clean-pill">Job #${escapeHtml(job.id)}</span>
          <h3 id="job-edit-modal-title">Edit Job Listing</h3>
        </div>
        <button type="button" id="job-edit-close-btn" class="modal-x-btn" aria-label="Close">×</button>
      </div>

      <div class="job-edit-grid">
        <div class="job-edit-field span-2">
          <label for="je-title">Job Title</label>
          <input id="je-title" type="text" required value="${escapeHtml(job.title || "")}" />
        </div>
        <div class="job-edit-field">
          <label for="je-company">Company</label>
          <input id="je-company" type="text" required value="${escapeHtml(job.company || "")}" />
        </div>
        <div class="job-edit-field">
          <label for="je-location">Location</label>
          <input id="je-location" type="text" value="${escapeHtml(job.normalized_location || job.location || "")}" />
        </div>
        <div class="job-edit-field">
          <label for="je-category">Category</label>
          <input id="je-category" type="text" value="${escapeHtml(job.job_category || "")}" />
        </div>
        <div class="job-edit-field">
          <label for="je-level">Job Level</label>
          <input id="je-level" type="text" value="${escapeHtml(job.job_level || job.experience_level || "")}" placeholder="e.g. Junior, Mid, Senior, Manager" />
        </div>
        <div class="job-edit-field">
          <label for="je-type">Job Type</label>
          <select id="je-type">
            ${["full_time", "part_time", "internship", "contract", "freelance"]
              .map(
                (t) =>
                  `<option value="${t}" ${String(job.job_type || "full_time") === t ? "selected" : ""}>${t.replace("_", " ")}</option>`
              )
              .join("")}
          </select>
        </div>
        <div class="job-edit-field">
          <label for="je-mode">Work Mode</label>
          <select id="je-mode">
            ${["on-site", "hybrid", "remote"]
              .map(
                (m) =>
                  `<option value="${m}" ${String(job.work_arrangement || "on-site") === m ? "selected" : ""}>${m}</option>`
              )
              .join("")}
          </select>
        </div>
        <div class="job-edit-field">
          <label for="je-sal-min">Salary Min (USD)</label>
          <input id="je-sal-min" type="number" min="0" step="50" value="${job.salary_min != null ? escapeHtml(job.salary_min) : ""}" placeholder="Optional" />
        </div>
        <div class="job-edit-field">
          <label for="je-sal-max">Salary Max (USD)</label>
          <input id="je-sal-max" type="number" min="0" step="50" value="${job.salary_max != null ? escapeHtml(job.salary_max) : ""}" placeholder="Optional" />
        </div>
        <div class="job-edit-field">
          <label for="je-deadline">Deadline (YYYY-MM-DD)</label>
          <input id="je-deadline" type="date" value="${escapeHtml(deadlineVal)}" />
        </div>
        <div class="job-edit-field je-check-wrap">
          <label class="je-check-label">
            <input id="je-negotiable" type="checkbox" ${job.is_negotiable ? "checked" : ""} />
            <span>Salary Negotiable</span>
          </label>
        </div>
        <div class="job-edit-field span-2">
          <label for="je-desc">Description</label>
          <textarea id="je-desc" rows="6">${escapeHtml(job.description || "")}</textarea>
        </div>
      </div>

      <div class="job-edit-foot">
        <button type="button" id="job-edit-cancel-btn" class="confirm-btn cancel">Cancel</button>
        <button type="submit" id="job-edit-save-btn" class="confirm-btn primary">Save Changes</button>
      </div>
    </form>
  `;

  document.body.appendChild(overlay);

  const close = () => {
    document.removeEventListener("keydown", onKey);
    overlay.classList.add("closing");
    setTimeout(() => overlay.remove(), 150);
  };

  const onKey = (e) => {
    if (e.key === "Escape") {
      e.preventDefault();
      close();
    }
  };

  document.addEventListener("keydown", onKey);
  overlay.querySelector("#job-edit-close-btn")?.addEventListener("click", close);
  overlay.querySelector("#job-edit-cancel-btn")?.addEventListener("click", close);
  overlay.addEventListener("click", (e) => {
    if (e.target === overlay) close();
  });

  const form = overlay.querySelector("#job-edit-form");
  const saveBtn = overlay.querySelector("#job-edit-save-btn");

  form?.addEventListener("submit", async (e) => {
    e.preventDefault();
    const salMinRaw = overlay.querySelector("#je-sal-min")?.value.trim();
    const salMaxRaw = overlay.querySelector("#je-sal-max")?.value.trim();
    const payload = {
      title: overlay.querySelector("#je-title")?.value.trim(),
      company: overlay.querySelector("#je-company")?.value.trim(),
      location: overlay.querySelector("#je-location")?.value.trim(),
      job_category: overlay.querySelector("#je-category")?.value.trim(),
      job_level: overlay.querySelector("#je-level")?.value.trim(),
      job_type: overlay.querySelector("#je-type")?.value,
      work_arrangement: overlay.querySelector("#je-mode")?.value,
      salary_min: salMinRaw ? Number(salMinRaw) : null,
      salary_max: salMaxRaw ? Number(salMaxRaw) : null,
      is_negotiable: Boolean(overlay.querySelector("#je-negotiable")?.checked),
      deadline: overlay.querySelector("#je-deadline")?.value || "",
      description: overlay.querySelector("#je-desc")?.value || "",
    };

    if (saveBtn) {
      saveBtn.disabled = true;
      saveBtn.textContent = "Saving…";
    }
    try {
      await onSave?.(job.id, payload);
      close();
    } catch {
      if (saveBtn) {
        saveBtn.disabled = false;
        saveBtn.textContent = "Save Changes";
      }
    }
  });
}
