"""
backend/app/pipeline/sources/telegram/parse.py
==============================================
Pure Stage 2 (Parse) for Telegram raw posts.

Strict module rules:
  - Reads ONLY `raw.raw_text` and `raw.raw_payload` (never touches the DB).
  - Returns `ParsedPost` in the post's OWN words (no cleaning/standardizing,
    unknown `posted`, `salary`, `deadline`, and `location` stay `None`).
  - Raises `NotAJob("reason")` to reject non-job posts (including scholarships,
    volunteering-only posts, image-only posts without Vision, and ads).
  - Optional Hybrid Gemini Flash Vision (`TELEGRAM_AI_MODE=hybrid|ai_full`)
    reads Telegram poster images ONLY when Gemini is enabled AND a post has an
    `image_url` while missing a specific role title, salary, or location.
"""

from __future__ import annotations

import re
from typing import List, Optional

from app.core.config import settings
from app.models.models import RawScrapedJob
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.tools.document_extractor import (
    extract_document_content,
    find_document_urls,
    is_document_extraction_enabled,
)
from app.pipeline.tools.telegram_vision import (
    extract_telegram_job_from_pdf_b64,
    extract_telegram_job_with_vision,
    get_telegram_ai_mode,
    is_telegram_vision_available,
)
from app.pipeline.tools.text_rules import (
    extract_contacts_list,
    extract_location_hint,
    extract_raw_deadline_hint,
    extract_raw_salary_hint,
    extract_urls,
)
from app.pipeline.tools.url_safety import safe_urlopen
from urllib.request import Request as _UrlRequest

_TELEGRAM_POST_URL_RE = re.compile(r"^https?://t\.me/([A-Za-z0-9_]{3,64})/(\d+)(?:\?.*)?$", re.IGNORECASE)


def _recover_poster_urls_from_embed(source_url: Optional[str]) -> List[str]:
    """Recover poster image URL(s) via Telegram's lightweight `?embed=1` view
    for legacy rejected raw rows whose `raw_payload` had `has_image=True` but
    no stored `image_url` (e.g. during Admin Raw Queue Retry EP-41 / EP-45)."""
    m = _TELEGRAM_POST_URL_RE.match((source_url or "").strip())
    if not m:
        return []
    embed_url = f"https://t.me/{m.group(1)}/{m.group(2)}?embed=1"
    try:
        from app.pipeline.sources.telegram.fetch import _extract_poster_image_urls
        from app.pipeline.tools.html import parse_html

        req = _UrlRequest(
            embed_url,
            headers={"User-Agent": "JobMatchCambodia/1.0 (+https://jobmatchcambodia.app)"},
        )
        with safe_urlopen(req, timeout=8.0) as resp:
            html = resp.read(256 * 1024).decode("utf-8", errors="replace")
        soup = parse_html(html)
        wrap = soup.find("div", class_="tgme_widget_message") or soup
        return _extract_poster_image_urls(wrap)
    except Exception:
        return []

# Leading decorative emojis/bullets/guillemets/zero-width spaces stripped before matching
_LEADING_DECOR_RE = re.compile(
    r"^[\s\u200b\ufeff\u2600-\u27BF\U0001F300-\U0001FAFF•▪▫●○◆◇▶►➤✓✔✅📌📍📩📧📞☎💼📣🚀🤩🎓⚙️🔥⭐✨«»<>«»\-–—:|]+"
)
_TRAILING_DECOR_RE = re.compile(
    r"[\s\u200b\ufeff\u2600-\u27BF\U0001F300-\U0001FAFF•▪▫●○◆◇✓✔✅📌📍📣🚀🤩🎓⚙️🔥⭐✨«»<>!:\-–—|]+$"
)

