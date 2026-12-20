"""
backend/app/services/job_classifier.py
======================================
Smart 4-Tier Hybrid Job Classification Engine
(Bilingual Rules -> Local MiniLM -> Qwen 27B Primary AI -> Gemini Flash Backup).

Pipeline (in order):
1. Receives normalized job data (title, company, description).
2. Tier 1 (Deterministic local bilingual engine): Python rule-based classifier (English + Khmer).
   - High-precision title-first regex rules across 14 domains (returns classification_source = 'rule').
   - Instant (<1 ms), $0 cost, works 100% offline.
3. Tier 2 (Local free AI semantic engine): paraphrase-multilingual-MiniLM-L12-v2 zero-shot.
   - Activated only when rules return 'Unknown' on a specific (non-generic) title and cosine + margin pass thresholds.
   - Cached singleton model (100% local, offline, $0 cost); returns classification_source = 'minilm'.
4. Tier 3 (Primary Smart LLM Rescue): Qwen 3.8 27B (`qwen/qwen3.8-27b`) via Groq / OpenAI-compatible API.
   - Activated only when Rules + MiniLM still return 'Unknown' on non-empty postings.
   - Strictly validates category/subcategory/level/work_arrangement against taxonomy & confidence threshold.
   - Returns classification_source = 'qwen'.
5. Tier 4 (Automatic LLM Backup): Gemini Flash API when Qwen is unconfigured/unavailable.
   - Returns classification_source = 'gemini'.
6. Returns a typed dictionary with:
   - job_category
   - job_subcategory
   - job_level
   - work_arrangement (inferred if missing)
   - classification_confidence
   - classification_source ('rule' | 'minilm' | 'qwen' | 'gemini')
"""

import os
import re
import logging
from typing import Dict, Any, Optional, Tuple

import numpy as np

logger = logging.getLogger(__name__)

CONFIDENCE_THRESHOLD = float(os.getenv("AI_CLASSIFIER_CONFIDENCE_THRESHOLD", "0.65"))
MINILM_MIN_COSINE = 0.40
MINILM_MIN_MARGIN = 0.035

# ─────────────────────────────────────────────────────────────────────────────
# 1. Classification Taxonomies & Criteria
# ─────────────────────────────────────────────────────────────────────────────

JOB_CATEGORY_CRITERIA = {
    "Information Technology": "Software development, programming, IT support, cloud infrastructure, systems, computer science, mobile/web engineering.",
    "Finance & Accounting": "Accounting, bookkeeping, financial analysis, auditing, tax reporting, payroll management.",
    "Banking": "Commercial banking, credit assessment, loan officers, teller services, microfinance institutions (MFI).",
    "Marketing": "Digital marketing, social media management, brand strategy, advertising campaigns, SEO/content creation.",
    "Sales": "Business development, account executive, outdoor sales, retail sales, lead generation, client acquisitions.",
    "Human Resources": "Recruitment, talent acquisition, employee relations, HR administration, training and development.",
    "Administration": "Office management, administrative assistant, document control, reception, general clerical work.",
    "Education": "Teaching, lecturing, curriculum development, academic coordination, tutoring, training institutes.",
    "Engineering": "Civil engineering, electrical engineering, mechanical engineering, architecture, construction design.",
    "Healthcare": "Medical staff, nursing, pharmacy, clinical practice, public health, laboratory technicians.",
    "Hospitality & Tourism": "Hotel management, front desk, travel agency, tour operations, food & beverage (F&B) service.",
    "Customer Service": "Call center, customer support, helpdesk, client care, issue resolution.",
    "Logistics & Supply Chain": "Warehouse management, shipping, freight forwarding, inventory control, procurement.",
    "Manufacturing": "Factory operations, production line, quality assurance (QA) in manufacturing, garment production.",
    "Construction": "Site supervisor, construction worker, contractor, building inspection, site safety.",
    "Other": "Occupations and roles that do not clearly fit into any of the predefined primary categories.",
}

IT_SUBCATEGORY_CRITERIA = {
    "Mobile Development": "iOS, Android, Flutter, Dart, React Native, Swift, Kotlin mobile app engineering.",
    "Web Development": "Full stack, web applications, general web developer, PHP, Laravel, WordPress, web platforms.",
    "Frontend Development": "Client-side web development, React, Vue, Angular, HTML/CSS, JavaScript/TypeScript UI.",
    "Backend Development": "Server-side architecture, APIs, Node.js, Python, Java, Go, databases, microservices.",
    "Full Stack Development": "Both frontend and backend development across the entire web application stack.",
    "Software Engineering": "Core software design, algorithmic systems, C/C++, embedded systems, desktop software.",
    "UI/UX Design": "User interface, user experience, Figma, wireframing, product design, user research.",
    "Data Analysis": "Data analytics, business intelligence, SQL, Excel reports, PowerBI, Tableau.",
    "Data Science": "Machine learning, AI, statistical modeling, Python data science libraries, predictive algorithms.",
    "Cybersecurity": "Information security, penetration testing, network security, security audits, SOC.",
    "Network Administration": "Cisco, routers, switches, LAN/WAN, system administration, server maintenance.",
    "IT Support": "Technical helpdesk, hardware troubleshooting, workstation setup, office IT support.",
    "DevOps": "CI/CD pipelines, Docker, Kubernetes, AWS/GCP, infrastructure as code, cloud operations.",
    "Other": "Technical computing roles that do not map directly to these subcategories.",
}

