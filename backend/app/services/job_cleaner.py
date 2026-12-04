"""
backend/app/services/job_cleaner.py
===================================
Professional Job Data Cleaning, Quality Gate, Normalization & Skill Enrichment.

Used by:
- scraper.py (real-time ingestion gate & normalization for Telegram + web scrapers)
- dedup_manager.py (synonym-aware JobSkill extraction during save_job_with_dedup)
- scripts/clean_and_enrich_jobs.py (one-off backfill on existing PostgreSQL rows)

Design principles:
- Zero external API cost, deterministic, fast (< 1 ms per job).
- Strict adherence to JobListing schema columns:
  title, company, job_category, job_subcategory, job_level,
  experience_level, job_type, work_arrangement, and JobSkill links.
"""

from __future__ import annotations

import re
from typing import Iterable, List, Optional, Sequence, Tuple

# ─────────────────────────────────────────────────────────────────────────────
# 1. Non-Job Rejection Gate (Scam PSAs, Volunteering, Youth Events, Generic)
# ─────────────────────────────────────────────────────────────────────────────

_NON_JOB_PATTERNS = [
    # Scam / safety PSAs (Khmer + English)
    r"អ្នកស្វែងការងារគ្រប់រូប\s*ត្រូវប្រុងប្រយ័ត្ន",
    r"មិនតម្រូវឱ្យបេក្ខជនណាមួយបង់ប្រាក់",
    r"\bscam\s+warning\b",
    r"\bfake\s+job\s+(?:alert|warning)\b",
    # Volunteering / Youth / Ambassador / Fellowship / Event calls
    r"\[\s*volunteering\s+opportunit(?:y|ies)[^\]]*\]",
    r"\[\s*youth\s+opportunit(?:y|ies)[^\]]*\]",
    r"\bvolunteers?\s+to\s+join\b",
    r"\byoung\s+volunteers?\b",
    r"\benthusiastic\s+volunteers?\b",
    r"\b(?:fundraising|child\s+sponsorship|event|library|book\s+fair)\s+volunteer\b",
    r"\bvolunteer(?:ing)?\s+opportunit(?:y|ies)\b",
    r"អ្នកស្ម័គ្រចិត្ត",
    r"និស្សិតស្ម័គ្រចិត្ត",
    r"\bcambodia\s+book\s+fair\b",
    r"\bstem\s+festival\b",
    r"\byouth\s+ambassador\s+program\b",
    r"\byseali\b",
    r"\byoung\s+leaders\s+fellowship\b",
    r"\bcjcc\s+job\s+fair\b",
    r"\bjob\s+fair\s+20\d\d\b",
    r"\bscholarship\s+(?:opportunity|program)\b",
]

_NON_JOB_RE = re.compile("|".join(_NON_JOB_PATTERNS), re.IGNORECASE)

GENERIC_TITLES = {
    "",
    "general staff",
    "hiring",
    "we are hiring",
    "job opportunity",
    "job opportunities",
    "staff",
    "unknown",
    "urgent hiring",
    "recruitment",
}

GENERIC_COMPANIES = {
    "",
    "cambodia hiring organization",
    "unknown",
    "confidential",
    "n/a",
    "siem",
    "phnom",
    "cambodia",
}

# ─────────────────────────────────────────────────────────────────────────────
# 2. Title & Company Cleaning / Recovery
# ─────────────────────────────────────────────────────────────────────────────

_EMOJI_RE = re.compile(
    r"[\U0001F300-\U0001FAFF\u2600-\u27BF\u200d\ufe0f]+",
    flags=re.UNICODE,
)

_PRESERVE_ACRONYMS = {
    "it", "ai", "ui", "ux", "ui/ux", "pa", "gm", "hr", "qa", "qc", "b2b", "b2c",
    "erp", "crm", "seo", "sem", "rsm", "pe", "pad", "csx", "kyc", "mfi", "ngo",
    "pr", "f&b", "hvac", "sql", "api", "ios", "php", "aws", "gcp", "dba", "cto",
    "ceo", "cfo", "coo", "vp", "svp", "avp", "sme", "vat", "aql", "gis", "cad",
    "sap", "pos", "atm", "iso", "hse", "ehs", "ic", "ml", "dl", "nlp", "llm",
    "iii", "ii", "iv",
}

