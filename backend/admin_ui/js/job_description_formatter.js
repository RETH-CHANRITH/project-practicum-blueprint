/*
 * JobMatch Cambodia Admin Dashboard — Job Description Cleaner & Structured Formatter
 * Transforms messy scraped JDs across all sources (BongThom trilingual/multi-position,
 * JobNet modal/similar-jobs boilerplate, Telegram split emoji lines, Jobify ISO dates)
 * into crisp, readable executive sections.
 */

import { escapeHtml } from "./api.js";

const NOISE_LINES_RE = new RegExp(
  "^(?:" +
    [
      "announcement description",
      "announcement positions?",
      "apply now",
      "apply here",
      "apply for this job",
      "click here to apply",
      "share this job",
      "share with a friend",
      "report this job",
      "report this ad",
      "print this job",
      "back to jobs?",
      "see more jobs",
      "more jobs from this employer",
      "more similar jobs",
      "login to view salary",
      "company profile",
      "jobs from this company",
      "job description\\s*&\\s*requirements?",
      "an exciting opportunity for\\s*\\.{2,3}",
      "ដាក់\\u200b?ពាក្យ\\u200b?ឥឡូវ\\u200b?នេះ",
      "立即申请",
      "[|—–_=*~•·-]{1,}",
    ].join("|") +
    ")\\s*[:៖]?$",
  "i"
);

const MAJOR_HEADING_RE = new RegExp(
  "^(?:" +
    [
      "jobs? description",
      "position summary",
      "jobs? summary",
      "role summary",
      "jobs? overview",
      "about (?:the )?(?:role|position|company|us)",
      "duties\\s*(?:&|and)\\s*responsibilities",
      "key responsibilities",
      "main responsibilities",
      "responsibilities",
      "jobs? requirements?",
      "requirements?",
      "qualifications?",
      "expected profile of candidates",
      "candidate profile",
      "skills\\s*(?:&|and)\\s*knowledge",
      "general\\s*(?:&|and)\\s*technical skills",
      "technical skills",
      "soft skills",
      "work history",
      "work experience",
      "experience",
      "education",
      "what we(?: can)? offer",
      "benefits?(?:\\s*(?:&|and)\\s*perks)?",
      "highlights?",
      "career opportunities?",
      "compensation(?:\\s*(?:&|and)\\s*benefits)?",
      "how to apply",
      "application (?:process|instructions)",
      "attachment",
      "contact(?:\\s*(?:details|info|information))?",
      "workplace circumstances",
      "position circumstances",
      "សង្ខេបមុខតំណែង",
      "ករណីកិច្ច\\s*និងការទទួលខុសត្រូវ",
      "ភារកិច្ច\\s*និងការទទួលខុសត្រូវ",
      "ទំនួលខុសត្រូវ(?:ការងារ)?",
      "អត្ថប្រយោជន៍",
      "ប្រភេទនៃបេក្ខជនដែលបានរំពឹងទុក",
      "ជំនាញ\\s*និងចំណេះដឹង",
      "ជំនាញទូទៅ\\s*និងបច្ចេកទេស",
      "ជំនាញទន់",
      "លក្ខខណ្ឌតម្រូវ(?:ការងារ)?",
      "តម្រូវការ(?:ការងារ)?",
      "របៀបដាក់ពាក្យ",
      "បរិយាកាសការងារ",
      "បរិយាកាសមុខតំណែង",
    ].join("|") +
    ")\\s*[:៖]?$",
  "i"
);

const KV_ONLY_HEADINGS = new Set([
  "workplace circumstances",
  "position circumstances",
  "បរិយាកាសការងារ",
  "បរិយាកាសមុខតំណែង",
]);

const SUB_HEADINGS = new Set([
  "general & technical skills",
  "general and technical skills",
  "technical skills",
  "soft skills",
  "highlights",
  "career opportunities",
  "ជំនាញទូទៅ និងបច្ចេកទេស",
  "ជំនាញទន់",
]);