_POSITION_LINE_RE = re.compile(
    r"^(?:position|job\s*title|role|vacancy|តួនាទី|មុខតំណែង)\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_POSITION_LABEL_ONLY_RE = re.compile(
    r"^(?:positions?|job\s*titles?|roles?|vacanc(?:y|ies)|open\s+positions?|តួនាទី|មុខតំណែង)\s*[:៖\-–]?$",
    re.IGNORECASE,
)
_SECTION_HEADING_RE = re.compile(
    r"^(?:what\s+you(?:'ll|\s+will|\s+can)\s+(?:gain|get|learn|do)|what\s+we\s+offer|"
    r"(?:key\s+)?(?:highlights?|benefits?|perks?|requirements?|qualifications?|responsibilities?|duties?)|"
    r"how\s+to\s+apply|apply\s+now|about\s+(?:us|the\s+(?:role|company|organization|position))|"
    r"job\s+(?:description|summary|overview|details?)|contact(?:\s+(?:us|info|information))?|"
    r"for\s+inquiries|application\s+deadline|working\s+hours?|salary(?:\s+&\s+benefits?)?|"
    r"\[(?:internship|apprenticeship|job|career|hiring)\s+opportunit(?:y|ies)\])\s*[:៖\-–!]*$",
    re.IGNORECASE,
)
_KHMER_HIRING_ROLE_LINE_RE = re.compile(
    r"^(?:ពួកគេ)?កំពុងជ្រើសរើស(?:តួនាទី|មុខតំណែង)?\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_KHMER_INTERN_COMPANY_RE = re.compile(
    r"^ឱកាសការងារ(?:ហាត់ការ)?(?:ពី|របស់)?ក្រុមហ៊ុន\s*[:៖\-–]?\s*(.+)$",
    re.IGNORECASE,
)
_KHMER_INLINE_COMPANY_ROLE_RE = re.compile(
    r"^([A-Za-z0-9\u1780-\u17ff][A-Za-z0-9\u1780-\u17ff&.,'’()/\-\s«»]{1,80}?)\s+"
    r"(?:កំពុងត្រូវការជ្រើស(?:រើស)?|កំពុងជ្រើសរើស(?:បុគ្គលិក)?|ត្រូវការជ្រើសរើស(?:បុគ្គលិក)?)"
    r"(?:\s*(?:បុគ្គលិក|ថ្មី|បន្ទាន់|បន្ថែម|តួនាទី|មុខតំណែង))*\s*[:៖\-–]?\s+"
    r"(.+?)"
    r"(?=\s*(?:ឱកាសការងារ|សូម(?:ដាក់|ផ្ញើ|ទាក់ទង|ចុច)|ដាក់ពាក្យ|ចុចទីនេះ|https?://|[!\n]|$))",
    re.IGNORECASE,
)
_KHMER_GENERIC_FILLER_RE = re.compile(
    r"^(?:បុគ្គលិក|ថ្មី|បន្ទាន់|បន្ថែម|ជាច្រើននាក់|ដូចខាងក្រោម|លើមុខតំណែង.*|ផ្នែក\s*[:៖]?|តួនាទី\s*[:៖]?)$"
)
_O4C_BRACKET_HEADER_RE = re.compile(
    r"^\[([^\[\]:—–]{3,120}?)\s*:\s*([^\[\]—–]{2,90}?)\s*[—–\-]\s*Opportunity\s+for\s+Cambodia\]$",
    re.IGNORECASE,
)
_O4C_BRACKET_TITLE_ONLY_RE = re.compile(
    r"^\[([^\[\]—–]{5,140}?)\s*[—–\-]\s*Opportunity\s+for\s+Cambodia\]$",
    re.IGNORECASE,
)
_SPLIT_LINE_HIRING_ROLE_RE = re.compile(
    r"^is\s+(?:currently\s+|urgently\s+|now\s+|actively\s+)?"
    r"(?:seeking|hiring|looking\s+for|recruiting)\s+"
    r"(?:for\s+)?(?:a\s+|an\s+|\d+\s+)?(.+?)"
    r"(?:\s+candidates?\b|\s+who\s+(?:are|is|have|has|will|can|bring|love)\b|"
    r"\s+to\s+(?:join|support|lead|help|manage|oversee|drive|assist|work|grow|develop|handle)\b|"
    r"\s+in\s+[A-Z]|[!.\n]|$)",
    re.IGNORECASE,
)
_PURE_ADJECTIVE_TITLE_RE = re.compile(
    r"^(?:(?:a|an|and|or|very|highly)\s+)*"
    r"(?:creative|proactive|passionate|dynamic|motivated|dedicated|talented|driven|"
    r"ambitious|enthusiastic|qualified|experienced|energetic|skilled|reliable|"
    r"hardworking|responsible|friendly|innovative|strong|new|young)"
    r"(?:(?:\s*,\s*|\s+(?:and|or)\s+|\s+)"
    r"(?:creative|proactive|passionate|dynamic|motivated|dedicated|talented|driven|"
    r"ambitious|enthusiastic|qualified|experienced|energetic|skilled|reliable|"
    r"hardworking|responsible|friendly|innovative|strong|new|young))*$",
    re.IGNORECASE,
)
_O4C_CATEGORY_DIGEST_RE = re.compile(
    r"^\[(?:Competitions\s*&\s*Research|Jobs\s+With\s+Impact|Youth\s+Programs?|Scholarships?|Events?|Opportunities?)\s*[—–\-]\s*Opportunity\s+for\s+Cambodia\]$",
    re.IGNORECASE,
)
_FORMAT_LINE_RE = re.compile(
    r"^format\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_NON_JOB_FORMAT_RE = re.compile(
    r"\b(?:youth\s+program|volunteer|scholarship|competition|contest|exchange|fellowship|workshop|training|symposium|conference|grant|event|incubation|accelerator|bootcamp)\b",
    re.IGNORECASE,
)
_LOCATION_LABEL_PREFIX_RE = re.compile(
    r"^(?:location|place|work\s*location|address|ទីតាំង(?:រោងចក្រ|ការងារ)?)\s*[:៖\-–]\s*",
    re.IGNORECASE,
)
_INVALID_LOCATION_RE = re.compile(
    r"^(?:work\s*locations?|locations?|google\s*maps?|maps?|map\s+link|link|click\s+here|see\s+(?:poster|map|below)|tba|tbd|n/?a|none|null|unknown)$",
    re.IGNORECASE,
)
_KHMER_GENERIC_COMPANY_HIRING_RE = re.compile(
    r"^([A-Za-z0-9\u1780-\u17ff][A-Za-z0-9\u1780-\u17ff&.,'’()/\-\s«»]{1,85}?)\s*"
    r"(?:កំពុងជ្រើសរើសបុគ្គលិក|ត្រូវការ(?:ជ្រើសរើស|រើស)?បុគ្គលិក)"
    r"(?:\s*(?:ថ្មី|ជាបន្ទាន់|បន្ទាន់|បន្ថែម|ជាច្រើននាក់))*(?:\s*(?:ផ្នែក|លើមុខតំណែងដូចខាងក្រោម))?\s*[:៖!.\s]*$",
    re.IGNORECASE,
)
_GROW_CAREER_BANNER_RE = re.compile(
    r"^(?:grow\s+your\s+career\s+with|build\s+your\s+career\s+at|join\s+our\s+team\s+at)\s+(.+?)[!.\s]*$",
    re.IGNORECASE,
)
_EN_COMPANY_HIRING_HEADER_RE = re.compile(
    r"^([A-Za-z0-9][A-Za-z0-9&.,'’()/\-\s]{1,90}?)\s+is\s+"
    r"(?:currently\s+|urgent(?:ly)?\s+|now\s+|actively\s+)?"
    r"(?:hiring|recruiting|seeking|looking\s+for)"
    r"(?:\s+(?:for|the))?"
    r"(?:\s+(?:various|following|below|qualified|experienced|talented|passionate|dedicated|motivated)\s+)*"
    r"(?:\s*(?:positions?|vacancies|roles?|staff|candidates?|talents?|professionals?))?"
    r"(?:\s+(?:for|as\s+below|below))?"
    r"\s*[:៖!.\s]*$",
    re.IGNORECASE,
)
_SPLIT_IS_HIRING_RE = re.compile(
    r"^is\s+(?:currently\s+|urgent(?:ly)?\s+|now\s+|actively\s+)?"
    r"(?:hiring|recruiting|seeking|looking\s+for)"
    r"(?:\s+(?:for|the))?"
    r"(?:\s+(?:various|following|below|qualified|experienced|talented|passionate|dedicated|motivated)\s+)*"
    r"(?:\s*(?:positions?|vacancies|roles?|staff|candidates?|talents?|professionals?))?"
    r"(?:\s+(?:for|as\s+below|below))?"
    r"\s*[:៖!.\s]*$",
    re.IGNORECASE,
)
_JOB_OPP_FROM_COMPANY_RE = re.compile(
    r"^job\s+opportunit(?:y|ies)\s+(?:from|at|with)\s*[:៖\-–]?\s*(.*)$",
    re.IGNORECASE,
)
_WE_HIRING_HEADER_RE = re.compile(
    r"^we(?:'re|’re|\s+are)\s+(?:currently\s+|urgent(?:ly)?\s+|now\s+|actively\s+)?"
    r"(?:hiring|recruiting|seeking|looking\s+for)\b.*?"
    r"(?:positions?|vacancies|roles?|staff|candidates?|talents?|professionals?|below)\s*(?:for)?\s*[:៖!.\s]*$",
    re.IGNORECASE,
)
_NUMBERED_ROLE_RE = re.compile(r"^(?:[0-9]{1,2}|[១-៩]{1,2})[.)]\s*(.*)$")
_GUILLEMET_ROLE_RE = re.compile(r"^(?:[»«>]{1,2})\s*(.+?)\s*(?:[«»<]{1,2})?$")
_ROLE_TRAILING_META_RE = re.compile(
    r"(?:\s*[–—\-]\s*\d+\s*(?:positions?|posts?|pax|pac|vacancies|openings?)(?:\s*\([^)]*\))?|"
    r"\s*[\(\[]\s*(?:\d+\s*(?:pax|pac|positions?|posts?|vacancies|openings?|staff)|urgent|phnom\s+penh(?:\s*&\s*provinces?)?|siem\s+reap|battambang|kandal|all\s+provinces?)\s*[\)\]]|"
    r"\s*,\s*\d+\s*k\s*(?:up|\+)?|"
    r"\s*\$\s*\d[\d,]*(?:\s*[-–—~]\s*\$?\s*\d[\d,]*)?)+$",
    re.IGNORECASE,
)
_APPLY_SECTION_STOP_RE = re.compile(
    r"^(?:apply\s+now|how\s+to\s+apply|contact(?:\s+us)?|tel|phone|email|telegram|address|location|more\s+detail)\b",
    re.IGNORECASE,
)
_STOPWORD_ROLES = {"for", "a", "an", "to", "us", "the", "of", "in", "at", "and", "or", "with"}
_OFFICIAL_CHANNEL_COMPANIES = {
    "@ababankcareer": "ABA Bank",
    "@lolccareers": "LOLC Cambodia",
    "@cmsmcareers": "Chip Mong Supermarket",
}
_KHMER_NON_TITLE_PREFIX_RE = re.compile(
    r"^(?:អត្ថប្រយោជន៍|បំណាច់ឆ្នាំ|លុយអតីតភាព|រ៉ាប់រង|លក្ខខណ្ឌ|តម្រូវការ|"
    r"ដាក់ពាក្យ|តេលេក្រាម|ទីតាំង|ចំពោះបេក្ខជន|ប្រភព|តាមដាន|ទំនាក់ទំនង|"
    r"កម្រិតវប្បធម៌|ទទួលបានប្រាក់ខែ|មានមធ្យោបាយ|សម្រាប់ព័ត៌មានលម្អិត|"
    r"សូមមើលឯកសារភ្ជាប់|ស្វែងរកការងារថ្មីៗ|រៀបចំប្រវត្តិរូប|"
    r"ផ្តល់ជូននូវឱកាសការងារ|សូមចុច\s*like|ចុច\s*like)",
    re.IGNORECASE,
)
_COMPANY_LINE_RE = re.compile(
    r"^(?:company|organization|employer|ក្រុមហ៊ុន)\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_LOCATION_LINE_RE = re.compile(
    r"^(?:location|place|work\s*location|ទីតាំង(?:រោងចក្រ|ការងារ)?)\s*[:៖\-–]\s*(.+)$",
    re.IGNORECASE,
)
_AT_COMPANY_RE = re.compile(
    r"\bat\s+([A-Z][A-Za-z0-9&.,'’\-\s]{2,60}?)(?:\s+in\b|\s*[-|•\n]|$)"
)
_COMPANY_HIRING_ROLE_RE = re.compile(
    r"^([A-Za-z0-9][A-Za-z0-9&.,'’()/\-\s]{1,80}?)\s+is\s+"
    r"(?:currently\s+|urgently\s+|now\s+|actively\s+)?"
    r"(?:seeking|hiring|looking\s+for|recruiting)(?:\s*[:៖\-–]\s*|\s+)"
    r"(?:for\s+)?(?:a\s+|an\s+|\d+\s+)?(.+?)"
    r"(?:\s+candidates?\b|\s+who\s+(?:are|is|have|has|will|can|bring|love)\b|"
    r"\s+to\s+(?:join|support|lead|help|manage|oversee|drive|assist|work|grow|develop|handle)\b|"
    r"\s+in\s+[A-Z]|[!.\n]|$)",
    re.IGNORECASE,
)
_COMPANY_URGENTLY_SEEKS_RE = re.compile(
    r"^([A-Za-z0-9][A-Za-z0-9&.,'’()/\-\s]{1,80}?)\s+"
    r"(?:urgently\s+|currently\s+|now\s+|actively\s+)?"
    r"(?:seeks|hires|recruits)(?:\s*[:៖\-–]\s*|\s+)"
    r"(?:for\s+)?(?:a\s+|an\s+|\d+\s+)?(.+?)"
    r"(?:\s+candidates?\b|\s+who\s+(?:are|is|have|has|will|can|bring|love)\b|"
    r"\s+to\s+(?:join|support|lead|help|manage|oversee|drive|assist|work|grow|develop|handle)\b|"
    r"\s+in\s+[A-Z]|[!.\n]|$)",
    re.IGNORECASE,
)
_WE_HIRING_ROLE_RE = re.compile(
    r"^(?:.*?)(?:we(?:'re|’re|\s+are))\s+(?:currently\s+|urgently\s+|now\s+|actively\s+)?"
    r"(?:seeking|hiring|looking\s+for|recruiting)(?:\s*[:៖\-–]\s*|\s+)"
    r"(?:for\s+)?(?:a\s+|an\s+|\d+\s+)?(.+?)"
    r"(?:\s+candidates?\b|\s+who\s+(?:are|is|have|has|will|can|bring|love)\b|"
    r"\s+to\s+(?:join|support|lead|help|manage|oversee|drive|assist|work|grow|develop|handle)\b|"
    r"\s+in\s+[A-Z]|[!.\n]|$)",
    re.IGNORECASE,
)
_GENERIC_TEASER_TITLE_RE = re.compile(
    r"^(?:exciting\s+job\s+opportunit(?:y|ies).*|job\s+opportunit(?:y|ies).*|"
    r"your\s+next\s+career\s+opportunit(?:y|ies).*|"
    r"join\s+.+\s+and\s+become\s+part\s+of\s+.*|"
    r"join\s+our\s+(?:growing\s+|dynamic\s+|amazing\s+)?team.*|"
    r"join\s+(?:us\b.*|[A-Z][A-Za-z0-9&.,'’\-\s]{2,65})|"
    r"ready\s+(?:for\s+(?:a\s+|your\s+)?(?:new|next)\s+career|to\s+take\s+the\s+next\s+step).*|"
    r"grow\s+your\s+career\s+with.*|"
    r"follow\s+.+\s+(?:on|to\s+stay|for\s+more).*|"
    r"format\s*[:៖\-–].*|"
    r"we(?:'re|’re|\s+are)\s+(?:currently\s+|urgently\s+|now\s+)?hiring(?:\s*[!|].*|\s*$)|"
    r"(?:now|urgently?)\s+hiring(?:\s*[!|].*|\s*$)|"
    r"apply(?:\s+(?:now|via|by|at|through|here|online|email|telegram|link|form|direct(?:ly)?)\b.*|\s*[:៖\-–].*|\s*[!.:]*$)|"
    r"how\s+to\s+apply[:!]?|"
    r"(?:full[- ]?time|part[- ]?time|contract|freelance)\s*,.*|"
    r"(?:open|available|current|below|following|various)\s+(?:positions?|vacancies|openings|roles)(?:\s*[:៖\-–].*|\s*$)|"
    r"professionals?\s+for\b.*|"
    r"vacancies(?:\s*[:៖\-–].*|\s*$)|"
    r"(?:send|submit)\s+(?:your\s+)?(?:cv|resume).*|"
    r"telegram\s*[:៖\-–]?.*|email\s*[:៖\-–]?.*|tel\s*[:៖\-–]?.*|phone\s*[:៖\-–]?.*|"
    r"channel(?:\s*[:៖\-–].*|\s*$)|linkedin(?:\s*[:៖\-–].*|\s*$)|"
    r"facebook(?:\s*[:៖\-–].*|\s*$)|website(?:\s*[:៖\-–].*|\s*$)|"
    r"contact(?:\s+us)?\s*[:៖\-–]?.*|https?://.*|"
    r"(?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)*(?:\.(?:com|org|net|io|co|kh|works|app|ai|edu|gov))(?:\.kh)?(?:/\S*)?|"
    r"(?:(?:and|or)\s+)?(?:(?:strong|retail|driven|passionate|talented|motivated|ambitious|dynamic|dedicated|"
    r"qualified|experienced|energetic|creative|enthusiastic|proactive|skilled|new)\s+(?:and\s+)?)*"
    r"(?:candidates?|professionals?|individuals?|talents?|team\s+members?|staff|applicants?|people|employees?|leaders)|"
    r".*\bwho\s+are\s+(?:passionate|looking|ready|eager)\b.*|"
    r"ឱកាសការងារ(?:បន្ទាន់|ហាត់ការ|ពី.*)?.*|ដំណឹងជ្រើសរើសបុគ្គលិក.*|សូមតាមដាន.*|"
    r"សម្រាប់ព័ត៌មានលម្អិត.*|សូមមើលឯកសារភ្ជាប់.*|ស្វែងរកការងារថ្មីៗ.*|រៀបចំប្រវត្តិរូប.*|"
    r"ផ្តល់ជូននូវឱកាសការងារ.*|សូមចុច\s*like.*|ចុច\s*like.*|"
    r"ជួបគ្នាថ្ងៃស្អែក.*|កណ្តាលសប្តាហ៍ហើយ.*|តើអ្នកបានដាក់ពាក្យការងារហើយ.*|"
    r"\[?\s*internship\s+opportunity\s*\]?|"
    r"looking\s+to\s+gain\s+hands[- ]on\s+experience.*)$",
    re.IGNORECASE,
)
_HIRING_SIGNAL_RE = re.compile(
    r"\b(?:hiring|vacancy|vacancies|position|apply|cv|resume|salary|intern|internship|"
    r"developer|engineer|accountant|manager|officer|executive|designer|analyst|specialist|"
    r"assistant|coordinator|recruiting|recruitment|full[- ]?time|part[- ]?time|teacher|sales)\b|"
    r"ជ្រើសរើស|ដាក់ពាក្យ|ប្រាក់ខែ|តួនាទី|មុខតំណែង|ក្រុមហ៊ុន|ហាត់ការ|បុគ្គលិក",
    re.IGNORECASE,
)
_NON_JOB_RE = re.compile(
    r"\b(?:unpaid\s+volunteer|happy\s+khmer\s+new\s+year|merry\s+christmas|giveaway|scholarship\s+announcement)\b",
    re.IGNORECASE,
)
_CELEBRATION_EVENT_RE = re.compile(
    r"(?:អបអរសាទរ\s*.*(?:បើកសម្ពោធ|សម្ពោធ|ខួប|ពិធី)|សូមថ្លែងអំណរអរគុណ|grand\s+opening|congratulations\s+on\s+the\s+opening)",
    re.IGNORECASE,
)
_CAPTION_SUBSTANCE_PATTERNS = (
    re.compile(r"\b(?:responsibilit(?:y|ies)|duties|job\s+description|tasks?|scope\s+of\s+work)\b|តួនាទី|ភារកិច្ច|ការទទួលខុសត្រូវ", re.IGNORECASE),
    re.compile(r"\b(?:requirement(?:s)?|qualification(?:s)?|experience|years?\s+of|bachelor|degree|diploma|fresh\s+graduate)\b|លក្ខខណ្ឌ|តម្រូវការ|បទពិសោធន៍|បរិញ្ញាបត្រ", re.IGNORECASE),
    re.compile(r"\b(?:skills?|python|javascript|flutter|java|sql|excel|accounting|marketing|sales|english|khmer|chinese)\b|ជំនាញ|ភាសាអង់គ្លេស|ភាសាចិន|កុំព្យូទ័រ", re.IGNORECASE),
    re.compile(r"\b(?:salary|compensation|negotiable|benefit(?:s)?|allowance|bonus|nssf|insurance|\$\s*\d{2,4})\b|ប្រាក់ខែ|អត្ថប្រយោធន៍|ប្រាក់ឧបត្ថម្ភ|ធានារ៉ាប់រង|បសស", re.IGNORECASE),
    re.compile(r"\b(?:full[- ]?time|part[- ]?time|intern(?:ship)?|contract|remote|hybrid|on[- ]?site|deadline|closing\s+date)\b|ម៉ោងធ្វើការ|ពេញម៉ោង|ក្រៅម៉ោង|កម្មសិក្សា|ហាត់ការ|ផុតកំណត់", re.IGNORECASE),
)


