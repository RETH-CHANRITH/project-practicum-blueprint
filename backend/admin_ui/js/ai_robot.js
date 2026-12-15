/*
 * JobMatch Cambodia Admin Dashboard — Expressive Animated AI Robot Mascot
 * Faithful web port of mobile/lib/features/matching/widgets/ai_robot_avatar.dart
 * Supports: happy, wink, excited, love, surprised, thinking + auto-blink & float.
 */

const IDLE_MOODS = ["happy", "wink", "excited", "love", "surprised"];

function buildEyesAndMouth(emotion) {
  if (emotion === "excited") {
    return `
      <path d="M32 51 Q38 43 44 51" fill="none" stroke="#ffffff" stroke-width="3.6" stroke-linecap="round" />
      <path d="M56 51 Q62 43 68 51" fill="none" stroke="#ffffff" stroke-width="3.6" stroke-linecap="round" />
      <circle cx="31" cy="57" r="3.2" fill="#FF7A90" opacity="0.55" />
      <circle cx="69" cy="57" r="3.2" fill="#FF7A90" opacity="0.55" />
      <path d="M43 59 A7 7 0 0 0 57 59 Z" fill="#ffffff" />
    `;
  }
  if (emotion === "love") {
    return `
      <path d="M38 56 C30 50 31 42 38 46.5 C45 42 46 50 38 56 Z" fill="#FF6B81" />
      <path d="M62 56 C54 50 55 42 62 46.5 C69 42 70 50 62 56 Z" fill="#FF6B81" />
      <path d="M43 59 A7 7 0 0 0 57 59 Z" fill="#ffffff" />
    `;
  }
  if (emotion === "surprised") {
    return `
      <circle cx="38" cy="50" r="7.4" fill="#ffffff" />
      <circle cx="62" cy="50" r="7.4" fill="#ffffff" />
      <circle cx="38" cy="50" r="2.9" fill="#0F1D32" />
      <circle cx="62" cy="50" r="2.9" fill="#0F1D32" />
      <circle cx="50" cy="61.5" r="3.5" fill="#ffffff" />
    `;
  }
  if (emotion === "wink") {
    return `
      <circle cx="38" cy="50" r="6.4" fill="#ffffff" />
      <path d="M56 51 Q62 43 68 51" fill="none" stroke="#ffffff" stroke-width="3.6" stroke-linecap="round" />
      <path d="M44.5 59 A5.5 5.5 0 0 0 55.5 59 Z" fill="#ffffff" />
    `;
  }
  if (emotion === "thinking") {
    return `
      <g class="robot-eyes-scan">
        <circle cx="38" cy="50" r="6.2" fill="#ffffff" />
        <circle cx="62" cy="50" r="6.2" fill="#ffffff" />
        <circle cx="50" cy="61" r="2.7" fill="#ffffff" />
      </g>
    `;
  }
  // Default: happy with smooth blink class
  return `
    <g class="robot-eyes-blink">
      <circle cx="38" cy="50" r="6.4" fill="#ffffff" />
      <circle cx="62" cy="50" r="6.4" fill="#ffffff" />
    </g>
    <path d="M44.5 59 A5.5 5.5 0 0 0 55.5 59 Z" fill="#ffffff" />
  `;
}