const BARE_KV_KEYS_RE = new RegExp(
  "^(?:" +
    [
      "experience level",
      "job function",
      "job industry",
      "min education level",
      "job type",
      "open to",
      "office address",
      "contact name",
      "phone",
      "email",
      "telegram",
      "website",
      "location",
      "salary",
      "deadline",
      "closing date",
    ].join("|") +
    ")$",
  "i"
);

const SPLIT_KV_KEYS_RE = new RegExp(
  "^(?:" +
    [
      "environment",
      "languages?",
      "location",
      "work location",
      "career category",
      "category",
      "industry",
      "schedule",
      "job type",
      "job level",
      "experience level",
      "job function",
      "job industry",
      "min education level",
      "open to",
      "salary",
      "skills?",
      "deadline",
      "closing date",
      "qualifications?",
      "education",
      "work history",
      "experience",
      "reporting to",
      "reports? to",
      "direct reports?",
      "company",
      "department",
      "openings?",
      "tel",
      "phone",
      "email",
      "telegram",
      "office address",
      "contact name",
      "from",
      "explore jobs",
      "chinese channel",
      "rfp number",
      "domain name",
      "join",
      "passcode",
      "បរិយាកាស",
      "ភាសា",
      "ទីតាំង(?:ការងារ)?",
      "ប្រភេទការងារ",
      "ពេលវេលា",
      "ប្រាក់ខែ",
      "កម្រិតវប្បធម៌",
      "ប្រវត្តិការងារ",
      "លក្ខខណ្ឌចាំបាច់",
      "រាយការណ៍ជូន",
      "គ្រប់គ្រងផ្ទាល់",
    ].join("|") +
    ")$",
  "i"
);

const ENGLISH_CONTINUATION_RE =
  /^(?:and|or|to|of|in|for|the|a|an|with|by|from|on|at|as|is|are|be|will|can|may|must|that|this|these|those|below:?|as a minimum|at least|minimum)$/i;

const EMOJI_ONLY_RE = /^[\p{Extended_Pictographic}\p{Emoji_Presentation}\uFE0F\u200D\u20E3\s]+$/u;
const LEADING_EMOJI_RE = /^([\p{Extended_Pictographic}\p{Emoji_Presentation}\uFE0F\u200D\u20E3]+\s*)+/u;

function normalizeWhitespace(text) {
  return String(text || "")
    .replace(/\r\n?/g, "\n")
    .replace(/\u00a0/g, " ")
    .replace(/\u200b+/g, "\u200b")
    .replace(/[ \t]+/g, " ")
    .trim();
}

function cleanDisplayValue(val) {
  let out = String(val || "").trim();
  // Clean ISO timestamps like 2027-06-30T00:00:00.000Z -> 2027-06-30
  out = out.replace(/\b(\d{4}-\d{2}-\d{2})T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z?\b/g, "$1");
  // Clean "$Negotiable" -> "Negotiable"
  out = out.replace(/^\$\s*(negotiable|competitive|n\/a)$/i, "$1");
  // Clean "TO: email@..." -> "email@..."
  out = out.replace(/^TO:\s*/i, "");
  out = out.replace(/\s{2,}/g, " ").trim();
  return out;
}

function stripZeroWidth(str) {
  return String(str || "").replace(/\u200b/g, "").trim();
}

function stripLeadingEmoji(str) {
  return stripZeroWidth(str).replace(LEADING_EMOJI_RE, "").trim();
}

function normalizeKey(str) {
  return stripLeadingEmoji(str).replace(/[:៖]+$/g, "").trim();
}

function isMajorHeading(line) {
  const clean = stripLeadingEmoji(line);
  return MAJOR_HEADING_RE.test(clean);
}

function isSplitKvKey(line) {
  const clean = stripLeadingEmoji(line);
  if (/[:៖]$/.test(clean)) {
    const key = normalizeKey(clean);
    if (!key || key.length > 30 || /[.។!?]/.test(key)) return false;
    if (isMajorHeading(key)) return false;
    return SPLIT_KV_KEYS_RE.test(key) || key.split(/\s+/).length <= 3;
  }
  return BARE_KV_KEYS_RE.test(clean);
}

