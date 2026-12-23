"""
backend/app/pipeline/tools/url_safety.py
========================================
Lightweight stdlib SSRF guard for Stage 2 media & document downloads.

Blocks loopback, private RFC1918, link-local/cloud-metadata (`169.254.169.254`),
multicast, reserved, and non-HTTP(S) URLs — including across HTTP redirects —
using Python stdlib only (`ipaddress`, `socket`, `urllib.parse`, `urllib.request`).

Strict rules:
  - ZERO database access.
  - ZERO third-party dependencies.
"""

from __future__ import annotations

import ipaddress
import logging
import socket
from urllib.error import HTTPError
from urllib.parse import urlparse
from urllib.request import HTTPRedirectHandler, Request, build_opener

logger = logging.getLogger(__name__)

_BLOCKED_HOSTNAMES = {
    "localhost",
    "localhost.localdomain",
    "metadata.google.internal",
    "metadata.goog",
    "instance-data",
}
_BLOCKED_SUFFIXES = (".local", ".localhost", ".internal", ".home.arpa")


def _is_public_ip(ip_str: str) -> bool:
    try:
        ip = ipaddress.ip_address(ip_str)
    except ValueError:
        return False
    # Handle IPv4-mapped IPv6 addresses (e.g. ::ffff:127.0.0.1)
    if isinstance(ip, ipaddress.IPv6Address) and ip.ipv4_mapped is not None:
        ip = ip.ipv4_mapped
    return bool(
        ip.is_global
        and not ip.is_private
        and not ip.is_loopback
        and not ip.is_link_local
        and not ip.is_multicast
        and not ip.is_reserved
        and not ip.is_unspecified
    )


def is_safe_public_url(url: str) -> bool:
    """
    Return True ONLY when `url` is an http/https URL whose hostname resolves
    exclusively to globally routable public IP addresses (SSRF protection).
    """
    clean = (url or "").strip()
    if not clean:
        return False
    try:
        parsed = urlparse(clean)
    except ValueError:
        return False

    if parsed.scheme.lower() not in ("http", "https"):
        return False
    if parsed.username or parsed.password:
        return False

    host = (parsed.hostname or "").strip().lower().rstrip(".")
    if not host or host in _BLOCKED_HOSTNAMES or host.endswith(_BLOCKED_SUFFIXES):
        return False

    # Direct IP literal check
    try:
        ipaddress.ip_address(host)
        return _is_public_ip(host)
    except ValueError:
        pass

    # Resolve hostname and verify ALL returned A/AAAA records are public IPs
    try:
        infos = socket.getaddrinfo(host, parsed.port or (443 if parsed.scheme.lower() == "https" else 80), type=socket.SOCK_STREAM)
    except OSError:
        return False

    if not infos:
        return False
    for info in infos:
        sockaddr = info[4]
        if not sockaddr:
            return False
        if not _is_public_ip(str(sockaddr[0])):
            return False
    return True


class _SafeRedirectHandler(HTTPRedirectHandler):
    """Reject HTTP redirects pointing to private, loopback, or metadata hosts."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not is_safe_public_url(newurl):
            logger.warning("Blocked unsafe redirect target (SSRF guard)")
            raise HTTPError(newurl, 403, "Blocked unsafe redirect target", headers, fp)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


_SAFE_OPENER = build_opener(_SafeRedirectHandler)


def safe_urlopen(req: Request, *, timeout: float):
    """Open a public HTTP(S) request only after validating the URL and redirects."""
    url = req.full_url if isinstance(req, Request) else str(req)
    if not is_safe_public_url(url):
        raise ValueError("blocked_unsafe_url")
    return _SAFE_OPENER.open(req, timeout=timeout)