_LOWERCASE_CONNECTORS = {"to", "of", "and", "or", "the", "for", "in", "at", "on", "a", "an", "&", "/"}

_TYPO_FIXES = {
    "developper": "Developer",
    "developement": "Development",
    "managment": "Management",
    "assitant": "Assistant",
    "accoutant": "Accountant",
    "markeing": "Marketing",
}


def _smart_title_case(text: str) -> str:
    """Fix all-lowercase English titles while preserving acronyms and Khmer script."""
    # If text contains Khmer characters, do not alter casing
    if re.search(r"[\u1780-\u17FF]", text):
        return text

    # Apply common typo fixes first (case-insensitive)
    for bad, good in _TYPO_FIXES.items():
        text = re.sub(rf"\b{re.escape(bad)}\b", good, text, flags=re.IGNORECASE)

    # Reorder French-style "Developer Python / Django" -> "Python / Django Developer"
    m_dev = re.match(r"^Developer\s+([A-Za-z0-9+#./ ]{2,40})$", text, flags=re.IGNORECASE)
    if m_dev:
        text = f"{m_dev.group(1).strip()} Developer"

    # Only re-case if the string is mostly lowercase or ALL CAPS
    letters = [c for c in text if c.isalpha()]
    if not letters:
        return text
    lower_ratio = sum(1 for c in letters if c.islower()) / len(letters)
    upper_ratio = sum(1 for c in letters if c.isupper()) / len(letters)
    if lower_ratio < 0.85 and upper_ratio < 0.85:
        return text

    tokens = text.split()
    out: List[str] = []
    for idx, tok in enumerate(tokens):
        clean_tok = tok.strip("()[].,")
        low = clean_tok.lower()
        if low in _PRESERVE_ACRONYMS:
            out.append(tok.upper())
        elif idx > 0 and low in _LOWERCASE_CONNECTORS:
            out.append(tok.lower())
        elif "/" in tok:
            parts = tok.split("/")
            fixed_parts = [
                p.upper() if p.lower() in _PRESERVE_ACRONYMS else p.capitalize()
                for p in parts
            ]
            out.append("/".join(fixed_parts))
        elif "-" in tok:
            parts = tok.split("-")
            fixed_parts = [
                p.upper() if p.lower() in _PRESERVE_ACRONYMS else p.capitalize()
                for p in parts
            ]
            out.append("-".join(fixed_parts))
        else:
            out.append(tok.capitalize())
    return " ".join(out)