JOB_LEVEL_CRITERIA = {
    "Internship": "Student internship, trainee, apprentice, educational practical placement with zero or minimal prior experience.",
    "Entry-level": "Fresh graduates, 0-1 year experience, foundational knowledge, supervised tasks.",
    "Junior": "1-2 years experience, working knowledge, developing independence in standard assignments.",
    "Mid-level": "2-4 years experience, autonomous execution, proficient problem solver.",
    "Senior": "4+ years experience, architectural guidance, mentoring, advanced technical ownership.",
    "Manager": "Team management, operational responsibility, budgeting, leading personnel.",
    "Director": "Strategic leadership, head of department, executive oversight, business alignment.",
    "Unknown": "Seniority level is not mentioned or cannot be determined from the posting.",
}

WORK_ARRANGEMENT_CRITERIA = {
    "On-site": "Work performed primarily or exclusively at physical office or company premises.",
    "Remote": "Work performed 100% from home or anywhere without physical office attendance required.",
    "Hybrid": "Combination of partial days in physical office and partial days remote from home.",
    "Unknown": "Work arrangement is not specified in the description.",
}


# ─────────────────────────────────────────────────────────────────────────────
# 2. Shared Attribute Normalization & Local Python Rule-Based Fallback Engine
# ─────────────────────────────────────────────────────────────────────────────

_URL_RE = re.compile(r'https?://\S+|www\.\S+', re.IGNORECASE)
_EMAIL_RE = re.compile(r'\S+@\S+')
_HANDLE_RE = re.compile(r'(?<!\w)@[A-Za-z0-9_]+')
_FOOTER_LINE_RE = re.compile(
    r'^(?:chinese\s+channel|explore\s+jobs|join\s+for\s+more|source|follow\s+us)\s*:',
    re.IGNORECASE,
)


def _strip_boilerplate(text: Optional[str]) -> str:
    """Remove URLs, emails, Telegram handles, and promo footers before NLP/rule matching."""
    if not text:
        return ""
    kept: list[str] = []
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or _FOOTER_LINE_RE.match(line):
            continue
        line = _URL_RE.sub(" ", line)
        line = _EMAIL_RE.sub(" ", line)
        line = _HANDLE_RE.sub(" ", line)
        if line.strip():
            kept.append(line.strip())
    return "\n".join(kept)


def normalize_work_arrangement(
    raw_val: Optional[str] = None,
    title: str = "",
    text: str = "",
    default: str = "on-site",
) -> str:
    """Standardize work arrangement using word boundaries and stripped boilerplate."""
    clean_body = _strip_boilerplate(text)
    combined = f"{raw_val or ''} {title} {clean_body}".lower()
    if re.search(r'\b(?:remote|remote-first|work\s+from\s+home|wfh|telecommute)\b|ធ្វើការពីផ្ទះ', combined):
        return "remote"
    if re.search(r'\bhybrid\b|ចម្រុះ', combined):
        return "hybrid"
    if re.search(r'\b(?:on[\s\-]?site|onsite|office[\s\-]?based|in[\s\-]?office)\b|នៅការិយាល័យ', combined):
        return "on-site"
    return default


def normalize_job_type(
    job_type_raw: Optional[str] = None,
    title: str = "",
    text: str = "",
) -> str:
    """Standardize job_type to snake_case without false 'international'/'internal' intern hits."""
    clean_raw = _strip_boilerplate(job_type_raw or "").lower()
    clean_title = _strip_boilerplate(title).lower()
    clean_body = _strip_boilerplate(text).lower()

    # Check explicit internship markers on title, structured type field, or vacancy headers ONLY
    intern_pat = r'\b(?:intern|interns|internship|trainee|apprentice)\b|អ្នកហាត់ការ|កម្មសិក្សា'
    if re.search(intern_pat, f"{clean_raw} {clean_title}"):
        return "internship"
    if re.search(r'\[\s*internship(?:\s+&\s+volunteering)?\s+opportunity\s*\]|opportunities\s+for\s+interns|open\s+internship\s+positions', clean_body):
        return "internship"

    combined = f"{clean_raw} {clean_title} {clean_body}"
    if re.search(r'\bpart[\s\-]?time\b|ក្រៅម៉ោង', combined):
        return "part_time"
    if re.search(r'\bfreelance\b', combined):
        return "freelance"
    if re.search(r'\b(?:contract|temporary)\b|កិច្ចសន្យា', combined):
        return "contract"
    return "full_time"


