/*
 * JobMatch Cambodia Admin Dashboard — Dynamic Light / Dark Theme Controller
 * Supports OS preference, persistence, and smooth radial right-to-left reveal transition.
 */

const THEME_STORAGE_KEY = "jobmatch_admin_theme";

const SUN_ICON = `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2"/><path d="M12 20v2"/><path d="m4.93 4.93 1.41 1.41"/><path d="m17.66 17.66 1.41 1.41"/><path d="M2 12h2"/><path d="M20 12h2"/><path d="m6.34 17.66-1.41 1.41"/><path d="m19.07 4.93-1.41 1.41"/></svg>`;
const MOON_ICON = `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z"/></svg>`;

function getPreferredTheme() {
  const saved = localStorage.getItem(THEME_STORAGE_KEY);
  if (saved === "dark" || saved === "light") return saved;
  return window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches
    ? "dark"
    : "light";
}

function applyTheme(theme, toggleBtn) {
  document.documentElement.setAttribute("data-theme", theme);
  if (toggleBtn) {
    const isDark = theme === "dark";
    toggleBtn.innerHTML = isDark ? SUN_ICON : MOON_ICON;
    toggleBtn.title = isDark ? "Switch to Light Mode" : "Switch to Dark Mode";
    toggleBtn.setAttribute("aria-label", toggleBtn.title);
    toggleBtn.setAttribute("aria-pressed", String(isDark));
  }
}

export function initThemeController(buttonId = "theme-toggle-btn") {
  const btn = document.getElementById(buttonId);
  let current = getPreferredTheme();
  applyTheme(current, btn);

  // Subtle GPU-accelerated parallax on the Dark Mode Earth globe
  const earthStage = document.getElementById("earth-globe-stage");
  const reduceMotionPref = window.matchMedia?.("(prefers-reduced-motion: reduce)")?.matches;
  if (earthStage && !reduceMotionPref) {
    let rafId = 0;
    let targetX = 0;
    let targetY = 0;
    window.addEventListener(
      "pointermove",
      (e) => {
        if (document.documentElement.getAttribute("data-theme") !== "dark") return;
        targetX = ((e.clientX / Math.max(1, window.innerWidth)) - 0.5) * -22;
        targetY = ((e.clientY / Math.max(1, window.innerHeight)) - 0.5) * -16;
        if (!rafId) {
          rafId = requestAnimationFrame(() => {
            earthStage.style.setProperty("--earth-px", `${targetX.toFixed(1)}px`);
            earthStage.style.setProperty("--earth-py", `${targetY.toFixed(1)}px`);
            rafId = 0;
          });
        }
      },
      { passive: true }
    );
  }

  // Follow OS/device theme live if user hasn't manually overridden
  if (window.matchMedia) {
    const mq = window.matchMedia("(prefers-color-scheme: dark)");
    mq.addEventListener?.("change", (e) => {
      if (!localStorage.getItem(THEME_STORAGE_KEY)) {
        current = e.matches ? "dark" : "light";
        applyTheme(current, btn);
      }
    });
  }

  if (!btn) return;

  btn.addEventListener("click", (event) => {
    const next = current === "dark" ? "light" : "dark";
    current = next;
    localStorage.setItem(THEME_STORAGE_KEY, next);

    const reduceMotion = window.matchMedia?.("(prefers-reduced-motion: reduce)")?.matches;
    if (!document.startViewTransition || reduceMotion) {
      document.documentElement.classList.add("theme-fallback-anim");
      applyTheme(next, btn);
      setTimeout(() => document.documentElement.classList.remove("theme-fallback-anim"), 380);
      return;
    }

    // Anchor circular zoom-out reveal at the right-side theme button and sweep across to the left
    const rect = btn.getBoundingClientRect();
    const x = event.clientX || rect.left + rect.width / 2;
    const y = event.clientY || rect.top + rect.height / 2;
    const endRadius = Math.hypot(
      Math.max(x, window.innerWidth - x),
      Math.max(y, window.innerHeight - y)
    );

    const transition = document.startViewTransition(() => {
      applyTheme(next, btn);
    });

    transition.ready.then(() => {
      document.documentElement.animate(
        {
          clipPath: [
            `circle(0px at ${x}px ${y}px)`,
            `circle(${endRadius}px at ${x}px ${y}px)`,
          ],
        },
        {
          duration: 560,
          easing: "cubic-bezier(0.22, 1, 0.36, 1)",
          pseudoElement: "::view-transition-new(root)",
        }
      );
    });
  });
}