def clean_job_title(raw_title: Optional[str]) -> str:
    """Clean noisy scraped job titles into concise, professional role names."""
    if not raw_title:
        return ""

    t = _EMOJI_RE.sub(" ", raw_title)
    t = re.sub(r"[\u200b\ufeff]", "", t)
    t = re.sub(r"\s+", " ", t).strip()

    # Strip leading bracket tags like [Urgent], [Phnom Penh], [Internship Opportunity]
    t = re.sub(r"^(?:\[[^\]]{1,60}\]\s*)+", "", t).strip()

    # Strip leading numbering / bullet / headcount: "1. ", "2) ", "2 ", "3 enthusiastic "
    t = re.sub(r"^\d+\s*[.)]\s*", "", t)
    t = re.sub(r"^\d+\s+(?=[A-Za-z])", "", t)
    t = re.sub(
        r"^(?:we\s+are\s+hiring|urgent\s+hiring|urgent|hiring\s+now|now\s+hiring|hiring|position|role|vacancy)\s*[:!\-–—]?\s*",
        "",
        t,
        flags=re.IGNORECASE,
    )
    t = re.sub(
        r"^(?:enthusiastic|passionate|dynamic|talented|motivated|young)\s+",
        "",
        t,
        flags=re.IGNORECASE,
    )

    # Strip trailing boilerplate clauses (all 25 Cambodia provinces + common cities)
    t = re.sub(r"\s+to\s+join\s+(?:us|our|its|their|the)\b.*$", "", t, flags=re.IGNORECASE)
    t = re.sub(
        r"\s+(?:based\s+)?in\s+(?:Phnom\s+Penh|Siem\s+Reap|Cambodia|Battambang|Sihanoukville|Preah\s+Sihanouk|Kandal|Kampot|Poipet|Pailin|Kratie|Svay\s+Rieng|Kampong\s+Cham|Kampong\s+Speu|Kampong\s+Thom|Kampong\s+Chhnang|Takeo|Prey\s+Veng|Pursat|Koh\s+Kong|Preah\s+Vihear|Mondulkiri|Ratanakiri|Stung\s+Treng|Kep|Oddar\s+Meanchey|Banteay\s+Meanchey|Tbo?ung\s+Khmum)\b.*$",
        "",
        t,
        flags=re.IGNORECASE,
    )
    t = re.sub(
        r"\s*[-–—]?\s*\(\s*(?:National\s+candidate\s+only|Urgent(?:\s+Hiring)?|\d+\s*(?:positions?|posts?|vacancies?|pax|persons?)|M/F|F/M)\s*\)\s*$",
        "",
        t,
        flags=re.IGNORECASE,
    )
    t = re.sub(r"\s+(?:ច្រើននាក់|បន្ទាន់)$", "", t)

    # Strip trailing punctuation/separators
    t = t.strip(" \t\r\n-–—:|•*#,.")
    t = re.sub(r"\s+", " ", t).strip()
    t = _smart_title_case(t)
    return t[:140].strip()


def clean_company_name(raw_company: Optional[str]) -> str:
    """Clean scraped employer names: remove CR/LF/tabs, JobNet ', District | Province' suffixes, and trailing separators."""
    if not raw_company:
        return "Cambodia Hiring Organization"
    text = re.sub(r"[\r\n\t]+", " ", str(raw_company))
    text = re.sub(r"\s+", " ", text).strip()
    # Strip JobNet-style location suffix appended to employer name: e.g. "Phillip Bank, Doun Penh | Phnom Penh"
    text = re.sub(r",\s*[^,|]{1,60}\|\s*[^|]{1,60}$", "", text)
    text = text.strip(" ,;|•-–—")
    return text[:200] if text else "Cambodia Hiring Organization"


def clean_location(raw_location: Optional[str]) -> str:
    """Deduplicate repeated location segments like 'Phnom Penh, Phnom Penh, Cambodia'."""
    if not raw_location:
        return "Phnom Penh, Cambodia"
    parts = [p.strip() for p in raw_location.split(",") if p.strip()]
    deduped: List[str] = []
    seen: set[str] = set()
    for p in parts:
        key = p.lower()
        if key not in seen:
            seen.add(key)
            deduped.append(p)
    return ", ".join(deduped) if deduped else "Phnom Penh, Cambodia"


def recover_title_from_description(description: Optional[str]) -> Optional[str]:
    """Attempt to recover a real job title from description when title fell back to General Staff."""
    if not description:
        return None

    patterns = [
        r"(?:is\s+currently\s+recruiting|currently\s+hiring|looking\s+for(?:\s+a|\s+an)?|position\s*:|job\s+title\s*:)\s*[:\-–—]?\s*(?:\n|\s)*[⚖️💼📌👉•\-–—\s]*(?:\d+\s+)?([A-Za-z][A-Za-z0-9 &/+()-]{3,65})",
    ]
    for pat in patterns:
        m = re.search(pat, description, flags=re.IGNORECASE)
        if m:
            candidate = clean_job_title(m.group(1))
            low = candidate.lower()
            if (
                candidate
                and low not in GENERIC_TITLES
                and not low.startswith(("talented ", "energetic ", "passionate ", "candidates", "individuals", "someone", "volunteer"))
                and len(candidate.split()) <= 8
            ):
                # Singularize simple plural like "Legal Assistants" -> "Legal Assistant"
                if candidate.endswith("s") and not candidate.endswith(("ss", "Operations", "Sales", "Relations", "Communications", "Analytics")):
                    candidate = candidate[:-1]
                return candidate
    return None