function parseInlineKv(line) {
  const clean = stripLeadingEmoji(line);
  if (/^https?:\/\//i.test(clean)) return null;
  const m = clean.match(/^([^:៖]{2,42})[:៖]\s+(.+)$/);
  if (!m) return null;
  const key = m[1].trim();
  const val = cleanDisplayValue(m[2].trim());
  if (!val) return null;
  if (key.split(/\s+/).length > 5 && !SPLIT_KV_KEYS_RE.test(key)) return null;
  if (/[.។!?]/.test(key)) return null;
  if (SPLIT_KV_KEYS_RE.test(key) || key.length <= 26) {
    return { key, value: val };
  }
  return null;
}

/**
 * Strip JobNet scraped modal/header/similar-jobs chrome so only real JD content remains.
 */
function stripJobNetBoilerplate(lines) {
  const joined = lines.join("\n");
  const looksLikeJobNet =
    /Login to view Salary|This Job has been Verified as|Sorry, Unable to Apply|JobNet Profile/i.test(joined);
  if (!looksLikeJobNet) return lines;

  // Find where the real job metadata/description begins (after repeated login/apply banners)
  let start = 0;
  for (let i = 0; i < lines.length; i += 1) {
    if (/^(?:Experience level|Job Function|Job Description)$/i.test(stripZeroWidth(lines[i]))) {
      start = i;
      break;
    }
  }

  // Find where the JobNet footer ("More jobs from this employer" / "Apply for this Job" / "More Similar Jobs") starts
  let end = lines.length;
  for (let i = start + 1; i < lines.length; i += 1) {
    const l = stripZeroWidth(lines[i]);
    if (
      /^(?:More jobs from this employer|Apply for this Job|Continue with Google|More Similar Jobs|Report this Ad)$/i.test(
        l
      )
    ) {
      end = i;
      break;
    }
  }

  return lines.slice(start, end);
}

/**
 * Rejoins standalone emoji lines (Telegram) and fragmented single-word inline-tag lines.
 */
function repairBrokenLines(rawLines) {
  // Pass 1: Merge standalone emoji-only lines with their adjacent text line
  const emojiMerged = [];
  for (let i = 0; i < rawLines.length; i += 1) {
    const cur = rawLines[i].trim();
    if (!cur) continue;
    if (EMOJI_ONLY_RE.test(cur)) {
      // Closing emphasis emoji like "‼️" after a heading stays attached to previous line
      if (/^[‼⁉❗❕❓❔✨🔥]+$/u.test(cur) && emojiMerged.length > 0) {
        emojiMerged[emojiMerged.length - 1] = `${emojiMerged[emojiMerged.length - 1]} ${cur}`;
      } else if (i + 1 < rawLines.length && !EMOJI_ONLY_RE.test(rawLines[i + 1].trim())) {
        emojiMerged.push(`${cur} ${rawLines[i + 1].trim()}`);
        i += 1;
      }
      continue;
    }
    emojiMerged.push(cur);
  }

  // Pass 2: Rejoin fragmented inline-tag words ("We\nare\nnow looking\nfor...", "Email\nTO:\nfoo@bar")
  const result = [];
  for (let i = 0; i < emojiMerged.length; i += 1) {
    const line = emojiMerged[i].trim();
    if (!line) continue;
    const clean = stripLeadingEmoji(line);
    if (!clean || NOISE_LINES_RE.test(clean)) continue;

    // Skip standalone "TO:" marker right before an email address
    if (/^TO:$/i.test(clean) && i + 1 < emojiMerged.length) {
      continue;
    }

    const curIsHeading = isMajorHeading(clean);
    const curIsSplitKey = isSplitKvKey(clean);
    const curIsInlineKv = !curIsHeading && !curIsSplitKey && Boolean(parseInlineKv(clean));
    const curIsBullet = /^[-•*▪●▸►✓✔\d+[.)]]\s*/.test(clean) && !/^\d+\s+(?:years?|months?)/i.test(clean);

    if (result.length > 0 && !curIsHeading && !curIsSplitKey && !curIsInlineKv && !curIsBullet) {
      const prev = result[result.length - 1];
      const prevClean = stripLeadingEmoji(prev);
      const prevIsHeading = isMajorHeading(prevClean);
      const prevIsSplitKey = isSplitKvKey(prevClean);
      const prevEndsSentence = /[.។!?]$/.test(prevClean);
      const prevEndsColon = /[:៖]$/.test(prevClean);

      if (!prevIsHeading && !prevIsSplitKey && !prevEndsSentence && !prevEndsColon) {
        const prevWords = prevClean.split(/\s+/).length;
        const curWords = clean.split(/\s+/).length;
        const startsLowerLatin = /^[a-z]/.test(clean);
        const prevIsShortLatinFragment =
          prevClean.length <= 24 &&
          prevWords <= 3 &&
          /[A-Za-z]/.test(prevClean) &&
          !/[\u1780-\u17FF]/.test(prevClean);
        const curIsContinuationWord =
          ENGLISH_CONTINUATION_RE.test(clean) ||
          clean === "យ៉ាងតិច" ||
          /^(?:in|for|of|to|with|at|on|from)\s+/i.test(clean);
        const prevEndsPreposition = /\b(?:in|for|of|to|with|and|or|the|a|an|at|on|from)$/i.test(prevClean);

        if (
          prevEndsPreposition ||
          curIsContinuationWord ||
          (prevIsShortLatinFragment && (startsLowerLatin || curWords <= 3)) ||
          (startsLowerLatin && prevClean.length < 70)
        ) {
          result[result.length - 1] = `${prev} ${line}`.replace(/\s{2,}/g, " ");
          continue;
        }
      }
    }

    result.push(line);
  }
  return result;
}

