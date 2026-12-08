"""
backend/app/services/bilingual_search.py
========================================
Cross-lingual Khmer <-> English query expansion for real-time job search.

When a user types a keyword in Khmer (e.g., 'គណនេយ្យ', 'លក់', 'កម្មសិក្សា', 'ភ្នំពេញ')
or English (e.g., 'accounting', 'sales', 'internship', 'phnom penh'), this service
expands the query to match listings written in EITHER language.
"""

from __future__ import annotations

import re
from typing import List, Tuple

# Bidirectional synonym groups: any match in a group expands to all terms in that group
_BILINGUAL_GROUPS: List[Tuple[str, ...]] = (
    # Roles & Domains
    ("accounting", "accountant", "acc", "finance", "គណនេយ្យ", "គណនេយ្យករ", "ហិរញ្ញវត្ថុ"),
    ("tax", "audit", "ពន្ធ", "ពន្ធដារ", "សវនកម្ម"),
    ("sales", "លក់", "ផ្នែកលក់", "បុគ្គលិកលក់"),
    ("marketing", "mkt", "social media", "ទីផ្សារ", "ផ្សព្វផ្សាយ", "ផ្សាយផ្ទាល់"),
    ("admin", "adm", "administration", "assistant", "រដ្ឋបាល", "ជំនួយការ", "ស្មៀន"),
    ("internship", "intern", "trainee", "កម្មសិក្សា", "អ្នកហាត់ការ", "បុគ្គលិកកម្មសិក្សា"),
    ("it", "dev", "developer", "programmer", "software", "web", "flutter", "អ្នកសរសេរកម្មវិធី", "ព័ត៌មានវិទ្យា", "អាយធី"),
    ("fe", "frontend", "front-end", "react", "vue"),
    ("be", "backend", "back-end", "api"),
    ("qa", "tester", "quality assurance"),
    ("ba", "business analyst"),
    ("pm", "project manager", "product manager"),
    ("design", "designer", "graphic", "ui", "ux", "ui/ux", "រចនា", "ឌីហ្សាញ"),
    ("hr", "human resources", "recruitment", "ធនធានមនុស្ស", "ជ្រើសរើសបុគ្គលិក"),
    ("banking", "bank", "credit", "loan", "teller", "ធនាគារ", "ឥណទាន", "មីក្រូហិរញ្ញវត្ថុ"),
    ("education", "teacher", "academic", "tutor", "គ្រូបង្រៀន", "បង្រៀន", "អប់រំ"),
    ("engineering", "engineer", "technician", "maintenance", "វិស្វករ", "ជាង", "បច្ចេកទេស"),
    ("hospitality", "hotel", "barista", "chef", "receptionist", "សណ្ឋាគារ", "ទេសចរណ៍", "ភោជនីយដ្ឋាន"),
    ("healthcare", "medical", "nurse", "dentist", "pharmacy", "lab", "ពេទ្យ", "គិលានុបដ្ឋាយិកា", "ទន្តបណ្ឌិត", "សុខាភិបាល"),
    ("logistics", "delivery", "driver", "warehouse", "procurement", "ដឹកជញ្ជូន", "ឃ្លាំង", "អ្នកបើកបរ"),
    ("customer service", "cs", "support", "call center", "សេវាកម្មអតិថិជន", "បម្រើអតិថិជន"),
    ("legal", "law", "compliance", "litigation", "ច្បាប់", "មេធាវី"),
    ("security", "guard", "សន្តិសុខ"),
    ("manager", "supervisor", "director", "អ្នកគ្រប់គ្រង", "ប្រធាន"),
    ("chinese", "ចិន", "ភាសាចិន"),
    ("english", "អង់គ្លេស", "ភាសាអង់គ្លេស"),
    # Common Cambodian Company Shortcuts
    ("ac", "acleda", "acleda bank", "accounting", "accountant"),
    ("aba", "aba bank"),
    ("kb", "kb prasac", "prasac"),
    ("cm", "chip mong"),
    ("wing", "wing bank"),
    ("amk", "amk microfinance"),
    # Locations (including common Cambodia abbreviations)
    ("phnom penh", "pp", "ភ្នំពេញ"),
    ("siem reap", "sr", "សៀមរាប"),
    ("battambang", "btb", "បាត់ដំបង"),
    ("sihanoukville", "shv", "preah sihanouk", "ព្រះសីហនុ", "កំពង់សោម"),
    ("kandal", "កណ្តាល"),
    ("kampot", "កំពត"),
    ("remote", "ពីចម្ងាយ", "ធ្វើការពីផ្ទះ"),
)

# Dedicated company shortcut expansions for /api/v1/companies?q=...
_COMPANY_SHORTCUTS: List[Tuple[str, ...]] = (
    ("ac", "acle", "acleda", "acleda bank"),
    ("aba", "aba bank", "advanced bank of asia"),
    ("kb", "kb prasac", "prasac"),
    ("cm", "chip mong", "chip mong land", "chip mong bank"),
    ("wing", "wing bank"),
    ("amk", "amk microfinance"),
    ("giz", "giz cambodia"),
    ("vtech", "vtech software"),
    ("smart", "smart axiata"),
    ("cellcard", "camgsm"),
)


def _term_matches_query(term: str, low: str) -> bool:
    """Match ASCII terms on word boundaries (avoiding 'it' inside 'hospitality'/'security')
    and Khmer terms via substring containment (since Khmer has no inter-word spaces)."""
    if term == low:
        return True
    if term.isascii():
        return bool(re.search(rf"\b{re.escape(term)}\b", low))
    return term in low


def expand_bilingual_terms(raw_query: str) -> List[str]:
    """
    Return the original search string plus any cross-lingual Khmer/English
    equivalents (exact-group priority first, deduplicated, capped at 10 terms).
    """
    cleaned = (raw_query or "").strip()
    if not cleaned:
        return []

    low = cleaned.lower()
    terms: List[str] = [cleaned]
    seen = {low}

    # Rank matching groups by longest matched term first (so compound Khmer terms like
    # 'មីក្រូហិរញ្ញវត្ថុ' beat shorter substrings like 'ហិរញ្ញវត្ថុ')
    scored_groups = []
    for group in _BILINGUAL_GROUPS:
        matched_lens = [len(term) for term in group if _term_matches_query(term, low)]
        if matched_lens:
            scored_groups.append((max(matched_lens), low in group, group))

    scored_groups.sort(key=lambda item: (item[1], item[0]), reverse=True)

    for _, _, group in scored_groups:
        for alias in group:
            if alias not in seen:
                seen.add(alias)
                terms.append(alias)
            if len(terms) >= 10:
                return terms
    return terms


def expand_company_terms(raw_query: str) -> List[str]:
    """Expand short/abbreviated company queries (e.g. 'ac'/'AC', 'aba'/'ABA', 'kb')
    case-insensitively while preserving the original query."""
    cleaned = (raw_query or "").strip()
    if not cleaned:
        return []
    low = cleaned.lower()
    terms: List[str] = [cleaned]
    seen = {low}
    for group in _COMPANY_SHORTCUTS:
        if any(_term_matches_query(term, low) for term in group):
            for alias in group:
                if alias not in seen:
                    seen.add(alias)
                    terms.append(alias)
    return terms