def _caption_lacks_job_details(
    text: str,
    *,
    has_named_company: bool = False,
    has_contacts: bool = False,
) -> bool:
    """Return True when a Telegram caption is short and would otherwise fail
    Stage 3c completeness because real job details live inside the poster image."""
    clean = (text or "").strip()
    if len(clean) >= 480:
        return False
    hits = sum(1 for pat in _CAPTION_SUBSTANCE_PATTERNS if pat.search(clean))
    if hits >= 2:
        return False
    # Concise real captions that already have a named company + direct contact + >=1 signal
    # already pass Stage 3c cleanly without burning Vision API quota.
    if hits >= 1 and has_named_company and has_contacts:
        return False
    return True
_VOLUNTEERING_ONLY_RE = re.compile(
    r"(?:\[\s*volunteering\s+opportunity\s*\]|\bvolunteering\s+opportunity\b|\bvolunteer\s+opportunity\b|\bunpaid\s+volunteer\b)",
    re.IGNORECASE,
)
# Scholarships, study-abroad tuition grants, and academic fellowships (NOT job vacancies)
_SCHOLARSHIP_HEADER_RE = re.compile(
    r"(?:\bscholarships?\b|\bcsc\s+type\s+[ab]\b|\bchinese\s+government\s+scholarship\b|"
    r"#chinascholarship|\bfully\s+funded\b.*\b(?:master|phd|bachelor|degree|tuition|programme|program)\b|"
    r"\bfull\s+tuition\s+and\s+accommodation\b|\bmaster(?:'s|’s)?\s+and\s+phd\s+program(?:me)?s?\b|"
    r"អាហារូបករណ៍)",
    re.IGNORECASE,
)
_SCHOLARSHIP_JOB_ROLE_RE = re.compile(
    r"\b(?:scholarship\s+(?:officer|coordinator|manager|specialist|assistant|advisor|admin))\b",
    re.IGNORECASE,
)
# Non-job youth programs, academic fellowships, contests, and free workshops/seminars
_NON_JOB_OPPORTUNITY_RE = re.compile(
    r"(?:\b(?:youth|student|cultural)\s+exchange\s+program(?:me)?s?\b|"
    r"\byouth\s+summit\b|\bsummer\s+camp\b|\bstudy\s+tour\b|"
    r"\b(?:startup\s+)?(?:incubation|accelerator)\s+(?:program(?:me)?|cohort)\b|"
    r"\b(?:yseali|fulbright|chevening|academic|leadership)\s+fellowships?\b|"
    r"\b(?:essay|writing|pitch|business\s+plan|photo|video|coding)\s+(?:competition|contest)\b|"
    r"\bhackathon\b|\bfree\s+(?:\d+[- ]day\s+)?(?:workshop|webinar|seminar|training\s+course)\b|"
    r"កម្មវិធីផ្លាស់ប្តូរ(?:ការសិក្សា|យុវជន)|សិក្ខាសាលា(?:ឥតគិតថ្លៃ)?|ការប្រកួតប្រជែង)",
    re.IGNORECASE,
)
_REAL_ROLE_ALLOWLIST_RE = re.compile(
    r"\b(?:workshop\s+(?:mechanic|technician|supervisor|manager|engineer|coordinator)|"
    r"training\s+(?:officer|coordinator|manager|specialist|assistant)|"
    r"event\s+(?:coordinator|manager|officer|planner|executive)|"
    r"fellowship\s+(?:coordinator|officer|manager))\b",
    re.IGNORECASE,
)
# Channel/footer promotional bot handles that are NEVER employer apply contacts
_PROMO_BOT_HANDLES = {
    "@fourpaidappbot",
    "@cambojobchinese",
    "@cbjobopportunity",
    "@internshipscambodia",
    "@opportunityforcambodia",
    "@jobifyworks",
}


