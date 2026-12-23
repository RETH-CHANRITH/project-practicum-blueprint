"""
backend/app/pipeline/tools/document_extractor.py
================================================
Pure Stage 2 document extractor for public job description attachments linked
from Telegram posts (Google Docs, `.docx`, `.pdf`, and Google Drive files).

Strict module rules:
  - ZERO database access.
  - Uses Python stdlib (`zipfile` + `xml.etree.ElementTree`) for `.docx` and
    plain-text export for public Google Docs — zero extra required dependencies.
  - Automatically detects and skips blank application forms / CV templates
    (e.g. `ពាក្យសុំចូលបម្រើការងារ` with dotted blanks `......`) so they never
    pollute real job descriptions.
  - Supports optional `pypdf` for `.pdf` text extraction, plus base64 PDF
    handoff to Gemini Flash multimodal Vision for scanned Khmer/English PDFs.
"""

from __future__ import annotations

import base64
import io
import logging
import re
import xml.etree.ElementTree as ET
import zipfile
from typing import Any, Dict, List, Optional, Tuple
from urllib.error import URLError
from urllib.request import Request

from app.core.config import settings
from app.pipeline.tools.url_safety import is_safe_public_url, safe_urlopen

logger = logging.getLogger(__name__)

_MAX_DOC_BYTES = 4 * 1024 * 1024  # 4 MB safety cap
_MAX_EXTRACTED_CHARS = 3500

_GDOC_ID_RE = re.compile(r"https?://docs\.google\.com/document/d/([A-Za-z0-9_-]{10,})", re.IGNORECASE)
_GDRIVE_FILE_ID_RE = re.compile(
    r"https?://drive\.google\.com/(?:file/d/|open\?id=|uc\?[^#\s]*id=)([A-Za-z0-9_-]{10,})",
    re.IGNORECASE,
)
_DIRECT_DOC_URL_RE = re.compile(
    r"https?://[^\s<>'\"()]+?\.(?:pdf|docx)(?:\?[^\s<>'\"()]*)?",
    re.IGNORECASE,
)
_ANY_DOC_LINK_RE = re.compile(
    r"https?://(?:docs\.google\.com/document/d/[A-Za-z0-9_-]+[^\s<>'\"()]*|"
    r"drive\.google\.com/(?:file/d/|open\?id=|uc\?[^\s<>'\"()]*id=)[A-Za-z0-9_-]+[^\s<>'\"()]*|"
    r"[^\s<>'\"()]+?\.(?:pdf|docx)(?:\?[^\s<>'\"()]*)?)",
    re.IGNORECASE,
)

# Patterns identifying blank application forms / CV templates (NOT job descriptions)
_BLANK_FORM_TITLE_RE = re.compile(
    r"(?:ពាក្យសុំចូលបម្រើការងារ|ពាក្យសុំការងារ|ពាក្យសុំបម្រើការងារ|"
    r"application\s+form|employment\s+application|cv\s+template|resume\s+template|"
    r"personal\s+particulars|bio[- ]?data\s+form)",
    re.IGNORECASE,
)
_BLANK_FORM_URL_RE = re.compile(
    r"(?:application[-_ ]?form|cv[-_ ]?form|hrd[-_ ]?\d+|resume[-_ ]?template)",
    re.IGNORECASE,
)
_DOTTED_BLANKS_RE = re.compile(r"(?:\.{5,}|_{5,}|…{3,})")


def is_document_extraction_enabled() -> bool:
    return bool(getattr(settings, "TELEGRAM_DOC_EXTRACT_ENABLED", True))


def find_document_urls(
    text: str,
    raw_payload: Optional[Dict[str, Any]] = None,
) -> List[str]:
    """Extract deduplicated public JD document URLs (Google Docs, Drive, `.docx`, `.pdf`)."""
    urls: List[str] = []
    seen: set[str] = set()

    def _add(raw_u: str) -> None:
        u = (raw_u or "").strip().rstrip(".,;)>]")
        if not u.startswith(("http://", "https://")):
            return
        if u not in seen:
            seen.add(u)
            urls.append(u)

    if isinstance(raw_payload, dict):
        for u in raw_payload.get("document_urls") or []:
            _add(str(u))
        for doc in raw_payload.get("documents") or []:
            if isinstance(doc, dict) and doc.get("url"):
                _add(str(doc["url"]))

    for m in _ANY_DOC_LINK_RE.finditer(text or ""):
        _add(m.group(0))

    return urls[:4]