def canonicalize_experience_level(
    level_raw: Optional[str] = None,
    seniority_raw: Optional[str] = None,
    title: str = "",
    fallback: str = "entry",
) -> str:
    """Map classification or scraped seniority labels to canonical lowercase API filter tokens."""
    combined = f"{level_raw or ''} {seniority_raw or ''}".strip().lower()
    if not combined or combined == "unknown":
        combined = (title or "").strip().lower()
    if re.search(r'\b(?:intern|internship|trainee|apprentice)\b|កម្មសិក្សា|អ្នកហាត់ការ', combined):
        return "internship"
    if re.search(r'\b(?:entry[\s\-]?level|entry|fresh|graduate|student)\b', combined):
        return "entry"
    if re.search(r'\b(?:junior|jr\.?|associate)\b', combined):
        return "junior"
    if re.search(r'\b(?:mid[\s\-]?level|mid)\b', combined):
        return "mid"
    if re.search(r'\b(?:assistant\s+to\s+(?:the\s+)?(?:general\s+)?manager|manager\s+assistant)\b', combined):
        return "junior"
    if re.search(r'\b(?:director|head\s+of|vp|chief|manager)\b', combined):
        return "manager"
    if re.search(r'\b(?:senior|sr\.?|lead|principal)\b|\bstaff\s+(?:engineer|developer|scientist|architect)\b', combined):
        return "senior"
    return fallback


_IT_CATEGORY_RE = re.compile(
    r'\b(?:(?<!curriculum\s)developer|developper|développeur|software|programmer|flutter|dart|react|python|typescript|javascript|backend|back-end|frontend|front-end|full[\s\-]?stack|java|devops|cloud|kubernetes|docker|ci/cd|sysadmin|system\s+admin(?:istrator)?|cyber\s*security|cybersecurity|soc\s+analyst|penetration\s+testing|infosec|ui/ux|ux/ui|ux\s+designer|ui\s+designer|figma|database|datenbank|data\s+warehouse|etl\s+developer|bi\s+(?:developer|analyst)|data\s+engineer(?:ing)?|data\s+scien(?:ce|tist)|machine\s+learning|deep\s+learning|data\s+analyst|data\s+and\s+knowledge\s+management|mobile\s+application|system\s+development|digital\s+systems?|principal\s+engineer|staff\s+engineer|ios|android|it\s+(?:support|specialist|supervisor|manager|officer)|helpdesk|computer\s+technician|hardware\s+support|network\s+(?:engineer|admin|administrator|security|architect)|ccna|cisco|coder)\b|អ្នកសរសេរកម្មវិធី|ព័ត៌មានវិទ្យា|អភិវឌ្ឍន៍កម្មវិធី',
    re.IGNORECASE,
)

_IT_SUBCATEGORY_RULES = [
    ("Full Stack Development", re.compile(r'\b(?:full[\s\-]?stack)\b', re.IGNORECASE)),
    ("Mobile Development", re.compile(r'\b(?:flutter|dart|android|ios|react\s+native|swift|kotlin|mobile\s+(?:application|app|developer|engineer))\b', re.IGNORECASE)),
    ("Frontend Development", re.compile(r'\b(?:frontend|front-end|react|vue|angular|html|css|typescript|javascript)\b', re.IGNORECASE)),
    ("Backend Development", re.compile(r'\b(?:backend|back-end|node\.?js|django|fastapi|laravel|golang|spring\s*boot|java|switch\s+officer)\b', re.IGNORECASE)),
    ("UI/UX Design", re.compile(r'\b(?:ui/ux|ux/ui|ui\s+designer|ux\s+designer|ui/ux\s+designer|figma)\b', re.IGNORECASE)),
    ("DevOps", re.compile(r'\b(?:devops|docker|kubernetes|aws|cloud|ci/cd)\b', re.IGNORECASE)),
    ("Data Science", re.compile(r'\b(?:data\s+scien(?:ce|tist)|machine\s+learning|deep\s+learning)\b', re.IGNORECASE)),
    ("Data Analysis", re.compile(r'\b(?:data\s+warehouse|bi\s+developer|data\s+analyst|data\s+analysis|data\s+engineer(?:ing)?|data\s+and\s+knowledge\s+management|bi\s+analyst|power\s*bi|tableau|sql\s+analyst|datenbank)\b', re.IGNORECASE)),
    ("Cybersecurity", re.compile(r'\b(?:cyber\s*security|cybersecurity|penetration\s+testing|infosec|soc\s+analyst)\b', re.IGNORECASE)),
    ("IT Support", re.compile(r'\b(?:it\s+support|helpdesk|hardware\s+support|computer\s+technician)\b', re.IGNORECASE)),
    ("Network Administration", re.compile(r'\b(?:network\s+(?:engineer|admin|administrator|security)|cisco|ccna|system\s+admin(?:istrator)?|sysadmin)\b', re.IGNORECASE)),
]