/**
 * Detect & split BongThom trilingual multi-position dumps.
 * Preserves shared footer sections (`How to Apply`, `Contact Details`, `Attachment`).
 */
function parseBongThomMultiPosition(rawText) {
  const lines = normalizeWhitespace(rawText)
    .split("\n")
    .map((l) => l.trim())
    .filter(Boolean);

  const isKmMarker = (l) =>
    /^ដាក់\u200b?ពាក្យ\u200b?ឥឡូវ\u200b?នេះ$/i.test(l) || /^បរិយាកាសការងារ$/i.test(stripZeroWidth(l));
  const isEnMarker = (l) => /^apply now$/i.test(l) || /^workplace circumstances$/i.test(l);
  const isZhMarker = (l) => /^立即申请$/.test(l) || /^工作环境$/.test(l);
  const isFooterStart = (l) => /^(?:how to apply|contact details?|attachment)\s*[:៖]?$/i.test(stripZeroWidth(l));

  const hasMarkers = lines.some(isEnMarker) && (lines.some(isKmMarker) || lines.some(isZhMarker));
  if (!hasMarkers) return null;

  let introLines = [];
  let startIdx = 0;
  const posHeaderIdx = lines.findIndex((l) => /^announcement positions?$/i.test(l));
  if (posHeaderIdx !== -1) {
    introLines = lines.slice(0, posHeaderIdx).filter((l) => !NOISE_LINES_RE.test(stripZeroWidth(l)));
    startIdx = posHeaderIdx + 1;
  }

  const positions = [];
  const footerLines = [];
  let currentPos = null;
  let currentLang = null;
  let inFooter = false;

  const startPosition = (title) => {
    currentPos = {
      title: stripZeroWidth(title || "Position Details"),
      panels: { en: [], km: [], zh: [] },
    };
    positions.push(currentPos);
  };

  for (let i = startIdx; i < lines.length; i += 1) {
    const line = lines[i];
    const next = lines[i + 1] || "";

    if (inFooter) {
      footerLines.push(line);
      continue;
    }

    // Shared announcement footer (appears after the final position's Chinese panel)
    if (isFooterStart(line)) {
      inFooter = true;
      footerLines.push(line);
      continue;
    }

    if (isKmMarker(next) && !isKmMarker(line) && !isEnMarker(line) && !isZhMarker(line)) {
      startPosition(line);
      currentLang = "km";
      i += 1;
      continue;
    }

    if (isEnMarker(next) && (!currentPos || currentPos.panels.en.length > 0)) {
      startPosition(line);
      currentLang = "en";
      i += 1;
      continue;
    }

    if (isKmMarker(line)) {
      if (!currentPos) startPosition("Position Details");
      currentLang = "km";
      continue;
    }
    if (isEnMarker(line)) {
      if (!currentPos) startPosition("Position Details");
      currentLang = "en";
      continue;
    }
    if (isZhMarker(line)) {
      if (!currentPos) startPosition("Position Details");
      currentLang = "zh";
      continue;
    }

    if (!currentPos) {
      introLines.push(line);
    } else if (currentLang) {
      currentPos.panels[currentLang].push(line);
    }
  }

  if (!positions.length) return null;

  const cleanedPositions = positions
    .map((pos) => {
      const chosen =
        pos.panels.en.length >= 4
          ? pos.panels.en
          : pos.panels.km.length > 0
            ? pos.panels.km
            : pos.panels.en;
      return {
        title: pos.title,
        lines: chosen,
      };
    })
    .filter((p) => p.lines.length > 0);

  if (!cleanedPositions.length) return null;

  return {
    intro: repairBrokenLines(introLines),
    positions: cleanedPositions,
    footer: footerLines,
  };
}