def is_non_job_post(
    title: Optional[str],
    company: Optional[str],
    description: Optional[str],
    raw_title: Optional[str] = None,
) -> Tuple[bool, str]:
    """
    Quality gate for scraped postings.
    Returns (True, reason) if the posting is NOT a real, displayable job listing.
    """
    t = (title or "").strip()
    rt = (raw_title or "").strip()
    c = (company or "").strip()
    d = (description or "").strip()

    combined_header = f"{rt}\n{t}\n{d[:500]}"
    if _NON_JOB_RE.search(combined_header):
        return True, "non_job_event_or_psa"

    # Reject pure volunteer titles
    if re.search(r"\bvolunteers?\b", t, flags=re.IGNORECASE):
        return True, "volunteer_title"

    # Reject unparseable generic fallback rows (e.g. "General Staff" with no recovered role)
    if t.lower() in GENERIC_TITLES:
        return True, "generic_unparsed_title"

    # Reject broken city-fragment companies with non-standard titles
    if c.lower() in {"siem", "phnom", "cambodia"}:
        return True, "broken_company_name"

    # Reject ultra-short meaningless titles (< 3 chars)
    if len(t) < 3:
        return True, "empty_or_short_title"

    return False, ""


# ─────────────────────────────────────────────────────────────────────────────
# 3. Canonical Job Level, Category Fallback & Subcategory Normalization
# ─────────────────────────────────────────────────────────────────────────────

_EXP_TO_JOB_LEVEL = {
    "internship": "Internship",
    "entry": "Entry-level",
    "junior": "Junior",
    "mid": "Mid-level",
    "senior": "Senior",
    "manager": "Manager",
    "director": "Director",
}


def canonical_job_level(job_level: Optional[str], experience_level: Optional[str], title: Optional[str] = None) -> str:
    """Guarantee a clean, non-'Unknown' job_level aligned with experience_level."""
    jl = (job_level or "").strip()
    if jl and jl.lower() not in ("unknown", "none", "n/a"):
        return jl

    exp = (experience_level or "").strip().lower()
    if exp in _EXP_TO_JOB_LEVEL:
        return _EXP_TO_JOB_LEVEL[exp]

    t = (title or "").lower()
    if any(k in t for k in ("intern", "trainee", "អ្នកហាត់ការ")):
        return "Internship"
    if any(k in t for k in ("director", "head of", "vp ", "chief ")):
        return "Director"
    if any(k in t for k in ("manager", "supervisor", "lead", "rsm", "អ្នកគ្រប់គ្រង")):
        return "Manager"
    if "senior" in t or "sr." in t:
        return "Senior"
    if "junior" in t or "jr." in t:
        return "Junior"
    return "Entry-level"