# Ordered carefully: specific domain roles before generic business/admin/HR terms
_CATEGORY_RULES = [
    ("Information Technology", _IT_CATEGORY_RE),
    ("Healthcare", re.compile(r'\b(?:nurse|doctor|pharmacist|medical|clinic|hospital|patient\s+care|lab\s+technician|dentist|dental|orthodontic|public\s+health)\b|ពេទ្យ|ទន្តបណ្ឌិត|ធ្មេញ|វេជ្ជបណ្ឌិត|គិលានុបដ្ឋាយិកា|ឱសថការី|សុខាភិបាល|មន្ទីរពេទ្យ', re.IGNORECASE)),
    ("Education", re.compile(r'\b(?:teacher|teaching|lecturer|instructor|curriculum|academic|tutor|ielts)\b|គ្រូបង្រៀន|បង្រៀន|សាស្ត្រាចារ្យ|អប់រំ', re.IGNORECASE)),
    ("Banking", re.compile(r'\b(?:bank|branch\s+manager|relationship\s+manager|deposit\s+(?:support|officer|manager|specialist)|teller|loan\s+officer|credit\s+(?:officer|evaluation|analyst|risk)|mfi|microfinance|switch\s+officer)\b|ធនាគារ|ឥណទាន|មន្ត្រីឥណទាន|បេឡា|មីក្រូហិរញ្ញវត្ថុ', re.IGNORECASE)),
    ("Finance & Accounting", re.compile(r'\b(?:accountant|accounting|audit|auditor|tax(?:ation)?|bookkeeper|finance|financial|cost\s+and\s+planning)\b|គណនេយ្យ|គណនេយ្យករ|ហិរញ្ញវត្ថុ|សវនកម្ម|ពន្ធដារ', re.IGNORECASE)),
    ("Hospitality & Tourism", re.compile(r'\b(?:hotel|resort|front\s+desk|f&b|tourist|tourism|waiter|chef|barista|housekeeping|housekeeper|room\s+attendant|salon)\b|សណ្ឋាគារ|ទេសចរណ៍|ចុងភៅ|មេចុងភៅ|ភោជនីយដ្ឋាន|រត់តុ|អ្នកនៅតាមផ្ទះ|ថែរក្សាផ្ទះ', re.IGNORECASE)),
    ("Engineering", re.compile(r'\b(?:civil\s+engineer|electrical\s+engineer|mechanical|qs\s+engineer|quantity\s+surveyor|site\s+engineer|engineering|architect|autocad|construction|surveyor|maintenance\s+technician|hydropower|duty\s+operator|production\s+manager|manufacturing|factory\s+(?:manager|supervisor))\b|វិស្វករ|វិស្វកម្ម|ស្ថាបត្យករ|សំណង់|ជាងម៉ាស៊ីន', re.IGNORECASE)),
    ("Logistics & Supply Chain", re.compile(r'\b(?:logistics|(?<!data\s)warehouse|shipping\s+clerk|shipping|procurement|supply\s+chain|inventory|order\s+picker|packer|courier|delivery|driver|merchandiser)\b|ឃ្លាំង|ដឹកជញ្ជូន|ដឹកទំនិញ|រៀបចំទំនិញ|កង់បី|អ្នកបើកបរ|ស្តុក', re.IGNORECASE)),
    ("Marketing", re.compile(r'\b(?:marketing|social\s+media|seo|content\s+creator|copywriter|branding|brand\s+management|brand\s+executive|promoter|video\s+editor|motion\s+designer|graphic\s+designer|designer\s+intern|communications?\s+(?:and|officer|intern|specialist|coordinator)|livestream)\b|\bcommunications?\s*&|ទីផ្សារ|ផ្សព្វផ្សាយ|ប្រព័ន្ធផ្សព្វផ្សាយ|អ្នកផ្សាយផ្ទាល់|ក្រាហ្វិក', re.IGNORECASE)),
    ("Sales", re.compile(r'\b(?:sales|business\s+development|outdoor\s+sales|retail\s+sales|online\s+sales|account\s+executives?|sales\s+executives?|store\s+operations\s+supervisor)\b|លក់|បុគ្គលិកលក់|ផ្នែកលក់', re.IGNORECASE)),
    ("Human Resources", re.compile(r'\b(?:hr\s+(?:officer|manager|assistant|executive|intern|coordinator|specialist|generalist|admin(?:istrative)?|department|team)|human\s+resources?|talent\s+acquisition|recruiter|recruitment\s+(?:officer|specialist|coordinator|agency)|payroll)\b|ធនធានមនុស្ស|បុគ្គលិកធនធានមនុស្ស|ប្រាក់បៀវត្ស', re.IGNORECASE)),
    ("Customer Service", re.compile(r'\b(?:customer\s+service|call\s+center|customer\s+support|client\s+care|booth\s+assistant)\b|សេវាអតិថិជន|ផ្នែកបម្រើអតិថិជន', re.IGNORECASE)),
    ("Administration", re.compile(r'\b(?:admin(?:istration|istrative)?|office\s+clerk|receptionist|clerk|office\s+assistant|personal\s+assistant|operations\s+assistant|executive\s+assistant|assistant\s+to\s+(?:the\s+)?(?:general\s+)?manager|external\s+relations\s+assistant|translator|interpreter)\b|រដ្ឋបាល|បុគ្គលិកការិយាល័យ|ស្មៀន|ទទួលភ្ញៀវ|អ្នកបកប្រែ', re.IGNORECASE)),
]

_GENERIC_TITLES_RE = re.compile(
    r'^(?:general\s+staff|staff|intern|internship|volunteer|trainee|general\s+vacancy|អ្នកហាត់ការ)$',
    re.IGNORECASE,
)