def _strip_decor(line: str) -> str:
    cleaned = re.sub(r"[\u200b\u200c\u200d\ufeff]+", "", (line or ""))
    cleaned = _LEADING_DECOR_RE.sub("", cleaned.strip())
    return _TRAILING_DECOR_RE.sub("", cleaned).strip()


def _clean_role_candidate(raw_role: str) -> str:
    val = _strip_decor(raw_role)
    val = _ROLE_TRAILING_META_RE.sub("", val).strip(" ,;-–—«»")
    return val


def _extract_roles_after_header(
    lines: List[str],
    clean_lines: List[str],
    start_idx: int,
) -> Optional[str]:
    """
    Collect concrete position titles listed below an English/Khmer hiring header
    such as `<Company> is urgently looking for:` or `Job Opportunity from <Company>`:
      - Guillemet lines (`» Head of Finance «`, `» Architect $400 - $600 «`)
      - Numbered lists (`1. Lab Technician / Senior`, `2. Sales Executive / Senior (2 Pax)`)
        including Telegram split-line numbering (`1.` on one line, role title on next line).
    """
    roles: List[str] = []
    limit = min(len(lines), start_idx + 28)
    j = start_idx + 1
    while j < limit:
        raw_ln = lines[j].strip()
        cln_ln = clean_lines[j]
        if not raw_ln:
            j += 1
            continue
        if cln_ln and _APPLY_SECTION_STOP_RE.match(cln_ln):
            break

        # 1. Guillemet-wrapped role line ("» Head of Finance «")
        m_g = _GUILLEMET_ROLE_RE.match(raw_ln)
        if m_g and ("»" in raw_ln or "«" in raw_ln):
            cand = _clean_role_candidate(m_g.group(1))
            if (
                3 <= len(cand) <= 85
                and len(cand.split()) <= 10
                and cand.lower() not in _STOPWORD_ROLES
                and not _GENERIC_TEASER_TITLE_RE.match(cand)
                and not _KHMER_NON_TITLE_PREFIX_RE.match(cand)
            ):
                if cand not in roles:
                    roles.append(cand)
            j += 1
            continue

        # 2. Numbered role item ("1. Lab Technician / Senior" OR standalone "1." + next line)
        m_num = _NUMBERED_ROLE_RE.match(cln_ln)
        if m_num:
            role_txt = m_num.group(1).strip()
            if not role_txt and j + 1 < limit:
                role_txt = clean_lines[j + 1]
                j += 1
            cand = _clean_role_candidate(role_txt)
            if (
                3 <= len(cand) <= 85
                and len(cand.split()) <= 10
                and cand.lower() not in _STOPWORD_ROLES
                and not _GENERIC_TEASER_TITLE_RE.match(cand)
                and not _KHMER_NON_TITLE_PREFIX_RE.match(cand)
            ):
                if cand not in roles:
                    roles.append(cand)
            j += 1
            continue

        j += 1

    if not roles:
        return None
    if len(roles) == 1:
        return roles[0]
    if len(roles) == 2:
        combined = f"{roles[0]} & {roles[1]}"
        return combined if len(combined) <= 88 else f"{roles[0]} & 1 Other Position"
    return f"{roles[0]} & {len(roles) - 1} Other Positions"