def infer_category_fallback(
    current_category: Optional[str],
    title: Optional[str],
    description: Optional[str],
) -> str:
    """Resolve 'Unknown' or 'Other' categories using targeted domain rules."""
    cat = (current_category or "").strip()
    if cat and cat not in ("Unknown", "Other"):
        return cat

    t = (title or "").lower()
    d = (description or "").lower()[:600]
    blob = f"{t} {d}"

    if any(k in blob for k in ("legal", "litigation", "compliance", "lawyer", "attorney", "paralegal", "law office", "law group")):
        return "Legal & Compliance"
    if any(k in blob for k in ("lab ", "laboratory", "water quality", "chemist", "biology", "clinical", "medical", "nurse", "pharmac")):
        return "Healthcare"
    if any(k in blob for k in ("security", "សន្តិសុខ", "guard", "safety officer")):
        return "Operations & Security"
    if any(k in blob for k in ("program intern", "project intern", "project officer", "program officer", "project coordinator", "ngo", "community development")):
        return "Administration"
    if any(k in blob for k in ("teacher", "tutor", "lecturer", "school", "academic", "គ្រូបង្រៀន")):
        return "Education"
    if any(k in blob for k in ("accountant", "accounting", "tax", "audit", "finance", "គណនេយ្យ")):
        return "Finance & Accounting"
    if any(k in blob for k in ("marketing", "social media", "content", "media", "brand", "promoter", "ផ្សាយផ្ទាល់")):
        return "Marketing"
    if any(k in blob for k in ("sales", "business development", "account executive", "លក់")):
        return "Sales"
    if any(k in blob for k in ("driver", "delivery", "warehouse", "logistics", "procurement", "order picker", "ដឹកជញ្ជូន", "ដឹកទំនិញ")):
        return "Logistics & Supply Chain"
    if any(k in blob for k in ("developer", "engineer", "software", "python", "flutter", "it ", "ai ", "automation", "data")):
        return "Information Technology"
    if any(k in blob for k in ("admin", "assistant", "pa ", "reception", "coordinator", "clerk")):
        return "Administration"
    return cat if cat and cat != "Unknown" else "Administration"


_DEFAULT_SUBCATEGORY_BY_CATEGORY = {
    "Information Technology": "Software Engineering",
    "Administration": "Office & Executive Support",
    "Marketing": "Digital & Brand Marketing",
    "Sales": "Sales & Business Development",
    "Finance & Accounting": "Accounting & Finance",
    "Banking": "Commercial Banking & Credit",
    "Education": "Teaching & Academic",
    "Engineering": "Engineering & Maintenance",
    "Logistics & Supply Chain": "Logistics & Procurement",
    "Human Resources": "HR & Talent Acquisition",
    "Hospitality & Tourism": "Hospitality & F&B Service",
    "Healthcare": "Clinical & Lab Operations",
    "Customer Service": "Customer Support",
    "Legal & Compliance": "Legal & Regulatory Compliance",
    "Operations & Security": "Facilities & Security",
    "Manufacturing": "Production & QA",
    "Construction": "Civil & Site Operations",
}