def _detect_it_subcategory(title_clean: str, body_clean: str) -> str:
    """Resolve IT subcategory from title first, then clean body text (respecting explicit generic engineering titles)."""
    for subcat, pat in _IT_SUBCATEGORY_RULES:
        if pat.search(title_clean):
            return subcat
    if re.search(r'\b(?:linux|embedded|kernel|firmware|principal\s+engineer|staff\s+engineer|software\s+engineer|system\s+development)\b', title_clean, re.IGNORECASE):
        return "Software Engineering"
    for subcat, pat in _IT_SUBCATEGORY_RULES:
        if pat.search(body_clean):
            return subcat
    return "Software Engineering"


def _detect_job_level(title_lower: str, body_lower: str) -> str:
    """Determine career seniority level with guard against Manager Assistant vs Assistant Manager."""
    if re.search(r'\b(?:intern|internship|trainee|apprentice)\b|អ្នកហាត់ការ|កម្មសិក្សា|កម្មសិក្សាការី', title_lower):
        return "Internship"
    if re.search(r'\bvolunteer\b|អ្នកស្ម័គ្រចិត្ត', title_lower):
        return "Entry-level"
    if re.search(r'\b(?:assistant\s+to\s+(?:the\s+)?(?:general\s+)?manager|manager\s+assistant)\b', title_lower):
        return "Junior"
    if re.search(r'\b(?:director|head\s+of|vp|chief)\b|នាយក|អគ្គនាយក', title_lower):
        return "Director"
    if re.search(r'\b(?:manager|supervisor)\b|អ្នកគ្រប់គ្រង|ប្រធានផ្នែក|ប្រធាន', title_lower):
        return "Manager"
    if re.search(r'\b(?:senior|sr\.?|principal|staff\s+engineer|lead)\b|ចាស់ទុំ|បទពិសោធន៍ខ្ពស់', title_lower):
        return "Senior"
    if re.search(r'\b(?:mid|mid-level)\b', title_lower):
        return "Mid-level"
    if re.search(r'\b(?:junior|jr\.?)\b|កម្រិតដំបូង|បទពិសោធន៍១ឆ្នាំ', title_lower):
        return "Junior"
    if re.search(r'\b(?:fresh|graduate|entry|entry-level)\b|ទើបបញ្ចប់ការសិក្សា|គ្មានបទពិសោធន៍', title_lower):
        return "Entry-level"

    # Description cues when title does not specify seniority
    if re.search(r'\[\s*internship(?:\s+&\s+volunteering)?\s+opportunity\s*\]|អ្នកហាត់ការ|កម្មសិក្សា', body_lower):
        return "Internship"
    if re.search(r'\bno\s+(?:prior\s+)?(?:work\s+)?experience\s+required\b|\bfresh\s+graduates?\b|ទើបបញ្ចប់ការសិក្សា|គ្មានបទពិសោធន៍', body_lower):
        return "Entry-level"
    if re.search(r'\b(?:senior|5\+\s*years|4\+\s*years)\b|បទពិសោធន៍៤ឆ្នាំ|បទពិសោធន៍៥ឆ្នាំ', body_lower):
        return "Senior"
    if re.search(r'\b(?:junior|1\s*year)\b|បទពិសោធន៍១ឆ្នាំ', body_lower):
        return "Junior"
    return "Unknown"


def rule_based_classify(title: str, description: str, company: str = "") -> Dict[str, Any]:
    """
    Deterministic local classifier using hierarchical rules (title > clean body > company).
    Used when Jev API is unavailable or returns low confidence.
    """
    title_clean = _strip_boilerplate(title or "")
    body_clean = _strip_boilerplate(description or "")
    company_clean = _strip_boilerplate(company or "")

    category = "Unknown"
    subcategory = "Unknown"
    confidence = 0.40

    # Pass 1: Classify from title first (prevents company names & multi-job body pollution)
    if title_clean and not _GENERIC_TITLES_RE.match(title_clean.strip()):
        for cat, pat in _CATEGORY_RULES:
            if pat.search(title_clean):
                category = cat
                confidence = 0.78
                if category == "Information Technology":
                    subcategory = _detect_it_subcategory(title_clean, body_clean)
                break

    # Pass 2: Fall back to clean description body when title is generic or unmapped
    if category == "Unknown" and body_clean:
        for cat, pat in _CATEGORY_RULES:
            if pat.search(body_clean):
                category = cat
                confidence = 0.70
                if category == "Information Technology":
                    subcategory = _detect_it_subcategory(title_clean, body_clean)
                break

    # Pass 3: Last-resort weak signal from company name (excluding translator/assistant roles already matched)
    if category == "Unknown" and company_clean:
        for cat, pat in _CATEGORY_RULES:
            if pat.search(company_clean):
                category = cat
                confidence = 0.55
                if category == "Information Technology":
                    subcategory = _detect_it_subcategory(title_clean, body_clean)
                break

    level = _detect_job_level(title_clean.lower(), body_clean.lower())

    norm_arr = normalize_work_arrangement(raw_val=None, title=title_clean, text=body_clean, default="Unknown")
    arr_map = {"remote": "Remote", "hybrid": "Hybrid", "on-site": "On-site"}
    arrangement = arr_map.get(norm_arr, "Unknown")

    return {
        "job_category": category,
        "job_subcategory": subcategory,
        "job_level": level,
        "work_arrangement": arrangement,
        "classification_confidence": confidence,
        "classification_source": "rule",
    }


