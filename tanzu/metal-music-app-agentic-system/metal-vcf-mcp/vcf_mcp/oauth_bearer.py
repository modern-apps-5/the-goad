"""OAuth 2.0 bearer tokens on the HTTP transport.

When vcf-mcp runs as a Streamable HTTP server it is an OAuth *resource
server*. Two kinds of bearer are accepted:

1. The static ``VCF_READ_TOKEN`` / ``VCF_ADMIN_TOKEN`` (see ``server.py``).
2. A JWT access token issued by the authorization server named in
   ``VCF_MCP_OAUTH_ISSUER``. The token must be signed by that issuer's
   JWKS, unexpired, and carry an ``aud`` that names this server's own
   ``/mcp`` URL.

Such a token may use the tools its ``scope`` names (``vcf_list_vms``,
``vcf_call`` ...), and no others. Naming a write tool gives the ``admin``
capability, naming only read tools gives ``read``. A token that names no
tool gets 403.

An agent gateway in front of this server presents a token of its own,
issued for this server, not the agent's. An agent's token carries intents,
which only the gateway can turn into tools, so it is worth nothing here.

This module also serves RFC 9728 Protected Resource Metadata at
``/.well-known/oauth-protected-resource`` so clients can discover the
issuer, and advertises it in ``WWW-Authenticate`` on 401.

Never log bearer values.
"""

from __future__ import annotations

import json
import os
import ssl
import threading
import time
import urllib.parse
import urllib.request
from typing import Any, Iterable

OPR_PATHS = (
    "/.well-known/oauth-protected-resource",
    "/.well-known/oauth-protected-resource/mcp",
)

_jwks_lock = threading.Lock()
_jwks_cache: tuple[float, dict[str, Any]] | None = None
_JWKS_TTL = 300.0


# --------------------------------------------------------------------------
# configuration
# --------------------------------------------------------------------------


def issuer() -> str:
    """Authorization server issuer, no trailing slash. Empty disables JWTs."""
    return (os.environ.get("VCF_MCP_OAUTH_ISSUER") or "").strip().rstrip("/")


def enabled() -> bool:
    return bool(issuer())


def jwks_uri() -> str:
    explicit = (os.environ.get("VCF_MCP_OAUTH_JWKS_URI") or "").strip()
    if explicit:
        return explicit
    return _discover_jwks_uri()


def resource_url(*, default: str = "") -> str:
    raw = (os.environ.get("VCF_MCP_RESOURCE_URL") or default).strip()
    return raw.rstrip("/")


# --------------------------------------------------------------------------
# metadata
# --------------------------------------------------------------------------


def protected_resource(*, default_resource: str, scopes: Iterable[str], name: str) -> dict[str, Any]:
    doc: dict[str, Any] = {
        "resource": resource_url(default=default_resource),
        "bearer_methods_supported": ["header"],
        "scopes_supported": list(scopes),
        "resource_name": name,
    }
    if enabled():
        doc["authorization_servers"] = [issuer()]
    return doc


def www_authenticate(*, metadata_url: str, missing_scopes: Iterable[str] = ()) -> str:
    """The challenge for a 401, or for a 403 when ``missing_scopes`` is given."""
    value = f'Bearer resource_metadata="{metadata_url}"'
    scopes = " ".join(missing_scopes)
    if scopes:
        value += f', error="insufficient_scope", scope="{scopes}"'
    return value


def is_opr_path(path: str) -> bool:
    p = (path or "").split("?", 1)[0]
    return p in OPR_PATHS


# --------------------------------------------------------------------------
# claims helpers (pure, unit-testable)
# --------------------------------------------------------------------------


def looks_like_jwt(token: str) -> bool:
    if token.count(".") != 2:
        return False
    header, payload, sig = token.split(".")
    return bool(header and payload and sig)


def _scope_set(claim: Any) -> set[str]:
    if isinstance(claim, str):
        return {p for p in claim.split() if p}
    if isinstance(claim, (list, tuple)):
        return {str(p) for p in claim if p}
    return set()


def scopes_of(claims: dict[str, Any] | None) -> set[str]:
    if not isinstance(claims, dict):
        return set()
    return _scope_set(claims.get("scope")) | _scope_set(claims.get("scp"))


def _aud_list(claim: Any) -> list[str]:
    if claim is None:
        return []
    if isinstance(claim, str):
        return [claim]
    if isinstance(claim, (list, tuple)):
        return [str(x) for x in claim if x]
    return []