def infer_job_subcategory(
    category: Optional[str],
    title: Optional[str],
    description: Optional[str],
    current_sub: Optional[str],
) -> str:
    """Ensure every active job has a meaningful, domain-accurate job_subcategory (never 'Unknown')."""
    sub = (current_sub or "").strip()
    if sub and sub.lower() not in ("unknown", "none", "other", "n/a"):
        return sub

    cat = (category or "").strip()
    t = (title or "").lower()
    d = (description or "").lower()[:600]
    blob = f"{t} {d}"

    if cat == "Marketing":
        if any(k in blob for k in ("social media", "content", "livestream", "ផ្សាយផ្ទាល់", "tiktok", "facebook")):
            return "Social Media & Content"
        if any(k in blob for k in ("media", "communications", "pr ", "public relations")):
            return "Media & Communications"
        if any(k in blob for k in ("promoter", "event", "activation")):
            return "Brand & Field Marketing"
        return "Digital & Brand Marketing"

    if cat == "Sales":
        if any(k in blob for k in ("online sales", "e-commerce", "ecommerce")):
            return "Online & E-Commerce Sales"
        if any(k in blob for k in ("b2b", "enterprise", "erp", "account executive", "business development")):
            return "B2B & Corporate Sales"
        if any(k in blob for k in ("outdoor", "field", "regional", "rsm", "លក់ខាងក្រៅ")):
            return "Field & Regional Sales"
        return "Sales & Business Development"

    if cat == "Finance & Accounting":
        if any(k in blob for k in ("tax", "audit")):
            return "Tax & Auditing"
        if any(k in blob for k in ("financial analysis", "analyst", "treasury", "budget")):
            return "Financial Analysis"
        return "Accounting & Bookkeeping"

    if cat == "Administration":
        if any(k in blob for k in ("pa ", "personal assistant", "general manager", "executive assistant")):
            return "Executive & PA Support"
        if any(k in blob for k in ("project", "program")):
            return "Program & Project Coordination"
        return "Office & Executive Support"

    if cat == "Engineering":
        if any(k in blob for k in ("maintenance", "technician", "electrical", "mechanic", "hvac")):
            return "Maintenance & Technical"
        if any(k in blob for k in ("civil", "structural", "architect", "construction", "site")):
            return "Civil & Structural Engineering"
        return "Engineering & Maintenance"

    if cat == "Logistics & Supply Chain":
        if any(k in blob for k in ("procurement", "purchasing", "buyer", "sourcing")):
            return "Procurement & Purchasing"
        if any(k in blob for k in ("warehouse", "inventory", "order picker", "stock")):
            return "Warehouse & Inventory"
        if any(k in blob for k in ("driver", "delivery", "fleet", "ដឹកជញ្ជូន", "ដឹកទំនិញ")):
            return "Delivery & Fleet Operations"
        return "Logistics & Procurement"

    if cat == "Legal & Compliance":
        if any(k in blob for k in ("litigation", "court", "dispute")):
            return "Litigation & Legal Practice"
        if any(k in blob for k in ("compliance", "regulatory", "aml", "kyc")):
            return "Regulatory & Compliance"
        return "Legal & Regulatory Compliance"

    if cat == "Information Technology":
        if any(k in blob for k in (" ai ", "artificial intelligence", "automation", "machine learning", "data science")):
            return "AI & Data Science"
        if any(k in blob for k in ("flutter", "android", "ios", "mobile")):
            return "Mobile Development"
        if any(k in blob for k in ("backend", "python", "django", "fastapi", "java", "node", "golang")):
            return "Backend Development"
        if any(k in blob for k in ("frontend", "react", "vue", "angular", "javascript", "typescript")):
            return "Frontend Development"
        if any(k in blob for k in ("ui/ux", "figma", "product design")):
            return "UI/UX Design"
        if any(k in blob for k in ("data", "sql", "bi", "analytics")):
            return "Data Analysis"
        return "Software Engineering"

    return _DEFAULT_SUBCATEGORY_BY_CATEGORY.get(cat, "General Operations")


# ─────────────────────────────────────────────────────────────────────────────
# 4. Synonym-Aware Canonical Skill Extractor (maps text -> DB Skill names)
# ─────────────────────────────────────────────────────────────────────────────

