/*
 * JobMatch Cambodia Admin Dashboard — Dynamic 60fps Animated Pill Counter Helper
 */

const _prevPillCounts = {};

/**
 * Render an inline count badge span carrying `data-from` / `data-to` for smooth
 * 60fps easing whenever a pill or tab counter changes dynamically.
 */
export function renderDynamicCountBadge(cacheKey, nextValue, className = "filter-pill-count") {
  const val = Number.isFinite(Number(nextValue)) ? Number(nextValue) : 0;
  const prevVal = Object.prototype.hasOwnProperty.call(_prevPillCounts, cacheKey)
    ? Number(_prevPillCounts[cacheKey])
    : val;
  _prevPillCounts[cacheKey] = val;
  return `<span class="${className}" data-from="${prevVal}" data-to="${val}">${prevVal.toLocaleString()}</span>`;
}

/**
 * Animate every dynamic count badge inside `container` whose value changed
 * since the previous render (60fps easeOutCubic + subtle glow pulse).
 */
export function animateDynamicPillCounts(container) {
  if (!container) return;
  const nodes = container.querySelectorAll("[data-from][data-to]");
  const reduceMotion = window.matchMedia?.("(prefers-reduced-motion: reduce)")?.matches;
  nodes.forEach((el) => {
    const from = Number(el.getAttribute("data-from") || 0);
    const to = Number(el.getAttribute("data-to") || 0);
    if (!Number.isFinite(from) || !Number.isFinite(to) || from === to) {
      el.textContent = to.toLocaleString();
      return;
    }
    if (reduceMotion) {
      el.textContent = to.toLocaleString();
      return;
    }
    const pill = el.closest(".filter-pill, .env-btn, .sf-src-pill");
    if (pill) {
      pill.classList.remove("pill-bump-up", "pill-bump-down");
      void pill.offsetWidth;
      pill.classList.add(to > from ? "pill-bump-up" : "pill-bump-down");
    }
    const duration = 420;
    const start = performance.now();
    const tick = (now) => {
      const t = Math.min(1, (now - start) / duration);
      const eased = 1 - Math.pow(1 - t, 3);
      const cur = Math.round(from + (to - from) * eased);
      el.textContent = cur.toLocaleString();
      if (t < 1) {
        requestAnimationFrame(tick);
      } else {
        el.textContent = to.toLocaleString();
      }
    };
    requestAnimationFrame(tick);
  });
}