/**
 * Parse a clean array of lines into structured visual blocks:
 *   - { type: "kv_grid", items: [{ key, value }] }
 *   - { type: "heading", text: string }
 *   - { type: "subheading", text: string }
 *   - { type: "bullets", items: string[] }
 *   - { type: "paragraph", text: string }
 */
function buildStructuredBlocks(rawLines) {
  const lines = repairBrokenLines(rawLines);
  const blocks = [];
  const seenContent = new Set();

  let currentSection = "";
  let i = 0;

  const pushKv = (key, value) => {
    const cleanKey = normalizeKey(key);
    const cleanVal = cleanDisplayValue(value);
    if (!cleanKey || !cleanVal) return;
    const sig = `kv:${cleanKey.toLowerCase()}=${cleanVal.toLowerCase()}`;
    if (seenContent.has(sig)) return;
    seenContent.add(sig);

    const last = blocks[blocks.length - 1];
    if (last && last.type === "kv_grid") {
      last.items.push({ key: cleanKey, value: cleanVal });
    } else {
      blocks.push({ type: "kv_grid", items: [{ key: cleanKey, value: cleanVal }] });
    }
  };

  const pushBullet = (text) => {
    const cleaned = cleanDisplayValue(text.replace(/^[-•*▪●▸►✓✔]\s*/, ""));
    if (!cleaned) return;
    const sig = `b:${stripZeroWidth(cleaned).toLowerCase()}`;
    if (seenContent.has(sig)) return;
    seenContent.add(sig);

    const last = blocks[blocks.length - 1];
    if (last && last.type === "bullets") {
      last.items.push(cleaned);
    } else {
      blocks.push({ type: "bullets", items: [cleaned] });
    }
  };

  const pushParagraph = (text) => {
    const cleaned = cleanDisplayValue(text);
    if (!cleaned) return;
    const sig = `p:${stripZeroWidth(cleaned).toLowerCase()}`;
    if (seenContent.has(sig)) return;
    seenContent.add(sig);
    blocks.push({ type: "paragraph", text: cleaned });
  };

  const inListSection = () =>
    /responsibilit|duties|skill|requirement|qualification|benefit|highlight|opportunit|history|experience|attachment|description|ករណីកិច្ច|ទំនួលខុសត្រូវ|ជំនាញ|អត្ថប្រយោជន៍|លក្ខខណ្ឌ/i.test(
      currentSection
    );

  while (i < lines.length) {
    const line = lines[i];
    const clean = stripLeadingEmoji(line);
    if (!clean || NOISE_LINES_RE.test(clean)) {
      i += 1;
      continue;
    }

    // 1. Two-line split Key:\nValue (or bare metadata key like "Phone\n012 812 668\n096 350 4504")
    if (isSplitKvKey(clean) && i + 1 < lines.length) {
      const key = normalizeKey(clean);
      const nextClean = stripLeadingEmoji(lines[i + 1]);
      if (nextClean && !isMajorHeading(nextClean) && !isSplitKvKey(nextClean)) {
        if (/^(?:work history|ប្រវត្តិការងារ)$/i.test(key)) {
          currentSection = key;
          blocks.push({ type: "heading", text: key });
          i += 1;
          continue;
        }
        // Merge consecutive phone numbers under "Phone"
        if (/^phone$/i.test(key)) {
          const phones = [cleanDisplayValue(lines[i + 1])];
          let j = i + 2;
          while (j < lines.length && /^[+\d\s()/-]{7,20}$/.test(stripZeroWidth(lines[j]))) {
            phones.push(cleanDisplayValue(lines[j]));
            j += 1;
          }
          pushKv(key, phones.join(" / "));
          i = j;
          continue;
        }
        pushKv(key, lines[i + 1]);
        i += 2;
        continue;
      }
    }

    // 2. Major section headings
    if (isMajorHeading(clean)) {
      const label = normalizeKey(clean);
      const lower = label.toLowerCase();
      currentSection = label;
      if (!KV_ONLY_HEADINGS.has(lower)) {
        const blockType = SUB_HEADINGS.has(lower) ? "subheading" : "heading";
        const last = blocks[blocks.length - 1];
        if (!last || last.type !== blockType || last.text.toLowerCase() !== lower) {
          blocks.push({ type: blockType, text: label });
        }
      }
      i += 1;
      continue;
    }

    // 3. Inline Key: Value (e.g. "Category: Others", "📌 Industry: Beverage", "ទីតាំងការងារ៖ ...")
    const kv = parseInlineKv(line);
    if (kv) {
      pushKv(kv.key, kv.value);
      i += 1;
      continue;
    }

    // 4. Inside Duties/Skills/Requirements sections
    if (inListSection()) {
      const nextClean = i + 1 < lines.length ? stripLeadingEmoji(lines[i + 1]) : "";
      const isExplicitBullet = /^[-•*▪●▸►✓✔]\s+/.test(clean);
      const endsPunct = /[.។!?]$/.test(clean);
      const isShortTopic =
        !isExplicitBullet &&
        !endsPunct &&
        !/attachment/i.test(currentSection) &&
        clean.length <= 58 &&
        nextClean.length > clean.length * 1.15 &&
        !isMajorHeading(nextClean) &&
        !isSplitKvKey(nextClean);

      if (isShortTopic) {
        blocks.push({ type: "subheading", text: normalizeKey(clean) });
        i += 1;
        continue;
      }

      pushBullet(line);
      i += 1;
      continue;
    }

    // 5. Explicit bullet outside list sections
    if (/^[-•*▪●▸►✓✔]\s+/.test(clean)) {
      pushBullet(line);
      i += 1;
      continue;
    }

    // 6. Standard clean paragraph
    pushParagraph(line);
    i += 1;
  }

  return blocks;
}