# ─────────────────────────────────────────────────────────────────────────────
# 3. Hybrid Classifier (Optional Jev API -> Bilingual Rules -> Local MiniLM Fallback)
# ─────────────────────────────────────────────────────────────────────────────

# Role-focused semantic anchors for local MiniLM zero-shot fallback
_MINILM_CATEGORY_ANCHORS = {
    "Information Technology": "Software engineer, mobile or web programmer, React Python Flutter Java developer, IT technician, UI UX designer, data analyst, cybersecurity specialist.",
    "Finance & Accounting": "Accountant, financial auditor, bookkeeper, tax accountant, corporate treasury, payroll finance analyst, investment banking accounting.",
    "Banking": "Commercial bank teller, loan officer, credit risk analyst, microfinance branch officer, retail banking.",
    "Marketing": "Digital marketing specialist, social media manager, content creator, graphic designer, motion designer, branding, public relations, fundraising campaign outreach.",
    "Sales": "Sales executive, business development representative, B2B or retail account executive, client sales consultant.",
    "Human Resources": "Talent acquisition recruiter, interviewing job candidates, staffing agency coordinator, employee onboarding and HR compliance officer.",
    "Administration": "Office administrator, administrative assistant, executive secretary, receptionist, document clerk, translator, interpreter, NGO program coordinator, policy project assistant.",
    "Education": "School teacher, university lecturer, academic instructor, tutor, curriculum training specialist, university scholarship student.",
    "Engineering": "Civil engineer, electrical engineer, mechanical engineer, maintenance technician, architect, quantity surveyor, environmental conservation scientist.",
    "Healthcare": "Medical doctor, registered nurse, pharmacist, dentist, clinic medical assistant, hospital lab technician, public health.",
    "Hospitality & Tourism": "Hotel front desk receptionist, executive chef, cook, restaurant waiter, barista, housekeeping attendant, tour guide.",
    "Customer Service": "Customer support representative, call center agent, client care desk, technical helpdesk support.",
    "Logistics & Supply Chain": "Warehouse supervisor, supply chain coordinator, delivery courier driver, freight shipping clerk, procurement inventory officer.",
    "Manufacturing": "Factory machine operator, garment production worker, industrial assembly line, manufacturing quality control inspector.",
    "Construction": "Building construction site supervisor, contractor foreman, concrete mason, scaffolding safety officer.",
}

_minilm_model = None
_minilm_load_failed = False
_category_anchor_matrix: Optional[np.ndarray] = None
_category_anchor_labels: Optional[list] = None
_it_subcat_anchor_matrix: Optional[np.ndarray] = None
_it_subcat_anchor_labels: Optional[list] = None


def _get_minilm_model():
    """Return shared process-wide SentenceTransformer singleton (thread-safe, saves RAM)."""
    global _minilm_model, _minilm_load_failed
    if _minilm_model is not None:
        return _minilm_model
    if _minilm_load_failed:
        return None
    try:
        from app.services.matching_engine import _get_embedding_model

        model = _get_embedding_model()
        if model is None:
            _minilm_load_failed = True
            return None
        _minilm_model = model
        return _minilm_model
    except Exception as exc:
        _minilm_load_failed = True
        logger.warning("Local MiniLM classifier model unavailable: %s", exc)
        return None


def _get_minilm_anchors() -> bool:
    """Compute and cache normalized category/subcategory anchor vectors once per process."""
    global _category_anchor_matrix, _category_anchor_labels
    global _it_subcat_anchor_matrix, _it_subcat_anchor_labels

    if _category_anchor_matrix is not None:
        return True

    model = _get_minilm_model()
    if model is None:
        return False

    try:
        labels = list(_MINILM_CATEGORY_ANCHORS.keys())
        # Embed pure role descriptions (without category-name prefixes like 'Human Resources:')
        # to avoid false lexical overlap on non-HR roles such as 'Human Rights Intern'.
        texts = list(_MINILM_CATEGORY_ANCHORS.values())
        _category_anchor_matrix = np.array(model.encode(texts, normalize_embeddings=True, show_progress_bar=False))
        _category_anchor_labels = labels

        sub_labels = [k for k in IT_SUBCATEGORY_CRITERIA.keys() if k != "Other"]
        sub_texts = [f"{k}: {IT_SUBCATEGORY_CRITERIA[k]}" for k in sub_labels]
        _it_subcat_anchor_matrix = np.array(model.encode(sub_texts, normalize_embeddings=True, show_progress_bar=False))
        _it_subcat_anchor_labels = sub_labels

        logger.info("MiniLM classifier anchor embeddings loaded (%d categories).", len(labels))
        return True
    except Exception as exc:
        logger.warning("MiniLM anchor embedding initialization failed: %s", exc)
        return False