export function renderRobotSvg(emotion, { size = 104, showDots = true, gradId = "robotHeadGrad" } = {}) {
  const isThinking = emotion === "thinking";
  const tipColor = isThinking ? "#3B82F6" : "#0F1D32";
  const viewH = showDots ? 116 : 98;
  const dotsHtml = showDots
    ? `
      <g class="robot-dots ${isThinking ? "fast" : ""}">
        <circle class="robot-dot d1" cx="38.5" cy="104" r="3.6" fill="#E05A3F" />
        <circle class="robot-dot d2" cx="50" cy="104" r="3.6" fill="#E05A3F" />
        <circle class="robot-dot d3" cx="61.5" cy="104" r="3.6" fill="#E05A3F" />
      </g>
    `
    : "";

  return `
    <svg class="ai-robot-svg ${isThinking ? "is-thinking" : ""}" width="${size}" height="${Math.round((size * viewH) / 100)}" viewBox="0 0 100 ${viewH}" role="img" aria-label="JobMatch AI Robot Assistant (${emotion})">
      <defs>
        <linearGradient id="${gradId}" x1="15%" y1="10%" x2="85%" y2="90%">
          <stop offset="0%" stop-color="#F3F8FF" />
          <stop offset="100%" stop-color="#DCE8F8" />
        </linearGradient>
      </defs>
      <g class="robot-float-body">
        <!-- Swaying antenna & tip -->
        <g class="robot-antenna">
          <line x1="50" y1="24" x2="50" y2="13" stroke="#0F1D32" stroke-width="3.2" stroke-linecap="round" />
          <circle cx="50" cy="11" r="4.3" fill="${tipColor}" />
        </g>
        <!-- Left & right ear pods -->
        <rect x="8.5" y="44" width="9.5" height="19" rx="5.5" fill="#0F1D32" />
        <rect x="82" y="44" width="9.5" height="19" rx="5.5" fill="#0F1D32" />
        <!-- Soft ice-blue rounded head -->
        <ellipse cx="50" cy="53" rx="36" ry="31" fill="url(#${gradId})" stroke="rgba(15,29,50,0.08)" stroke-width="1" />
        <!-- Subtle glossy rim highlight -->
        <path d="M22 44 A29 24 0 0 1 42 26" fill="none" stroke="#ffffff" stroke-opacity="0.72" stroke-width="2.4" stroke-linecap="round" />
        <!-- Dark navy visor screen -->
        <rect x="24" y="37" width="52" height="33.5" rx="11.5" fill="#0F1D32" />
        <!-- Expressive eyes & mouth -->
        <g class="robot-face">${buildEyesAndMouth(emotion)}</g>
      </g>
      ${dotsHtml}
    </svg>
  `;
}

export function createAiRobotController(mounts) {
  let moodIndex = Math.floor(Math.random() * IDLE_MOODS.length);
  let currentMood = IDLE_MOODS[moodIndex];
  let forcedThinking = false;
  let moodTimer = null;

  const paintAll = () => {
    const emotion = forcedThinking ? "thinking" : currentMood;
    mounts.forEach((m, idx) => {
      const el = typeof m.el === "string" ? document.getElementById(m.el) : m.el;
      if (!el) return;
      el.innerHTML = renderRobotSvg(emotion, {
        size: m.size,
        showDots: m.showDots,
        gradId: `robotHeadGrad_${idx}`,
      });
    });
  };

  const scheduleNextMood = () => {
    clearTimeout(moodTimer);
    const delay = 2600 + Math.floor(Math.random() * 1800);
    moodTimer = setTimeout(() => {
      if (!forcedThinking) {
        const step = 1 + Math.floor(Math.random() * (IDLE_MOODS.length - 1));
        moodIndex = (moodIndex + step) % IDLE_MOODS.length;
        currentMood = IDLE_MOODS[moodIndex];
        paintAll();
      }
      scheduleNextMood();
    }, delay);
  };

  // Click on the hero robot to cycle expression playfully!
  mounts.forEach((m) => {
    const el = typeof m.el === "string" ? document.getElementById(m.el) : m.el;
    if (!el) return;
    el.style.cursor = "pointer";
    el.title = "Click to change JobMatch AI expression";
    el.addEventListener("click", () => {
      if (forcedThinking) return;
      moodIndex = (moodIndex + 1) % IDLE_MOODS.length;
      currentMood = IDLE_MOODS[moodIndex];
      paintAll();
    });
  });

  paintAll();
  scheduleNextMood();

  return {
    setThinking(isThinking) {
      forcedThinking = Boolean(isThinking);
      paintAll();
    },
  };
}