function renderBlocksHtml(blocks) {
  return blocks
    .map((block) => {
      if (block.type === "kv_grid") {
        const cards = block.items
          .map(
            (item) => `
              <div class="desc-kv-item">
                <span class="desc-kv-label">${escapeHtml(item.key)}</span>
                <span class="desc-kv-val">${escapeHtml(item.value)}</span>
              </div>
            `
          )
          .join("");
        return `<div class="desc-kv-grid">${cards}</div>`;
      }
      if (block.type === "heading") {
        return `<h4 class="desc-heading">${escapeHtml(block.text)}</h4>`;
      }
      if (block.type === "subheading") {
        return `<h5 class="desc-subheading">${escapeHtml(block.text)}</h5>`;
      }
      if (block.type === "bullets") {
        const items = block.items.map((it) => `<li>${escapeHtml(it)}</li>`).join("");
        return `<ul class="desc-bullets">${items}</ul>`;
      }
      return `<p class="desc-para">${escapeHtml(block.text)}</p>`;
    })
    .join("");
}

/**
 * Main entry point: returns structured HTML + metadata for a job description.
 */
export function formatJobDescription(rawDescription, jobTitle = "") {
  const raw = String(rawDescription || "").trim();
  if (!raw) {
    return {
      html: `<p class="detail-muted">No description text stored for this posting. Use "Open Original" to inspect the source listing.</p>`,
      rawText: "",
      positionCount: 0,
      isLong: false,
      wasCleaned: false,
    };
  }

  const multi = parseBongThomMultiPosition(raw);
  if (multi && multi.positions.length > 0) {
    const introHtml = multi.intro.length
      ? `<p class="desc-intro">${escapeHtml(multi.intro.join(" "))}</p>`
      : "";

    const tabsHtml =
      multi.positions.length > 1
        ? `
          <div class="desc-pos-tabs" role="tablist" aria-label="Announcement Positions">
            ${multi.positions
              .map(
                (pos, idx) => `
                  <button type="button" class="desc-pos-tab ${idx === 0 ? "active" : ""}" data-pos-tab="${idx}" role="tab" aria-selected="${idx === 0 ? "true" : "false"}">
                    <span class="desc-pos-num">${idx + 1}</span>
                    <span class="desc-pos-name">${escapeHtml(pos.title)}</span>
                  </button>
                `
              )
              .join("")}
          </div>
        `
        : "";

    const panelsHtml = multi.positions
      .map((pos, idx) => {
        const blocks = buildStructuredBlocks(pos.lines);
        const body = renderBlocksHtml(blocks);
        return `
          <div class="desc-pos-panel ${idx === 0 ? "active" : ""}" data-pos-panel="${idx}">
            <div class="desc-pos-banner">
              <span class="desc-pos-badge">Position ${idx + 1} of ${multi.positions.length}</span>
              <strong class="desc-pos-title">${escapeHtml(pos.title)}</strong>
            </div>
            <div class="desc-structured">${body}</div>
          </div>
        `;
      })
      .join("");

    const footerBlocks = multi.footer && multi.footer.length ? buildStructuredBlocks(multi.footer) : [];
    const footerHtml = footerBlocks.length
      ? `<div class="desc-footer-block"><div class="desc-structured">${renderBlocksHtml(footerBlocks)}</div></div>`
      : "";

    const firstPosLen = multi.positions[0].lines.join(" ").length;
    return {
      html: `${introHtml}${tabsHtml}${panelsHtml}${footerHtml}`,
      rawText: raw,
      positionCount: multi.positions.length,
      isLong: firstPosLen > 1200,
      wasCleaned: true,
    };
  }

  // Standard single-position job (Jobify, CamHR, JobNet, Telegram, LinkedIn, single BongThom)
  let rawLines = normalizeWhitespace(raw)
    .split("\n")
    .map((l) => l.trim())
    .filter(Boolean);

  rawLines = stripJobNetBoilerplate(rawLines);

  // Drop redundant first line if it exactly repeats the hero job title
  const cleanTitle = stripZeroWidth(jobTitle).toLowerCase();
  if (rawLines.length > 1 && cleanTitle && stripZeroWidth(rawLines[0]).toLowerCase() === cleanTitle) {
    rawLines.shift();
  }

  const blocks = buildStructuredBlocks(rawLines);
  const rendered = blocks.length
    ? `<div class="desc-structured">${renderBlocksHtml(blocks)}</div>`
    : `<div class="detail-desc-text">${escapeHtml(raw)}</div>`;

  return {
    html: rendered,
    rawText: raw,
    positionCount: 1,
    isLong: rendered.length > 2200,
    wasCleaned: true,
  };
}