def is_blank_application_form(text: str, url: str = "") -> bool:
    """Return True if extracted text looks like a blank CV/application form rather than a JD."""
    sample = (text or "").strip()
    if not sample:
        return True
    head = sample[:500]
    dotted_count = len(_DOTTED_BLANKS_RE.findall(sample[:1800]))
    if dotted_count >= 4:
        return True
    if _BLANK_FORM_TITLE_RE.search(head) and (
        dotted_count >= 2
        or _BLANK_FORM_URL_RE.search(url or "")
        or "ថ្ងៃខែឆ្នាំកំណើត" in head
        or "date of birth" in head.lower()
    ):
        return True
    return False


def _extract_paragraph_text(p_el: ET.Element) -> str:
    runs = [el.text for el in p_el.iter() if el.tag.endswith("}t") and el.text]
    return re.sub(r"[ \t]+", " ", "".join(runs)).strip()


def extract_docx_bytes(raw_bytes: bytes) -> str:
    """
    Extract clean readable text from `.docx` bytes using Python stdlib only.
    Preserves document reading order across paragraphs, headings, and Word tables
    (`<w:tbl>` rows formatted as `Cell 1 | Cell 2 | ...`).
    """
    if not raw_bytes or raw_bytes[:2] != b"PK":
        return ""
    try:
        with zipfile.ZipFile(io.BytesIO(raw_bytes)) as zf:
            if "word/document.xml" not in zf.namelist():
                return ""
            xml_bytes = zf.read("word/document.xml")
        root = ET.fromstring(xml_bytes)
        body = next((el for el in root.iter() if el.tag.endswith("}body")), None)

        lines: List[str] = []
        if body is not None:
            for child in list(body):
                if child.tag.endswith("}p"):
                    line = _extract_paragraph_text(child)
                    if line:
                        lines.append(line)
                elif child.tag.endswith("}tbl"):
                    for row in child:
                        if not row.tag.endswith("}tr"):
                            continue
                        cells: List[str] = []
                        for cell in row:
                            if not cell.tag.endswith("}tc"):
                                continue
                            cell_parts = [
                                _extract_paragraph_text(p)
                                for p in cell.iter()
                                if p.tag.endswith("}p")
                            ]
                            cell_text = " ".join(part for part in cell_parts if part).strip()
                            if cell_text:
                                cells.append(cell_text)
                        if cells:
                            lines.append(" | ".join(cells))
        else:
            for p in root.iter():
                if p.tag.endswith("}p"):
                    line = _extract_paragraph_text(p)
                    if line:
                        lines.append(line)
        return _clean_extracted_text("\n".join(lines))
    except Exception as exc:
        logger.debug("DOCX extraction failed: %s", exc)
        return ""


def extract_pdf_bytes_text(raw_bytes: bytes) -> str:
    """Extract text from PDF bytes via optional `pypdf` / `PyPDF2` if installed."""
    if not raw_bytes or not raw_bytes.startswith(b"%PDF"):
        return ""
    try:
        try:
            from pypdf import PdfReader  # type: ignore
        except ImportError:
            from PyPDF2 import PdfReader  # type: ignore
        reader = PdfReader(io.BytesIO(raw_bytes))
        chunks: List[str] = []
        for page in reader.pages[:6]:
            txt = (page.extract_text() or "").strip()
            if txt:
                chunks.append(txt)
        return _clean_extracted_text("\n".join(chunks))
    except Exception:
        return ""


def _clean_extracted_text(raw_text: str) -> str:
    text = (raw_text or "").replace("\ufeff", "").replace("\r\n", "\n").replace("\r", "\n")
    lines: List[str] = []
    for raw_ln in text.split("\n"):
        ln = re.sub(r"[ \t]+", " ", raw_ln).strip()
        if not ln or re.fullmatch(r"[_=\-–—•·\s]{3,}", ln):
            continue
        lines.append(ln)
    cleaned = "\n".join(lines).strip()
    if len(cleaned) > _MAX_EXTRACTED_CHARS:
        cleaned = cleaned[:_MAX_EXTRACTED_CHARS].rsplit(" ", 1)[0].strip() + "…"
    return cleaned