def _minilm_classify_unknown(clean_title: str, clean_desc: str) -> Optional[Tuple[str, str, float]]:
    """
    Use local MiniLM zero-shot fallback when rule_based_classify returns 'Unknown'.
    Skips generic titles ('General Staff', 'General Vacancy') and low-margin ties.
    Returns (category, subcategory, mapped_confidence) or None if below thresholds.
    """
    title_stripped = _strip_boilerplate(clean_title).strip()
    if not title_stripped or _GENERIC_TITLES_RE.match(title_stripped):
        return None
    if not _get_minilm_anchors():
        return None

    model = _get_minilm_model()
    if model is None or _category_anchor_matrix is None or _category_anchor_labels is None:
        return None

    body_snippet = _strip_boilerplate(clean_desc).replace("\n", " ")
    body_snippet = re.sub(r'\[(?:Internship|Volunteering)[^\]]*\]\s*', '', body_snippet, flags=re.IGNORECASE)[:280]
    query_text = f"{title_stripped}. {body_snippet}".strip()

    try:
        vec = model.encode([query_text], normalize_embeddings=True, show_progress_bar=False)[0]
        scores = _category_anchor_matrix @ vec
        top2 = np.argsort(scores)[::-1][:2]
        best_cos = float(scores[top2[0]])
        margin = best_cos - float(scores[top2[1]])

        if best_cos < MINILM_MIN_COSINE or margin < MINILM_MIN_MARGIN:
            return None

        category = _category_anchor_labels[int(top2[0])]
        # Boilerplate recruitment wording ('looking to hire / join team') often pulls unrelated
        # posts toward HR; real HR posts are already handled deterministically by rules.
        if category == "Human Resources" and best_cos < 0.55:
            return None
        subcategory = "Unknown"
        if category == "Information Technology" and _it_subcat_anchor_matrix is not None and _it_subcat_anchor_labels is not None:
            sub_scores = _it_subcat_anchor_matrix @ vec
            subcategory = _it_subcat_anchor_labels[int(np.argmax(sub_scores))]

        confidence = round((best_cos + 1.0) / 2.0, 3)
        return category, subcategory, confidence
    except Exception as exc:
        logger.warning("MiniLM fallback classification failed: %s", exc)
        return None


def _build_ai_classification_prompt(
    clean_title: str,
    clean_company: str,
    body_clean: str,
) -> str:
    """Build a strict bilingual (Khmer + English) taxonomy prompt for Qwen 27B / Gemini."""
    categories_list = ", ".join(JOB_CATEGORY_CRITERIA.keys())
    levels_list = ", ".join(JOB_LEVEL_CRITERIA.keys())
    subcats_list = ", ".join(IT_SUBCATEGORY_CRITERIA.keys())
    arrangements_list = ", ".join(WORK_ARRANGEMENT_CRITERIA.keys())
    return (
        "You are a strict bilingual (Khmer + English) job classifier for JobMatch Cambodia.\n"
        "Classify this Cambodian job vacancy into ONE valid JSON object (no markdown, no explanation).\n"
        "Use exact allowed labels only:\n"
        f"- job_category (one of): [{categories_list}]\n"
        f"- job_subcategory (ONLY if job_category is 'Information Technology', else 'Unknown'; one of): [{subcats_list}]\n"
        f"- job_level (one of): [{levels_list}]\n"
        f"- work_arrangement (one of): [{arrangements_list}]\n"
        "- confidence: float between 0.0 and 0.99 (use < 0.65 if the posting is too vague).\n\n"
        "Rules:\n"
        "1. Prioritize the job title and actual duties over the company's industry name (e.g., an Accountant at a Tech company is 'Finance & Accounting', and a Translator at a Software company is 'Administration').\n"
        "2. Do not confuse Khmer hiring headers ('ជ្រើសរើសបុគ្គលិក') or HR contact emails ('hr@...') with Human Resources jobs unless the role itself is HR/Recruitment.\n"
        "3. Never invent work_arrangement or job_level if unstated; return 'Unknown'.\n\n"
        f"Title: {clean_title}\n"
        f"Company: {clean_company or 'Unknown'}\n"
        f"Description:\n{body_clean[:1600]}"
    )


def _validate_ai_classification(
    parsed: Optional[Dict[str, Any]],
    source: str,
) -> Optional[Dict[str, Any]]:
    """Validate an LLM classification JSON payload against strict taxonomies and confidence floor."""
    if not isinstance(parsed, dict):
        return None

    cat = parsed.get("job_category")
    if cat not in JOB_CATEGORY_CRITERIA:
        return None

    try:
        conf = float(parsed.get("confidence", 0.0))
    except (TypeError, ValueError):
        return None

    if conf < CONFIDENCE_THRESHOLD:
        logger.info(
            "%s classification confidence below threshold (%.2f < %.2f); ignoring.",
            source,
            conf,
            CONFIDENCE_THRESHOLD,
        )
        return None

    subcat = parsed.get("job_subcategory") if cat == "Information Technology" else "Unknown"
    if subcat not in IT_SUBCATEGORY_CRITERIA:
        subcat = "Unknown"

    level = parsed.get("job_level")
    if level not in JOB_LEVEL_CRITERIA:
        level = "Unknown"

    arrangement = parsed.get("work_arrangement")
    if arrangement not in WORK_ARRANGEMENT_CRITERIA:
        arrangement = "Unknown"

    return {
        "job_category": cat,
        "job_subcategory": subcat,
        "job_level": level,
        "work_arrangement": arrangement,
        "classification_confidence": round(max(0.50, min(0.99, conf)), 3),
        "classification_source": source,
    }