def audience_ok(claims: dict[str, Any], resource: str) -> bool:
    return bool(resource) and resource.rstrip("/") in {
        a.rstrip("/") for a in _aud_list(claims.get("aud"))
    }


def granted_tools(claims: dict[str, Any] | None, tools: Iterable[str]) -> set[str]:
    """The tools that the token's scope names."""
    return scopes_of(claims) & set(tools)


# --------------------------------------------------------------------------
# verification (network)
# --------------------------------------------------------------------------


def _ssl_ctx() -> ssl.SSLContext:
    flag = (os.environ.get("VCF_MCP_OAUTH_TLS_VERIFY") or "1").strip().lower()
    if flag in ("0", "false", "no", "off"):
        return ssl._create_unverified_context()
    return ssl.create_default_context()


def _get_json(url: str) -> dict[str, Any]:
    req = urllib.request.Request(url, method="GET")
    ctx = _ssl_ctx()
    ip = (os.environ.get("AGENTMINDER_CONNECT_IP") or "").strip()
    parsed = urllib.parse.urlparse(url)
    host = parsed.hostname or ""
    if ip and host and url.startswith("https://"):

        class Handler(urllib.request.HTTPSHandler):
            def https_open(self, request):
                def mk(h, timeout=None, source_address=None):
                    class Conn(urllib.request.http.client.HTTPSConnection):
                        def connect(self):
                            import socket

                            sock = socket.create_connection((ip, 443), self.timeout)
                            self.sock = ctx.wrap_socket(sock, server_hostname=host)

                    return Conn(h, timeout=timeout, context=ctx)

                return self.do_open(mk, request)

        resp_cm = urllib.request.build_opener(Handler()).open(req, timeout=10)
    else:
        resp_cm = urllib.request.urlopen(req, context=ctx, timeout=10)
    with resp_cm as resp:
        doc = json.loads(resp.read().decode())
    if not isinstance(doc, dict):
        raise ValueError("expected a JSON object")
    return doc


def _discover_jwks_uri() -> str:
    """RFC 8414 / OpenID discovery from the issuer."""
    base = issuer()
    if not base:
        return ""
    for path in ("/.well-known/oauth-authorization-server", "/.well-known/openid-configuration"):
        try:
            doc = _get_json(base + path)
        except Exception:
            continue
        uri = doc.get("jwks_uri")
        if isinstance(uri, str) and uri:
            return uri
    return ""


def _load_jwks() -> dict[str, Any]:
    global _jwks_cache
    now = time.time()
    with _jwks_lock:
        if _jwks_cache and _jwks_cache[0] > now:
            return _jwks_cache[1]
    uri = jwks_uri()
    if not uri:
        raise ValueError("no jwks_uri: set VCF_MCP_OAUTH_JWKS_URI or make the issuer discoverable")
    doc = _get_json(uri)
    if not isinstance(doc.get("keys"), list):
        raise ValueError("jwks document missing keys")
    with _jwks_lock:
        _jwks_cache = (now + _JWKS_TTL, doc)
    return doc


def verify_jwt(token: str) -> dict[str, Any] | None:
    """Return claims for a live token from the configured issuer, else None.

    Does not check the audience or the scope; see ``claims_for``.
    """
    if not enabled():
        return None
    try:
        import jwt  # PyJWT[crypto]
        from jwt import PyJWK
    except ImportError:
        return None
    if not looks_like_jwt(token):
        return None
    try:
        header = jwt.get_unverified_header(token)
    except Exception:
        return None
    kid = header.get("kid")
    try:
        jwks = _load_jwks()
    except Exception:
        return None
    key = None
    for item in jwks.get("keys") or []:
        if not isinstance(item, dict):
            continue
        if kid and item.get("kid") != kid:
            continue
        try:
            key = PyJWK.from_dict(item).key
            break
        except Exception:
            continue
    if key is None:
        return None
    try:
        claims = jwt.decode(
            token,
            key=key,
            algorithms=["RS256", "ES256"],
            options={
                "verify_aud": False,  # multi-valued aud matched by audience_ok
                "verify_iss": False,  # matched below without trailing-slash pain
                "require": ["exp", "iss"],
            },
        )
    except Exception:
        return None
    if not isinstance(claims, dict):
        return None
    if str(claims.get("iss") or "").rstrip("/") != issuer():
        return None
    return claims


def claims_for(presented: str | None, *, default_resource: str) -> dict[str, Any] | None:
    """Claims of a live token issued for this server, else None."""
    if not presented:
        return None
    claims = verify_jwt(presented)
    if not claims or not audience_ok(claims, resource_url(default=default_resource)):
        return None
    return claims