def _download_bytes(url: str, timeout: int) -> Tuple[Optional[str], Optional[bytes]]:
    if not is_safe_public_url(url):
        logger.warning("Document download blocked by SSRF guard")
        return None, None
    req = Request(
        url,
        headers={
            "User-Agent": "JobMatchCambodia/1.0 (+https://jobmatchcambodia.app)",
            "Accept": "text/plain,application/pdf,application/vnd.openxmlformats-officedocument.wordprocessingml.document,*/*;q=0.5",
        },
    )
    try:
        with safe_urlopen(req, timeout=timeout) as resp:
            ctype = (resp.headers.get("Content-Type") or "").split(";")[0].strip().lower()
            raw = resp.read(_MAX_DOC_BYTES + 1)
            if not raw or len(raw) > _MAX_DOC_BYTES:
                return ctype, None
            return ctype, raw
    except (URLError, TimeoutError, OSError, ValueError) as exc:
        logger.debug("Document download skipped (%s): %s", url, exc)
        return None, None


def extract_document_content(
    url: str,
    timeout: int = 10,
) -> Dict[str, Any]:
    """
    Fetch and parse a single public job document URL.

    Returns:
      {
        "kind": "gdoc" | "docx" | "pdf" | None,
        "text": str (extracted JD text, empty if skipped/unreadable),
        "pdf_b64": Optional[str] (populated for scanned/unparsed PDFs for Gemini Vision),
        "skipped_reason": Optional[str],
      }
    """
    clean_url = (url or "").strip()
    if not clean_url.startswith(("http://", "https://")):
        return {"kind": None, "text": "", "pdf_b64": None, "skipped_reason": "invalid_url"}
    if not is_safe_public_url(clean_url):
        return {"kind": None, "text": "", "pdf_b64": None, "skipped_reason": "blocked_unsafe_url"}

    # 1. Public Google Doc -> export plain text directly
    m_gdoc = _GDOC_ID_RE.search(clean_url)
    if m_gdoc:
        export_url = f"https://docs.google.com/document/d/{m_gdoc.group(1)}/export?format=txt"
        ctype, raw = _download_bytes(export_url, timeout=timeout)
        if not raw or (ctype and "html" in ctype):
            return {"kind": "gdoc", "text": "", "pdf_b64": None, "skipped_reason": "private_or_unavailable"}
        text = _clean_extracted_text(raw.decode("utf-8", errors="ignore"))
        if is_blank_application_form(text, clean_url):
            return {"kind": "gdoc", "text": "", "pdf_b64": None, "skipped_reason": "blank_application_form"}
        return {"kind": "gdoc", "text": text, "pdf_b64": None, "skipped_reason": None}

    # 2. Public Google Drive file -> resolve direct download URL
    download_url = clean_url
    m_drive = _GDRIVE_FILE_ID_RE.search(clean_url)
    if m_drive:
        download_url = f"https://drive.google.com/uc?export=download&id={m_drive.group(1)}"

    # Skip obvious blank application forms by URL pattern before downloading
    if _BLANK_FORM_URL_RE.search(clean_url) and clean_url.lower().endswith(".docx"):
        # Still inspect if needed, or let blank-form check filter cleanly after download
        pass

    ctype, raw = _download_bytes(download_url, timeout=timeout)
    if not raw:
        return {"kind": None, "text": "", "pdf_b64": None, "skipped_reason": "download_failed"}

    # Detect DOCX (ZIP magic bytes PK or wordprocessingml MIME)
    if raw[:2] == b"PK" or "wordprocessingml" in (ctype or "") or clean_url.lower().split("?")[0].endswith(".docx"):
        text = extract_docx_bytes(raw)
        if not text:
            return {"kind": "docx", "text": "", "pdf_b64": None, "skipped_reason": "empty_docx"}
        if is_blank_application_form(text, clean_url):
            return {"kind": "docx", "text": "", "pdf_b64": None, "skipped_reason": "blank_application_form"}
        return {"kind": "docx", "text": text, "pdf_b64": None, "skipped_reason": None}

    # Detect PDF (%PDF magic bytes)
    if raw.startswith(b"%PDF") or (ctype and "pdf" in ctype):
        text = extract_pdf_bytes_text(raw)
        if text:
            if is_blank_application_form(text, clean_url):
                return {"kind": "pdf", "text": "", "pdf_b64": None, "skipped_reason": "blank_application_form"}
            return {"kind": "pdf", "text": text, "pdf_b64": None, "skipped_reason": None}
        # Scanned PDF or pypdf unavailable -> hand off base64 PDF to Gemini multimodal Vision
        return {
            "kind": "pdf",
            "text": "",
            "pdf_b64": base64.b64encode(raw).decode("ascii"),
            "skipped_reason": None,
        }

    return {"kind": None, "text": "", "pdf_b64": None, "skipped_reason": "unsupported_mime"}