def _clean_location_candidate(raw_loc: Optional[str]) -> Optional[str]:
    val = _strip_decor(raw_loc or "")
    val = _LOCATION_LABEL_PREFIX_RE.sub("", val).strip()
    if not val:
        return None
    low = val.lower()
    if low.startswith(("http://", "https://")) or "maps.app.goo.gl" in low or "goo.gl/maps" in low:
        return None
    if _INVALID_LOCATION_RE.match(val):
        return None
    return val


def _filter_employer_contacts(contacts: List[str], channel_name: str = "") -> List[str]:
    ch_low = (channel_name or "").strip().lower()
    if ch_low and not ch_low.startswith("@"):
        ch_low = f"@{ch_low}"
    out: List[str] = []
    for item in contacts:
        val = (item or "").strip()
        if not val:
            continue
        low = val.lower()
        if low.startswith("@"):
            if low in _PROMO_BOT_HANDLES or low == ch_low or low.endswith("bot"):
                continue
        if val not in out:
            out.append(val)
    return out


def _is_scholarship_non_job(text: str, title: Optional[str]) -> bool:
    if title and _SCHOLARSHIP_JOB_ROLE_RE.search(title):
        return False
    if _SCHOLARSHIP_JOB_ROLE_RE.search(text[:300]):
        return False
    return bool(_SCHOLARSHIP_HEADER_RE.search(text))


def _is_non_job_opportunity(text: str, title: Optional[str]) -> bool:
    """Detect exchange programs, academic fellowships, contests, and free workshops
    without falsely rejecting real paid roles like Workshop Technician or Training Officer."""
    header = (title or "") + "\n" + (text or "")[:360]
    if _REAL_ROLE_ALLOWLIST_RE.search(header):
        return False
    return bool(_NON_JOB_OPPORTUNITY_RE.search(header))


def _merge_vision_extraction(
    *,
    vision: dict,
    title: Optional[str],
    company: Optional[str],
    location: Optional[str],
    salary: Optional[str],
    deadline: Optional[str],
    job_type: Optional[str],
    work_arrangement: Optional[str],
    experience_level: Optional[str],
    contacts: List[str],
    description: str,
    channel_name: str,
) -> tuple[
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    Optional[str],
    List[str],
    str,
]:
    if vision.get("is_job") is False:
        reason = str(vision.get("rejection_reason") or "non_job_announcement").strip()
        raise NotAJob(reason[:120])

    v_title = (str(vision.get("title") or "").strip()) or None
    if v_title and len(v_title) > 95 and v_title.count(",") >= 3:
        parts = [p.strip() for p in v_title.split(",") if p.strip()]
        if len(parts) >= 4:
            all_roles_line = f"Open Positions: {v_title}"
            if all_roles_line.lower() not in description.lower():
                description = f"{description.strip()}\n\n{all_roles_line}".strip()
            v_title = f"{parts[0]} & {len(parts) - 1} Other Positions"
    v_company = (str(vision.get("company") or "").strip()) or None
    v_location = (str(vision.get("location") or "").strip()) or None
    v_salary = (str(vision.get("salary") or "").strip()) or None
    v_deadline = (str(vision.get("deadline") or "").strip()) or None
    v_job_type = (str(vision.get("job_type") or "").strip()) or None
    v_work_arr = (str(vision.get("work_arrangement") or "").strip()) or None
    v_exp = (str(vision.get("experience_level") or "").strip()) or None
    v_openings = vision.get("openings")
    v_skills = vision.get("skills") if isinstance(vision.get("skills"), list) else []
    v_contacts = vision.get("contacts") if isinstance(vision.get("contacts"), list) else []
    v_details = (str(vision.get("extra_details") or "").strip()) or None

    if not title and v_title:
        title = v_title
    if not company and v_company:
        company = v_company
    if not location and v_location:
        location = v_location
    if not salary and v_salary:
        salary = v_salary
    if not deadline and v_deadline:
        deadline = v_deadline
    if not job_type and v_job_type:
        job_type = v_job_type
    if not work_arrangement and v_work_arr:
        work_arrangement = v_work_arr
    if not experience_level and v_exp:
        experience_level = v_exp

    merged_contacts = list(contacts)
    for c in _filter_employer_contacts([str(x) for x in v_contacts], channel_name):
        if c not in merged_contacts:
            merged_contacts.append(c)

    extra_lines: List[str] = []
    if v_title and v_title.lower() not in description.lower():
        extra_lines.append(f"Position: {v_title}")
    if isinstance(v_openings, int) and v_openings > 1:
        extra_lines.append(f"Openings: {v_openings} positions")
    if v_salary and v_salary.lower() not in description.lower():
        extra_lines.append(f"Salary: {v_salary}")
    if v_location and v_location.lower() not in description.lower():
        extra_lines.append(f"Location: {v_location}")
    if v_skills:
        skill_str = ", ".join(str(s).strip() for s in v_skills if str(s).strip())
        if skill_str:
            extra_lines.append(f"Skills: {skill_str}")
    if v_details and v_details.lower() not in description.lower():
        extra_lines.append(v_details)

    if extra_lines:
        base_desc = "" if description.strip() == "[image only]" else description.strip()
        suffix = "\n".join(extra_lines)
        description = f"{base_desc}\n\n{suffix}".strip() if base_desc else suffix

    return (
        title,
        company,
        location,
        salary,
        deadline,
        job_type,
        work_arrangement,
        experience_level,
        merged_contacts,
        description,
    )


