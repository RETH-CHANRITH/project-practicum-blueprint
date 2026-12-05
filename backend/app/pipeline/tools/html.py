"""
backend/app/pipeline/tools/html.py
==================================
Shared HTML parsing helpers (source-agnostic).
"""

from __future__ import annotations

from typing import Dict, Iterable, Optional, Tuple
from bs4 import BeautifulSoup

_DEFAULT_JOB_BLOCK_SELECTORS = (
    "article.job",
    "article",
    "main",
    ".job-detail",
    ".job-details",
    "#job-detail",
)

_NOISE_TAGS = ("nav", "header", "footer", "script", "style", "noscript", "aside")


def parse_html(html: str) -> BeautifulSoup:
    """Parse an HTML string with Python's built-in html.parser."""
    return BeautifulSoup(html or "", "html.parser")


def html_to_text(html: str) -> str:
    """Convert HTML fragment to clean newline-separated text."""
    return parse_html(html).get_text(separator="\n", strip=True)


def page_title_lower(soup: BeautifulSoup) -> str:
    """Return lowercased `<title>` text or empty string."""
    return (soup.title.get_text(" ", strip=True) if soup.title else "").lower()


def extract_job_block(
    soup: BeautifulSoup,
    selectors: Optional[Iterable[str]] = None,
) -> Tuple[str, str]:
    """
    Keep ONLY the job's `<article>` / main block — never `<nav>` menus, ads,
    or `<script>` tags around it.

    Returns `(block_html, visible_text)`.
    """
    target = None
    for sel in (selectors or _DEFAULT_JOB_BLOCK_SELECTORS):
        found = soup.select_one(sel)
        if found is not None:
            target = found
            break
    if target is None:
        target = soup.body or soup

    # Parse a clean fragment copy so we never mutate the caller's BeautifulSoup tree
    frag = parse_html(str(target))
    for noisy in frag.find_all(_NOISE_TAGS):
        noisy.decompose()

    block_html = str(frag).strip()
    visible_text = frag.get_text(separator="\n", strip=True)
    return block_html, visible_text


def extract_definition_list(soup: BeautifulSoup) -> Dict[str, str]:
    """
    Extract `<dl><dt>Label</dt><dd>Value</dd></dl>` pairs from an HTML block.
    Keys are lowercased and stripped; values stay in the post's own words.
    """
    pairs: Dict[str, str] = {}
    for dl in soup.find_all("dl"):
        current_key: Optional[str] = None
        for child in dl.find_all(["dt", "dd"]):
            if child.name == "dt":
                current_key = child.get_text(" ", strip=True).rstrip(":").strip().lower()
            elif child.name == "dd" and current_key:
                val = child.get_text(" ", strip=True)
                if val and current_key not in pairs:
                    pairs[current_key] = val
                current_key = None
    return pairs