def _qwen_classify_unknown(
    clean_title: str,
    clean_desc: str,
    clean_company: str,
) -> Optional[Dict[str, Any]]:
    """
    Tier 3 primary AI rescue via Qwen 3.8 27B (`qwen/qwen3.8-27b`) ONLY when
    Rules + MiniLM still return 'Unknown' on a non-placeholder posting.
    Returns None cleanly when unconfigured, offline, low-confidence, or invalid.
    """
    from app.services.rag_llm_client import (
        generate_qwen_json,
        is_openai_compatible_configured,
    )

    if not is_openai_compatible_configured():
        return None

    title_stripped = _strip_boilerplate(clean_title).strip()
    body_clean = _strip_boilerplate(clean_desc).strip()
    if (not title_stripped or _GENERIC_TITLES_RE.match(title_stripped)) and len(body_clean) < 60:
        return None

    prompt = _build_ai_classification_prompt(clean_title, clean_company, body_clean)
    parsed = generate_qwen_json(prompt, timeout=12, max_tokens=1024)
    return _validate_ai_classification(parsed, source="qwen")


def _gemini_classify_unknown(
    clean_title: str,
    clean_desc: str,
    clean_company: str,
) -> Optional[Dict[str, Any]]:
    """
    Tier 4 automatic backup via Gemini Flash API ONLY when Rules + MiniLM + Qwen 27B
    still return 'Unknown' (or Qwen is unconfigured/unreachable) and the posting has
    enough content. Returns None cleanly when offline, disabled, or invalid.
    """
    from app.services.gemini_client import generate_json, is_gemini_configured

    if not is_gemini_configured():
        return None

    title_stripped = _strip_boilerplate(clean_title).strip()
    body_clean = _strip_boilerplate(clean_desc).strip()
    if (not title_stripped or _GENERIC_TITLES_RE.match(title_stripped)) and len(body_clean) < 60:
        return None

    prompt = _build_ai_classification_prompt(clean_title, clean_company, body_clean)
    parsed = generate_json(prompt, timeout=6.0)
    return _validate_ai_classification(parsed, source="gemini")


def _apply_ai_rescue(result: Dict[str, Any], ai_hit: Dict[str, Any]) -> None:
    """Merge a validated Tier 3 (Qwen 27B) or Tier 4 (Gemini) rescue hit into `result`."""
    result["job_category"] = ai_hit["job_category"]
    result["job_subcategory"] = ai_hit["job_subcategory"]
    if result["job_level"] == "Unknown" and ai_hit["job_level"] != "Unknown":
        result["job_level"] = ai_hit["job_level"]
    if (
        result.get("work_arrangement", "Unknown") in ("Unknown", "", None)
        and ai_hit.get("work_arrangement", "Unknown") != "Unknown"
    ):
        result["work_arrangement"] = ai_hit["work_arrangement"]
    result["classification_confidence"] = ai_hit["classification_confidence"]
    result["classification_source"] = ai_hit["classification_source"]


def classify_job(
    title: str,
    description: str,
    company: str = "",
    existing_work_arrangement: Optional[str] = None
) -> Dict[str, Any]:
    """
    Classify a job posting using a smart 4-tier hybrid pipeline:
      1. Deterministic bilingual rule-based classifier (English + Khmer) -> 'rule'
      2. Local MiniLM zero-shot fallback when rules return 'Unknown' on specific titles -> 'minilm'
      3. Qwen 3.8 27B (`qwen/qwen3.8-27b`) primary AI rescue when online -> 'qwen'
      4. Gemini Flash automatic backup if Qwen is unconfigured or unavailable -> 'gemini'
    Preserves existing work_arrangement if already specified.
    """
    clean_title = (title or "").strip()
    clean_desc = (description or "").strip()
    clean_company = (company or "").strip()

    result = rule_based_classify(clean_title, clean_desc, clean_company)
    if result["job_category"] == "Unknown":
        ml_hit = _minilm_classify_unknown(clean_title, clean_desc)
        if ml_hit is not None:
            result["job_category"], result["job_subcategory"], result["classification_confidence"] = ml_hit
            result["classification_source"] = "minilm"
        else:
            qwen_hit = _qwen_classify_unknown(clean_title, clean_desc, clean_company)
            if qwen_hit is not None:
                _apply_ai_rescue(result, qwen_hit)
            else:
                gem_hit = _gemini_classify_unknown(clean_title, clean_desc, clean_company)
                if gem_hit is not None:
                    _apply_ai_rescue(result, gem_hit)

    if existing_work_arrangement and existing_work_arrangement.lower() not in ("unknown", ""):
        result["work_arrangement"] = existing_work_arrangement
    return result