# Maps keyword/synonym regex -> canonical Skill.name in `skills` table
SKILL_KEYWORD_RULES: List[Tuple[str, str]] = [
    # Mobile & Web & Backend
    (r"\bflutter\b", "Flutter"),
    (r"\bdart\b", "Dart"),
    (r"\breact\s*native\b", "React Native"),
    (r"\bpython\b|\bdjango\b|\bflask\b", "Python"),
    (r"\bfastapi\b", "FastAPI"),
    (r"\bjava\b(?!script)", "Java"),
    (r"\bjavascript\b|\btypescript\b|\breact\b|\bvue\b|\bangular\b|\bnode\.?js\b", "JavaScript"),
    (r"\brest\s*api\b|\bapis?\b|\bbackend\b", "REST API"),
    (r"\bpostgres(?:ql)?\b|\bsql\b|\bmysql\b|\bdatabase\b", "PostgreSQL"),
    (r"\bgit\b|\bgithub\b|\bgitlab\b", "Git"),
    (r"\bdocker\b|\bkubernetes\b|\bci/cd\b|\bdevops\b", "Docker"),
    (r"\bfirebase\b", "Firebase"),
    (r"\bcyber\s*security\b|\binformation\s+security\b|\bpenetration\b|\bsoc\b", "Cybersecurity"),
    (r"\bit\s+support\b|\bhelpdesk\b|\btechnical\s+support\b|\bnetwork\s+admin|\bsystem\s+admin|\btroubleshoot", "IT Support"),
    (r"\bdata\s+scrap|\bweb\s+scrap|\bai\s+automation\b|\bautomation\b|\bdata\s+analysis\b|\bdata\s+management\b", "Data Scraping"),

    # Design
    (r"\bui/ux\b|\bux/ui\b|\buser\s+interface\b|\buser\s+experience\b", "UI/UX"),
    (r"\bfigma\b", "Figma"),
    (r"\bgraphic\s+design|\bvisual\s+design|\bcanva\b|\bvideo\s+edit", "Graphic Design"),
    (r"\bphotoshop\b|\bpsd\b", "Adobe Photoshop"),
    (r"\billustrator\b|\badobe\s+ai\b", "Adobe Illustrator"),

    # Finance & Accounting
    (r"\baccount(?:ing|ant)\b|\bbookkeep|\bគណនេយ្យ", "Accounting"),
    (r"\btax(?:ation)?\b|\bvat\b|\bពន្ធ", "Tax Compliance"),
    (r"\bfinancial\s+report|\bmonth-?end\s+clos|\bbalance\s+sheet\b", "Financial Reporting"),
    (r"\bfinancial\s+analy|\bbudget(?:ing)?\b|\bforecasting\b|\bfinance\b", "Financial Analysis"),
    (r"\bquickbooks\b|\bxero\b|\bsap\b|\berp\b", "QuickBooks"),
    (r"\baudit(?:ing|or)?\b", "Auditing"),

    # Banking
    (r"\bcredit\s+(?:analysis|officer|assessment|risk)\b", "Credit Analysis"),
    (r"\bloan\s+(?:officer|processing)\b|\bmicrofinance\b|\bmfi\b", "Loan Processing"),
    (r"\bteller\b|\bcashier\b", "Teller Operations"),
    (r"\bkyc\b|\baml\b|\bcompliance\b", "KYC Compliance"),
    (r"\brisk\s+(?:assessment|management|officer)\b", "Risk Assessment"),

    # Marketing
    (r"\bdigital\s+marketing\b|\bmarketing\b|\bទីផ្សារ", "Digital Marketing"),
    (r"\bsocial\s+media\b|\bfacebook\b|\btiktok\b|\binstagram\b|\blivestream|\bផ្សាយផ្ទាល់", "Social Media Management"),
    (r"\bcontent\s+(?:creation|marketing|intern|writer|creator)\b|\bmedia\s+and\s+communications?\b", "Content Marketing"),
    (r"\bseo\b|\bsem\b|\bgoogle\s+ads\b", "SEO"),
    (r"\bcopywrit|\bpress\s+release\b|\bstorytelling\b", "Copywriting"),
    (r"\bbrand(?:ing)?\b|\bpromoter\b|\bcampaign\b", "Brand Strategy"),

    # Sales
    (r"\bsales\b|\baccount\s+executive\b|\bលក់", "B2B Sales"),
    (r"\bbusiness\s+development\b|\bclient\s+acquisition\b|\bpartnership", "Business Development"),
    (r"\blead\s+generation\b|\bprospecting\b|\bcold\s+call", "Lead Generation"),
    (r"\bnegotiat", "Negotiation"),
    (r"\bcrm\b|\bsalesforce\b|\bhubspot\b", "CRM"),

    # HR & Admin
    (r"\brecruit(?:ment|er)\b|\btalent\s+acquisition\b|\bhr\s+(?:officer|manager|specialist|assistant|coordinator|intern|executive|admin)\b|\bhuman\s+resources?\s+(?:officer|manager|specialist|management)\b", "Recruitment"),
    (r"\blabor\s+law\b|\blabour\s+law\b|\bhr\s+compliance\b|\blegal\b|\blitigation\b", "Labor Law Compliance"),
    (r"\bpayroll\b", "Payroll Management"),
    (r"\badmin(?:istration|istrative)?\b|\bpersonal\s+assistant\b|\bpa\s+to\b|\bexecutive\s+assistant\b|\boffice\s+manage|\bcoordinator\b|\bproject\s+intern\b|\bprogram\s+intern\b", "Office Administration"),

    # Productivity, Languages & Customer Service
    (r"\bexcel\b|\bms\s+office\b|\bmicrosoft\s+office\b|\bspreadsheet\b|\bword\b|\bpowerpoint\b", "Microsoft Excel"),
    (r"\bcustomer\s+(?:service|support|care|relations?)\b|\bclient\s+service\b|\breception|\bfront\s+desk\b", "Customer Service"),
    (r"\benglish\b|\bfluent\s+in\s+english\b|\bielts\b|\bchinese-speaking\b|\bbilingual\b|\bcommunication\s+skills?\b", "English Communication"),
    (r"\bkhmer\b|ភាសាខ្មែរ|[\u1780-\u17FF]{6,}", "Khmer Communication"),
]

