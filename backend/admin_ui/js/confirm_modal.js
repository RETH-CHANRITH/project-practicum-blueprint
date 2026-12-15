/*
 * JobMatch Cambodia Admin Dashboard — Custom Frosted-Glass Confirmation Modal
 * Replaces native browser `window.confirm()` with a smooth, theme-aware dialog.
 */

import { escapeHtml } from "./api.js";

export function openConfirmModal({
  title = "Confirm Action",
  highlight = "",
  message = "Are you sure you want to continue?",
  confirmLabel = "Delete",
  cancelLabel = "Cancel",
  tone = "danger",
} = {}) {
  return new Promise((resolve) => {
    // Remove any existing confirm overlay cleanly
    document.getElementById("admin-confirm-overlay")?.remove();

    const overlay = document.createElement("div");
    overlay.id = "admin-confirm-overlay";
    overlay.className = "confirm-backdrop";
    overlay.setAttribute("role", "dialog");
    overlay.setAttribute("aria-modal", "true");
    overlay.setAttribute("aria-labelledby", "confirm-modal-title");

    const iconSvg =
      tone === "danger"
        ? `<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/><path d="M10 11v6"/><path d="M14 11v6"/><path d="M9 6V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2"/></svg>`
        : `<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>`;

    const highlightHtml = highlight
      ? `<div class="confirm-target-pill">${escapeHtml(highlight)}</div>`
      : "";

    overlay.innerHTML = `
      <div class="confirm-card">
        <div class="confirm-icon-ring ${tone === "danger" ? "danger" : "info"}" aria-hidden="true">
          ${iconSvg}
        </div>
        <h3 id="confirm-modal-title" class="confirm-title">${escapeHtml(title)}</h3>
        ${highlightHtml}
        <p class="confirm-desc">${escapeHtml(message)}</p>
        <div class="confirm-actions">
          <button type="button" id="confirm-cancel-btn" class="confirm-btn cancel">${escapeHtml(cancelLabel)}</button>
          <button type="button" id="confirm-ok-btn" class="confirm-btn ${tone === "danger" ? "danger" : "primary"}">${escapeHtml(confirmLabel)}</button>
        </div>
      </div>
    `;

    document.body.appendChild(overlay);

    const cancelBtn = overlay.querySelector("#confirm-cancel-btn");
    const okBtn = overlay.querySelector("#confirm-ok-btn");

    const close = (result) => {
      document.removeEventListener("keydown", onKeyDown);
      overlay.classList.add("closing");
      setTimeout(() => {
        overlay.remove();
        resolve(result);
      }, 150);
    };

    const onKeyDown = (e) => {
      if (e.key === "Escape") {
        e.preventDefault();
        close(false);
      } else if (e.key === "Enter") {
        e.preventDefault();
        close(true);
      }
    };

    document.addEventListener("keydown", onKeyDown);
    cancelBtn?.addEventListener("click", () => close(false));
    okBtn?.addEventListener("click", () => close(true));
    overlay.addEventListener("click", (e) => {
      if (e.target === overlay) close(false);
    });

    requestAnimationFrame(() => okBtn?.focus());
  });
}
