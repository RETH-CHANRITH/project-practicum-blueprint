/*
 * JobMatch Cambodia Admin Dashboard — Deep-Space Milky Way Starfield Canvas
 * Renders a realistic Google Earth-style dense starfield + diagonal Milky Way band
 * behind the spinning Earth in Dark Mode. Zero mouse listeners; auto-pauses in Light Mode.
 */

function createRng(seed = 42071) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

function gaussianRand(rng) {
  const u = Math.max(1e-6, rng());
  const v = rng();
  return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v);
}

const STAR_COLORS = [
  [255, 255, 255], // crisp white
  [235, 244, 255], // cool white
  [202, 224, 255], // ice blue
  [175, 208, 255], // blue-white
  [255, 241, 224], // warm cream
  [255, 222, 188], // soft amber
];

export function initStarfield(canvasId = "earth-starfield-canvas") {
  const canvas = document.getElementById(canvasId);
  if (!canvas || !canvas.getContext) return;
  const ctx = canvas.getContext("2d", { alpha: true });
  if (!ctx) return;

  const reduceMotion = () =>
    Boolean(window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches);

  let width = 0;
  let height = 0;
  let dpr = 1;
  let baseLayer = null;
  let twinklers = [];
  let rafId = null;

  function buildScene() {
    width = window.innerWidth || 1440;
    height = window.innerHeight || 900;
    dpr = Math.min(window.devicePixelRatio || 1, 2);

    canvas.width = Math.floor(width * dpr);
    canvas.height = Math.floor(height * dpr);
    canvas.style.width = `${width}px`;
    canvas.style.height = `${height}px`;

    // Pre-render dense static starfield + Milky Way onto an offscreen canvas for 60fps zero-cost compositing
    baseLayer = document.createElement("canvas");
    baseLayer.width = canvas.width;
    baseLayer.height = canvas.height;
    const bctx = baseLayer.getContext("2d");
    bctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const rng = createRng(918273);

    // 1. Subtle Milky Way diagonal cosmic dust band (upper-left -> lower-right, Google Earth style)
    bctx.save();
    bctx.translate(width * 0.5, height * 0.5);
    bctx.rotate(-0.46); // ~ -26 deg diagonal sweep across sky
    const bandLen = Math.hypot(width, height) * 1.15;
    const bandThickness = Math.min(width, height) * 0.34;

    const nebulaGrad = bctx.createLinearGradient(0, -bandThickness, 0, bandThickness);
    nebulaGrad.addColorStop(0, "rgba(18, 28, 52, 0)");
    nebulaGrad.addColorStop(0.28, "rgba(38, 48, 76, 0.14)");
    nebulaGrad.addColorStop(0.45, "rgba(74, 82, 114, 0.2)");
    nebulaGrad.addColorStop(0.55, "rgba(92, 86, 110, 0.18)");
    nebulaGrad.addColorStop(0.74, "rgba(32, 42, 68, 0.11)");
    nebulaGrad.addColorStop(1, "rgba(12, 18, 36, 0)");
    bctx.fillStyle = nebulaGrad;
    bctx.fillRect(-bandLen / 2, -bandThickness, bandLen, bandThickness * 2);

    // Subtle organic brighter patches along the Milky Way core
    for (let i = 0; i < 14; i += 1) {
      const px = (rng() - 0.5) * bandLen * 0.88;
      const py = gaussianRand(rng) * bandThickness * 0.22;
      const rad = 70 + rng() * 140;
      const patch = bctx.createRadialGradient(px, py, 0, px, py, rad);
      const warm = rng() > 0.5;
      patch.addColorStop(0, warm ? "rgba(148, 134, 152, 0.085)" : "rgba(116, 146, 196, 0.085)");
      patch.addColorStop(1, "rgba(0, 0, 0, 0)");
      bctx.fillStyle = patch;
      bctx.beginPath();
      bctx.arc(px, py, rad, 0, Math.PI * 2);
      bctx.fill();
    }

    // 2. Dense Milky Way fine star-dust (~1,050 powdery pinpoint stars concentrated along the band)
    const mwCount = Math.min(1300, Math.max(750, Math.floor((width * height) / 1150)));
    for (let i = 0; i < mwCount; i += 1) {
      const x = (rng() - 0.5) * bandLen;
      const y = gaussianRand(rng) * bandThickness * 0.36;
      const r = 0.35 + Math.pow(rng(), 3.2) * 1.1;
      const alpha = 0.18 + Math.pow(rng(), 2.0) * 0.68;
      const [cr, cg, cb] = STAR_COLORS[Math.floor(rng() * STAR_COLORS.length)];
      bctx.fillStyle = `rgba(${cr},${cg},${cb},${alpha.toFixed(3)})`;
      bctx.beginPath();
      bctx.arc(x, y, r, 0, Math.PI * 2);
      bctx.fill();
    }
    bctx.restore();

    // 3. Full-sky deep-space background stars (~1,200 crisp stars across entire sky)
    const fieldCount = Math.min(1500, Math.max(850, Math.floor((width * height) / 1000)));
    for (let i = 0; i < fieldCount; i += 1) {
      const x = rng() * width;
      const y = rng() * height;
      const mag = rng();
      const r = mag > 0.96 ? 1.2 + rng() * 0.55 : mag > 0.8 ? 0.8 + rng() * 0.35 : 0.4 + rng() * 0.4;
      const alpha = mag > 0.96 ? 0.78 + rng() * 0.22 : 0.22 + rng() * 0.58;
      const [cr, cg, cb] = STAR_COLORS[Math.floor(rng() * STAR_COLORS.length)];
      bctx.fillStyle = `rgba(${cr},${cg},${cb},${alpha.toFixed(3)})`;
      bctx.beginPath();
      bctx.arc(x, y, r, 0, Math.PI * 2);
      bctx.fill();
    }

    // 4. ~32 hero bright stars with subtle soft optical halo (pure space realism)
    for (let i = 0; i < 32; i += 1) {
      const x = rng() * width;
      const y = rng() * height;
      const coreR = 1.15 + rng() * 0.75;
      const haloR = coreR * (4.2 + rng() * 3.0);
      const [cr, cg, cb] = STAR_COLORS[Math.floor(rng() * STAR_COLORS.length)];

      const glow = bctx.createRadialGradient(x, y, 0, x, y, haloR);
      glow.addColorStop(0, `rgba(${cr},${cg},${cb},0.88)`);
      glow.addColorStop(0.28, `rgba(${cr},${cg},${cb},0.28)`);
      glow.addColorStop(1, `rgba(${cr},${cg},${cb},0)`);
      bctx.fillStyle = glow;
      bctx.beginPath();
      bctx.arc(x, y, haloR, 0, Math.PI * 2);
      bctx.fill();

      bctx.fillStyle = `rgba(255,255,255,0.95)`;
      bctx.beginPath();
      bctx.arc(x, y, coreR, 0, Math.PI * 2);
      bctx.fill();
    }

    // 5. Select ~95 twinkling overlay stars (lightweight gentle shimmer)
    twinklers = [];
    for (let i = 0; i < 95; i += 1) {
      const [cr, cg, cb] = STAR_COLORS[Math.floor(rng() * STAR_COLORS.length)];
      twinklers.push({
        x: rng() * width,
        y: rng() * height,
        r: 0.75 + rng() * 1.1,
        baseAlpha: 0.25 + rng() * 0.45,
        amp: 0.25 + rng() * 0.45,
        speed: 0.0007 + rng() * 0.0018,
        phase: rng() * Math.PI * 2,
        color: `${cr},${cg},${cb}`,
      });
    }

    drawFrame(0);
  }

  function drawFrame(now) {
    if (!baseLayer) return;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    ctx.drawImage(baseLayer, 0, 0);

    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    for (let i = 0; i < twinklers.length; i += 1) {
      const st = twinklers[i];
      const wave = 0.5 + 0.5 * Math.sin(now * st.speed + st.phase);
      const alpha = Math.min(1, st.baseAlpha + st.amp * wave);
      ctx.fillStyle = `rgba(${st.color},${alpha.toFixed(3)})`;
      ctx.beginPath();
      ctx.arc(st.x, st.y, st.r * (0.85 + 0.3 * wave), 0, Math.PI * 2);
      ctx.fill();
    }
  }

  function isDarkActive() {
    return document.documentElement.getAttribute("data-theme") === "dark";
  }

  function isTransitioning() {
    return document.documentElement.classList.contains("theme-transitioning");
  }

  function loop(now) {
    if (!isDarkActive() || document.hidden || reduceMotion() || isTransitioning()) {
      rafId = null;
      return;
    }
    drawFrame(now);
    rafId = requestAnimationFrame(loop);
  }

  function syncAnimation() {
    if (isDarkActive() && !document.hidden) {
      if (!baseLayer) buildScene();
      if (reduceMotion() || isTransitioning()) {
        drawFrame(0);
        if (rafId !== null) {
          cancelAnimationFrame(rafId);
          rafId = null;
        }
      } else if (rafId === null) {
        rafId = requestAnimationFrame(loop);
      }
    } else if (rafId !== null) {
      cancelAnimationFrame(rafId);
      rafId = null;
    }
  }

  // Watch theme & transition class changes cleanly without polling
  const observer = new MutationObserver(() => syncAnimation());
  observer.observe(document.documentElement, {
    attributes: true,
    attributeFilter: ["data-theme", "class"],
  });

  document.addEventListener("visibilitychange", syncAnimation);

  let resizeTimer = null;
  window.addEventListener("resize", () => {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(() => {
      if (isDarkActive()) {
        buildScene();
        syncAnimation();
      } else {
        baseLayer = null;
      }
    }, 180);
  });

  if (isDarkActive()) {
    buildScene();
    syncAnimation();
  } else {
    // Pre-warm AND pre-paint the Milky Way canvas while idle in Light Mode so switching to Dark Mode is instant 60fps
    const warm = () => {
      if (!baseLayer) {
        buildScene();
        drawFrame(0);
      }
    };
    if (typeof window.requestIdleCallback === "function") {
      window.requestIdleCallback(warm, { timeout: 1500 });
    } else {
      setTimeout(warm, 600);
    }
  }
}