_COMPILED_SKILL_RULES = [
    (re.compile(pattern, re.IGNORECASE), canonical_name)
    for pattern, canonical_name in SKILL_KEYWORD_RULES
]

# Never auto-tag accidental test skills
_IGNORED_SKILL_NAMES = {"tea sting", "rest apis"}


_SKILL_STRIP_URL_RE = re.compile(r"https?://\S+|www\.\S+|\S+@\S+|(?<!\w)@[A-Za-z0-9_]+", re.IGNORECASE)
_SKILL_FOOTER_RE = re.compile(
    r"^(?:how\s+to\s+apply|send\s+your\s+cv|apply\s+via|telegram|email|tel|phone|address|source|chinese\s+channel|follow\s+us|more\s+details)\b",
    re.IGNORECASE,
)


def _strip_contact_boilerplate(text: str) -> str:
    """Remove URLs, emails, handles, and contact/apply footer lines before skill extraction."""
    kept: List[str] = []
    for raw_line in text.splitlines():
        line = _SKILL_STRIP_URL_RE.sub(" ", raw_line).strip()
        if not line or _SKILL_FOOTER_RE.match(line):
            continue
        kept.append(line)
    return "\n".join(kept)


def extract_canonical_skill_names(
    title: Optional[str],
    description: Optional[str],
    available_skill_names: Iterable[str],
    explicit_skills: Optional[Sequence[str]] = None,
    max_skills: int = 8,
) -> List[str]:
    """
    Extract canonical DB skill names from title + description + explicit_skills
    using both exact matching and the synonym rule table.
    """
    # Map lowercase -> exact DB casing
    canonical_lookup = {
        name.strip().lower(): name.strip()
        for name in available_skill_names
        if name and name.strip().lower() not in _IGNORED_SKILL_NAMES
    }

    title_text = title or ""
    desc_text = _strip_contact_boilerplate(description or "")
    full_text = f"{title_text}\n{desc_text}"

    matched: List[str] = []
    seen: set[str] = set()

    def _add(name: str) -> None:
        key = name.strip().lower()
        if key in canonical_lookup and key not in seen:
            seen.add(key)
            matched.append(canonical_lookup[key])

    # 1. Explicit skills passed by scraper
    for raw in explicit_skills or []:
        _add(raw)

    # 2. Title-first synonym rules (highest relevance)
    for regex, skill_name in _COMPILED_SKILL_RULES:
        if regex.search(title_text):
            _add(skill_name)

    # 3. Full-text synonym rules
    for regex, skill_name in _COMPILED_SKILL_RULES:
        if len(matched) >= max_skills:
            break
        if regex.search(full_text):
            _add(skill_name)

    # 4. Exact DB skill name fallback (for any new skills added to DB later)
    if len(matched) < max_skills:
        low_full = full_text.lower()
        for key, exact_name in canonical_lookup.items():
            if len(matched) >= max_skills:
                break
            if key in seen or len(key) < 3:
                continue
            if re.search(rf"\b{re.escape(key)}\b", low_full):
                _add(exact_name)

    return matched[:max_skills]