def parse(raw: RawScrapedJob) -> ParsedPost:
    """Find the fields in `raw.raw_text` and `raw.raw_payload`, or raise `NotAJob`."""
    payload = raw.raw_payload if isinstance(raw.raw_payload, dict) else {}
    text = (raw.raw_text or "").strip()
    raw_img_urls = payload.get("image_urls") if isinstance(payload.get("image_urls"), list) else []
    image_urls: List[str] = [str(u).strip() for u in raw_img_urls if str(u).strip()]
    image_url = (payload.get("image_url") or "").strip() or (image_urls[0] if image_urls else None)
    if image_url and image_url not in image_urls:
        image_urls.insert(0, image_url)
    has_image = bool(payload.get("has_image") or image_urls)
    if has_image and not image_urls and is_telegram_vision_available():
        recovered_imgs = _recover_poster_urls_from_embed(raw.source_url)
        if recovered_imgs:
            image_urls = recovered_imgs
            image_url = image_urls[0]
    doc_urls = find_document_urls(text, payload)
    has_doc = bool(doc_urls or payload.get("documents"))
    channel_name = (raw.source_name or payload.get("channel") or "").strip()

    is_image_only = has_image and (not text or text in ("[image only]", "[document only]") or len(text) < 20)
    is_doc_only = has_doc and not has_image and (not text or text == "[document only]" or len(text) < 20)
    if is_image_only and not (image_url and is_telegram_vision_available()) and not (doc_urls and is_document_extraction_enabled()):
        raise NotAJob("image only")
    if is_doc_only and not (doc_urls and is_document_extraction_enabled()):
        raise NotAJob("document_only_unreadable")
    if not is_image_only and not is_doc_only and len(text) < 20:
        raise NotAJob("text_too_short")

    # Early strict rejection of scholarships & non-job opportunities (exchange/fellowship/contest/workshop)
    if not is_image_only and _is_scholarship_non_job(text, (raw.raw_title or "").strip() or None):
        raise NotAJob(
            "scholarship_not_a_job",
            detail="matched scholarship/tuition grant announcement (not a paid job vacancy)",
        )
    if not is_image_only and _is_non_job_opportunity(text, (raw.raw_title or "").strip() or None):
        raise NotAJob(
            "non_job_opportunity",
            detail="matched youth exchange, fellowship, competition, or free workshop (not a paid job vacancy)",
        )

    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    clean_lines = [_strip_decor(ln) for ln in lines]
    title: Optional[str] = (raw.raw_title or "").strip() or None
    company: Optional[str] = (raw.raw_company or "").strip() or None
    location: Optional[str] = (raw.raw_location or "").strip() or None
    job_type: Optional[str] = (raw.raw_job_type or "").strip() or None
    work_arrangement: Optional[str] = (raw.raw_work_arrangement or "").strip() or None
    experience_level: Optional[str] = (raw.raw_experience_level or "").strip() or None
    generic_khmer_headline_seen = False

    # Pass 1: Explicit English & Khmer labeled lines (plus emoji-prefixed role/location lines)
    for idx, cln in enumerate(clean_lines[:16]):
        raw_ln = lines[idx] if idx < len(lines) else ""
        # Standalone 💼 / 📍 emoji lines (e.g. ABA Bank official channel puts emoji on its own line)
        if not cln and raw_ln:
            nxt = next((c for c in clean_lines[idx + 1 : idx + 3] if c), "")
            if "💼" in raw_ln and not title and nxt and not _GENERIC_TEASER_TITLE_RE.match(nxt) and not _KHMER_NON_TITLE_PREFIX_RE.match(nxt):
                title = nxt
            elif (
                "📍" in raw_ln
                and not location
                and nxt
                and len(nxt) <= 90
                and nxt.lower() not in (
                    "location", "locations", "place", "work location", "work locations",
                    "office", "address", "workplace", "work place", "ទីតាំង", "ទីតាំងការងារ", "អាសយដ្ឋាន",
                )
            ):
                location = _clean_location_candidate(nxt)
            continue
        if not cln:
            continue
        if _O4C_CATEGORY_DIGEST_RE.match(cln):
            raise NotAJob(
                "non_job_opportunity",
                detail="weekly category digest/roundup (not a single job vacancy)",
            )
        m_o4c = _O4C_BRACKET_HEADER_RE.match(cln)
        if m_o4c:
            if not title:
                title = _strip_decor(m_o4c.group(1))
            if not company:
                company = _strip_decor(m_o4c.group(2))
            continue
        m_o4c_title = _O4C_BRACKET_TITLE_ONLY_RE.match(cln)
        if m_o4c_title:
            if not title:
                raw_o4c = _strip_decor(m_o4c_title.group(1))
                # Strip trailing salary/location parenthetical like "(US$1,600 per Month)"
                raw_o4c = re.sub(r"\s*\([^)]*(?:\$|usd|month|year|funded)[^)]*\)\s*$", "", raw_o4c, flags=re.IGNORECASE).strip()
                if 4 <= len(raw_o4c) <= 110:
                    title = raw_o4c
            continue
        m_fmt = _FORMAT_LINE_RE.match(cln)
        if m_fmt:
            fmt_val = m_fmt.group(1).strip()
            if _NON_JOB_FORMAT_RE.search(fmt_val):
                raise NotAJob(
                    "non_job_opportunity",
                    detail=f"non-job format: {fmt_val[:60]}",
                )
            if not job_type:
                fmt_low = fmt_val.lower()
                if "intern" in fmt_low:
                    job_type = "internship"
                elif "part-time" in fmt_low or "part time" in fmt_low:
                    job_type = "part_time"
                elif "full-time" in fmt_low or "full time" in fmt_low:
                    job_type = "full_time"
                elif "contract" in fmt_low:
                    job_type = "contract"
                elif "freelance" in fmt_low:
                    job_type = "freelance"
            continue
        m_grow = _GROW_CAREER_BANNER_RE.match(cln)
        if m_grow:
            if not company:
                company = _strip_decor(m_grow.group(1))
            continue
        m_en_hdr = _EN_COMPANY_HIRING_HEADER_RE.match(cln)
        if m_en_hdr:
            if not company:
                company = _strip_decor(m_en_hdr.group(1))
            if not title:
                extracted_roles = _extract_roles_after_header(lines, clean_lines, idx)
                if extracted_roles:
                    title = extracted_roles
            continue
        if _SPLIT_IS_HIRING_RE.match(cln):
            if not company and idx > 0:
                prev_comp = next((c for c in reversed(clean_lines[:idx]) if c), "")
                if prev_comp and 2 <= len(prev_comp) <= 90 and not _GENERIC_TEASER_TITLE_RE.match(prev_comp):
                    company = prev_comp
            if not title:
                extracted_roles = _extract_roles_after_header(lines, clean_lines, idx)
                if extracted_roles:
                    title = extracted_roles
            continue
        m_job_from = _JOB_OPP_FROM_COMPANY_RE.match(cln)
        if m_job_from:
            cand_c = _strip_decor(m_job_from.group(1))
            if not cand_c and idx + 1 < len(clean_lines):
                cand_c = clean_lines[idx + 1]
            if not company and cand_c and 2 <= len(cand_c) <= 90:
                company = cand_c
            if not title:
                extracted_roles = _extract_roles_after_header(lines, clean_lines, idx)
                if extracted_roles:
                    title = extracted_roles
            continue
        if _WE_HIRING_HEADER_RE.match(cln):
            if not title:
                extracted_roles = _extract_roles_after_header(lines, clean_lines, idx)
                if extracted_roles:
                    title = extracted_roles
            continue
        if not title:
            m_pos = _POSITION_LINE_RE.match(cln)
            if m_pos:
                title = _strip_decor(m_pos.group(1))
            elif _POSITION_LABEL_ONLY_RE.match(cln):
                extracted_pos = _extract_roles_after_header(lines, clean_lines, idx)
                if extracted_pos:
                    title = extracted_pos
                else:
                    nxt_pos = next((c for c in clean_lines[idx + 1 : idx + 3] if c), "")
                    nxt_pos = _clean_role_candidate(nxt_pos)
                    if (
                        3 <= len(nxt_pos) <= 95
                        and "http://" not in nxt_pos.lower()
                        and "https://" not in nxt_pos.lower()
                        and nxt_pos.lower() not in _STOPWORD_ROLES
                        and not _APPLY_SECTION_STOP_RE.match(nxt_pos)
                        and not _COMPANY_LINE_RE.match(nxt_pos)
                        and not _LOCATION_LINE_RE.match(nxt_pos)
                        and not _GENERIC_TEASER_TITLE_RE.match(nxt_pos)
                        and not _KHMER_NON_TITLE_PREFIX_RE.match(nxt_pos)
                    ):
                        title = nxt_pos
                continue
        if not title:
            m_kh_role = _KHMER_HIRING_ROLE_LINE_RE.match(cln)
            if m_kh_role:
                role_part = m_kh_role.group(1).strip()
                if "|" in role_part:
                    left, right = [p.strip() for p in role_part.split("|", 1)]
                    title = _strip_decor(left)
                    if not location and right:
                        location = _clean_location_candidate(right)
                else:
                    title = _strip_decor(role_part)
        if not title or not company:
            m_kh_inline = _KHMER_INLINE_COMPANY_ROLE_RE.match(cln)
            if m_kh_inline:
                cand_comp = _strip_decor(m_kh_inline.group(1))
                cand_role = _strip_decor(m_kh_inline.group(2))
                if not company and len(cand_comp) >= 2:
                    company = cand_comp
                if (
                    not title
                    and 3 <= len(cand_role) <= 95
                    and not _GENERIC_TEASER_TITLE_RE.match(cand_role)
                    and not _KHMER_GENERIC_FILLER_RE.match(cand_role)
                ):
                    title = cand_role
        if not company:
            m_comp = _COMPANY_LINE_RE.match(cln)
            if m_comp:
                company = _strip_decor(m_comp.group(1))
        if not company:
            m_kh_intern = _KHMER_INTERN_COMPANY_RE.match(cln)
            if m_kh_intern:
                company = _strip_decor(m_kh_intern.group(1))
                if not job_type and "ហាត់ការ" in cln:
                    job_type = "internship"
        m_kh_gen = _KHMER_GENERIC_COMPANY_HIRING_RE.match(cln)
        if m_kh_gen:
            if not company:
                company = _strip_decor(m_kh_gen.group(1))
            generic_khmer_headline_seen = True
            # Check for guillemet/numbered roles or colon-followed role directly below the Khmer banner
            if not title:
                extracted_kh = _extract_roles_after_header(lines, clean_lines, idx)
                if extracted_kh:
                    title = extracted_kh
                    generic_khmer_headline_seen = False
            if not title and (raw_ln.rstrip().endswith("៖") or raw_ln.rstrip().endswith(":")):
                nxt = next((c for c in clean_lines[idx + 1 : idx + 3] if c), "")
                nxt_norm = re.sub(r"^(?:[១-៩0-9]+[.)]\s*)", "", nxt).strip()
                if (
                    nxt_norm
                    and 3 <= len(nxt_norm) <= 95
                    and not _GENERIC_TEASER_TITLE_RE.match(nxt_norm)
                    and not _KHMER_NON_TITLE_PREFIX_RE.match(nxt_norm)
                ):
                    title = nxt_norm
                    generic_khmer_headline_seen = False
        if not location:
            m_loc = _LOCATION_LINE_RE.match(cln)
            if m_loc:
                location = _clean_location_candidate(m_loc.group(1))

    # Pass 2: Natural English hiring sentences ("<Company> is seeking <Title>",
    # Telegram split-line "<Company>\nis looking for <Title>", "We're looking for <Title>")
    if not title or not company:
        for idx, cln in enumerate(clean_lines[:10]):
            if not cln:
                continue
            if _EN_COMPANY_HIRING_HEADER_RE.match(cln) or _SPLIT_IS_HIRING_RE.match(cln) or _JOB_OPP_FROM_COMPANY_RE.match(cln) or _WE_HIRING_HEADER_RE.match(cln):
                continue
            m_hire = _COMPANY_HIRING_ROLE_RE.match(cln) or _COMPANY_URGENTLY_SEEKS_RE.match(cln)
            m_split = None if m_hire else _SPLIT_LINE_HIRING_ROLE_RE.match(cln)
            if m_hire or m_split:
                if m_hire:
                    cand_comp = _strip_decor(m_hire.group(1))
                    cand_role = _strip_decor(m_hire.group(2))
                else:
                    # Company name is on the preceding line (Telegram <a> tag split onto its own line)
                    cand_comp = ""
                    for back in reversed(clean_lines[:idx]):
                        if not back or back.lower() in ("the", "a", "an"):
                            continue
                        if _GENERIC_TEASER_TITLE_RE.match(back) or back.startswith("["):
                            continue
                        cand_comp = _strip_decor(back)
                        break
                    cand_role = _strip_decor(m_split.group(1))
                cand_role = re.sub(r"^(?:to\s+hire|to\s+recruit|hiring)\s+", "", cand_role, flags=re.IGNORECASE).strip()
                cand_role = re.sub(
                    r"^(?:(?:an?\s+)?(?:enthusiastic|passionate|motivated|dynamic|dedicated|qualified|experienced|talented|driven|ambitious|creative|proactive|energetic|skilled)(?:\s*,\s*|\s+(?:and|or)\s+|\s+))+",
                    "",
                    cand_role,
                    flags=re.IGNORECASE,
                ).strip()
                cand_role = re.sub(r"^(?:and|or)\s+", "", cand_role, flags=re.IGNORECASE).strip()
                cand_role = re.sub(r"\s+candidates?$", "", cand_role, flags=re.IGNORECASE).strip()
                if not company and 2 <= len(cand_comp) <= 95:
                    company = cand_comp
                if (
                    not title
                    and 3 <= len(cand_role) <= 85
                    and len(cand_role.split()) <= 10
                    and cand_role.lower() not in _STOPWORD_ROLES
                    and not _GENERIC_TEASER_TITLE_RE.match(cand_role)
                    and not _PURE_ADJECTIVE_TITLE_RE.match(cand_role)
                    and not re.search(
                        r"\b(?:students?\s+or\s+(?:recent|fresh)\s+graduates?|(?:recent|fresh)\s+graduates?|young\s+talents?)\s*$",
                        cand_role,
                        re.IGNORECASE,
                    )
                ):
                    title = cand_role
                if title and company:
                    break
            elif not title and not _GENERIC_TEASER_TITLE_RE.match(cln):
                m_we = _WE_HIRING_ROLE_RE.match(cln)
                if m_we:
                    cand_role = _strip_decor(m_we.group(1))
                    cand_role = re.sub(
                        r"^(?:(?:an?\s+)?(?:enthusiastic|passionate|motivated|dynamic|dedicated|qualified|experienced|talented|driven|ambitious|creative|proactive|energetic|skilled)(?:\s*,\s*|\s+(?:and|or)\s+|\s+))+",
                        "",
                        cand_role,
                        flags=re.IGNORECASE,
                    ).strip()
                    cand_role = re.sub(r"\s+candidates?$", "", cand_role, flags=re.IGNORECASE).strip()
                    if (
                        3 <= len(cand_role) <= 85
                        and len(cand_role.split()) <= 10
                        and cand_role.lower() not in _STOPWORD_ROLES
                        and not _GENERIC_TEASER_TITLE_RE.match(cand_role)
                        and not _PURE_ADJECTIVE_TITLE_RE.match(cand_role)
                    ):
                        title = cand_role

    if not company:
        ch_key = channel_name.lower() if channel_name.startswith("@") else f"@{channel_name.lower()}"
        if ch_key in _OFFICIAL_CHANNEL_COMPANIES:
            company = _OFFICIAL_CHANNEL_COMPANIES[ch_key]

    # Pass 3: Fallback short headline (strictly skips generic Khmer/English hiring banners,
    # company-only lines, and benefit/contact lines so random bullets never become fake job titles)
    if not title and clean_lines and not is_image_only and not generic_khmer_headline_seen:
        comp_low = (company or "").strip().lower()
        for cln in clean_lines[:6]:
            if not cln:
                continue
            if comp_low and cln.strip().lower() == comp_low:
                continue
            if _COMPANY_LINE_RE.match(cln) or _LOCATION_LINE_RE.match(cln) or "http://" in cln.lower() or "https://" in cln.lower():
                continue
            if (
                _POSITION_LABEL_ONLY_RE.match(cln)
                or _SECTION_HEADING_RE.match(cln)
                or _KHMER_GENERIC_COMPANY_HIRING_RE.match(cln)
                or _KHMER_INTERN_COMPANY_RE.match(cln)
                or _EN_COMPANY_HIRING_HEADER_RE.match(cln)
                or _SPLIT_IS_HIRING_RE.match(cln)
                or _JOB_OPP_FROM_COMPANY_RE.match(cln)
                or _WE_HIRING_HEADER_RE.match(cln)
            ):
                if _KHMER_GENERIC_COMPANY_HIRING_RE.match(cln) or _KHMER_INTERN_COMPANY_RE.match(cln):
                    generic_khmer_headline_seen = True
                continue
            alnum_len = len(re.sub(r"[\W_]+", "", cln))
            word_count = len(cln.split())
            if (
                alnum_len >= 3
                and len(cln) <= 95
                and word_count <= 12
                and not cln.endswith("?")
                and not re.search(
                    r"\b(?:is|are)\s+(?:currently\s+|urgently\s+|now\s+|actively\s+)?"
                    r"(?:hiring|recruiting|seeking|looking\s+for)\b",
                    cln,
                    re.IGNORECASE,
                )
                and not re.match(r"^(?:and|or|but|where|if|when|to\s+join|be\s+part\s+of)\b", cln, re.IGNORECASE)
                and not _GENERIC_TEASER_TITLE_RE.match(cln)
                and not _PURE_ADJECTIVE_TITLE_RE.match(cln)
                and not re.match(
                    r"^(?:អត្ថប្រយោជន៍|បំណាច់ឆ្នាំ|លុយអតីតភាព|រ៉ាប់រង|លក្ខខណ្ឌ|តម្រូវការ|"
                    r"ដាក់ពាក្យ|តេលេក្រាម|ទីតាំង|ចំពោះបេក្ខជន|ប្រភព|តាមដាន)",
                    cln,
                )
            ):
                title = cln
                break

    if not company and not is_image_only:
        m_at = _AT_COMPANY_RE.search(lines[0] if lines else text[:200])
        if m_at:
            company = m_at.group(1).strip()

    contacts = _filter_employer_contacts(extract_contacts_list(text), channel_name)
    salary = (raw.raw_salary or "").strip() or extract_raw_salary_hint(text)
    deadline = (raw.raw_deadline or "").strip() or extract_raw_deadline_hint(text)
    if not location and not is_image_only:
        location = _clean_location_candidate(extract_location_hint(text))

    # Reject clear non-jobs before invoking optional Vision AI
    header_slice = "\n".join(lines[:3])
    if _VOLUNTEERING_ONLY_RE.search(header_slice) and not re.search(
        r"\bintern(?:ship)?\b", header_slice, re.IGNORECASE
    ):
        raise NotAJob(
            "volunteering_not_a_job",
            detail="unpaid volunteering post with no internship or paid job role",
        )
    if _NON_JOB_RE.search(text) and not contacts:
        raise NotAJob(
            "non_job_announcement",
            detail="holiday greeting, promo, or channel notice without employer apply contact",
        )
    if _CELEBRATION_EVENT_RE.search(text) and not contacts and not _HIRING_SIGNAL_RE.search(text):
        raise NotAJob(
            "non_job_announcement",
            detail="grand opening, thank-you ceremony, or celebration album with no hiring vacancy",
        )
    if re.search(r"(?:#studytour\b|\bstudy\s+tour\b)", text, re.IGNORECASE) and (
        "ជួបគ្នាថ្ងៃស្អែក" in text or "ស្វែងយល់ពីតួនាទី" in text
    ):
        raise NotAJob(
            "non_job_announcement",
            detail="study tour / career open-house event reminder (not a direct job vacancy)",
        )
    if text.count("ព័ត៌មានលម្អិត និងរបៀបដាក់ពាក្យ") >= 2:
        raise NotAJob(
            "non_job_opportunity",
            detail="multi-organization roundup digest (not a single job vacancy)",
        )
    # Long non-hiring articles / CV tips / sector promo roundups (saves Vision API quota)
    if (
        not is_image_only
        and len(text) >= 80
        and not title
        and not contacts
        and not company
        and not _HIRING_SIGNAL_RE.search(text)
    ):
        raise NotAJob("no_hiring_signal")
    if clean_lines and re.match(r"^(?:ស្វែងរកការងារថ្មីៗ|រៀបចំប្រវត្តិរូប)", clean_lines[0]):
        raise NotAJob(
            "non_job_announcement",
            detail="job-board sector digest or CV-builder promo (not a single job vacancy)",
        )

    description = text

    # Stage 2a Document Attachment Rescue (Google Docs, .docx, .pdf / Google Drive):
    # Automatically extracts real Job Descriptions while skipping blank application forms.
    if doc_urls and is_document_extraction_enabled():
        doc_timeout = max(4, int(getattr(settings, "TELEGRAM_VISION_TIMEOUT_SECONDS", 12)))
        for d_url in doc_urls[:2]:
            doc_res = extract_document_content(d_url, timeout=min(doc_timeout, 10))
            doc_text = (doc_res.get("text") or "").strip()
            if doc_text:
                base_desc = "" if description.strip() in ("[image only]", "[document only]") else description.strip()
                if doc_text[:120].lower() not in base_desc.lower():
                    description = f"{base_desc}\n\n[Attached Job Document]\n{doc_text}".strip() if base_desc else doc_text
                if not location:
                    location = extract_location_hint(doc_text)
                if not salary:
                    salary = extract_raw_salary_hint(doc_text)
                if not deadline:
                    deadline = extract_raw_deadline_hint(doc_text)
                for c in _filter_employer_contacts(extract_contacts_list(doc_text), channel_name):
                    if c not in contacts:
                        contacts.append(c)
                break
            pdf_b64 = doc_res.get("pdf_b64")
            if pdf_b64 and is_telegram_vision_available():
                pdf_vision = extract_telegram_job_from_pdf_b64(description, pdf_b64)
                if pdf_vision:
                    (
                        title,
                        company,
                        location,
                        salary,
                        deadline,
                        job_type,
                        work_arrangement,
                        experience_level,
                        contacts,
                        description,
                    ) = _merge_vision_extraction(
                        vision=pdf_vision,
                        title=title,
                        company=company,
                        location=location,
                        salary=salary,
                        deadline=deadline,
                        job_type=job_type,
                        work_arrangement=work_arrangement,
                        experience_level=experience_level,
                        contacts=contacts,
                        description=description,
                        channel_name=channel_name,
                    )
                    break

    # Stage 2b Hybrid AI Vision Rescue (Qwen 27B primary -> Gemini Flash backup):
    #   - "hybrid": calls Vision ONLY when a poster image is present AND the post
    #     is missing a real role title OR the caption lacks job details (so requirements/
    #     salary/roles inside poster images are rescued without false rejections).
    #   - "ai_full": calls Vision on any Telegram post to enrich optional fields too.
    ai_mode = get_telegram_ai_mode()
    needs_vision = (
        ai_mode == "ai_full"
        or (
            ai_mode == "hybrid"
            and bool(image_urls)
            and (
                not title
                or is_image_only
                or generic_khmer_headline_seen
                or _caption_lacks_job_details(
                    description,
                    has_named_company=bool(company),
                    has_contacts=bool(contacts),
                )
            )
        )
    )
    if needs_vision and is_telegram_vision_available():
        vision_data = extract_telegram_job_with_vision(
            description,
            image_url=image_url,
            image_urls=image_urls,
        )
        if vision_data:
            (
                title,
                company,
                location,
                salary,
                deadline,
                job_type,
                work_arrangement,
                experience_level,
                contacts,
                description,
            ) = _merge_vision_extraction(
                vision=vision_data,
                title=title,
                company=company,
                location=location,
                salary=salary,
                deadline=deadline,
                job_type=job_type,
                work_arrangement=work_arrangement,
                experience_level=experience_level,
                contacts=contacts,
                description=description,
                channel_name=channel_name,
            )

    if is_image_only and (not title or description.strip() in ("[image only]", "[document only]")):
        raise NotAJob("image only")
    if _is_scholarship_non_job(description, title):
        raise NotAJob("scholarship_not_a_job")
    if _is_non_job_opportunity(description, title):
        raise NotAJob("non_job_opportunity")
    if not contacts and not company and not _HIRING_SIGNAL_RE.search(description):
        raise NotAJob("no_hiring_signal")
    if not title or len(title.strip()) < 3:
        raise NotAJob("missing_job_title")

    app_url, comp_url = extract_urls(description, raw.source_url)
    posted = (
        raw.raw_posted_at
        or payload.get("posted")
        or payload.get("posted_at_iso")
        or payload.get("posted_at")
    )

    return ParsedPost(
        title=title,
        company=company,
        salary=salary,
        location=location,
        posted=str(posted).strip() if posted else None,
        deadline=deadline,
        contacts=contacts,
        description=description,
        job_type=job_type,
        work_arrangement=work_arrangement,
        experience_level=experience_level,
        application_url=raw.raw_application_url or app_url,
        company_url=raw.raw_company_url or comp_url,
        company_logo_url=raw.raw_company_logo_url,
    )
