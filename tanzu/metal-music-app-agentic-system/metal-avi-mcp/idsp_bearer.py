"""AgentMinder access tokens on an MCP server.

The server is an OAuth resource server, as the MCP authorization
specification describes:

1. It serves RFC 9728 protected resource metadata without a bearer.
2. A request without a valid token gets 401, with that metadata's URL in
   WWW-Authenticate.
3. A token is valid only if AgentMinder signed it, it has not expired, and
   its ``aud`` names this server's own URL. A token for the gateway's route
   is not for this server.
4. A valid token may use the tools its ``scope`` names, and no others. One
   that names none gets 403.

AgentMinder's gateway holds such a token (terraform/agentic-ops,
backend-auth.tf). An agent does not: its token carries intents
(``urn:iam:agent:intent:*``), which only the gateway can turn into tools.
An intent grants nothing here, so an agent that calls this server directly
gets no tool. See decision 61.

metal-k8s-mcp and metal-avi-mcp have the same copy of this file. Never log
bearer values.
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

# No trailing slash. Agent Builder RFC 8414 path-inserts this into
# /.well-known/oauth-authorization-server/<tenant>. A trailing slash
# makes IDSP treat the tenant as "default/" and return 400.
DEFAULT_ISSUER = "https://${AGENTMINDER_HOST}/default"
DEFAULT_JWKS = "https://${AGENTMINDER_HOST}/default/oauth2/v1/jwks"
OPR_PATHS = (
    "/.well-known/oauth-protected-resource",
    "/.well-known/oauth-protected-resource/mcp",
)

_jwks_lock = threading.Lock()
_jwks_cache: tuple[float, dict[str, Any]] | None = None
_JWKS_TTL = 300.0


def issuer() -> str:
    raw = (os.environ.get("IDSP_ISSUER") or DEFAULT_ISSUER).strip()
    return raw.rstrip("/")


def jwks_uri() -> str:
    """JWKS for the issuer. The placeholder default is not a real URL."""
    explicit = (os.environ.get("IDSP_JWKS_URI") or "").strip()
    if explicit and "${" not in explicit:
        return explicit
    return issuer().rstrip("/") + "/oauth2/v1/jwks"


def resource_url(*, default: str) -> str:
    return (os.environ.get("MCP_RESOURCE_URL") or default).strip().rstrip("/")


def protected_resource(*, default_resource: str, scopes: Iterable[str], name: str) -> dict[str, Any]:
    return {
        "resource": resource_url(default=default_resource),
        "authorization_servers": [issuer()],
        "bearer_methods_supported": ["header"],
        "scopes_supported": list(scopes),
        "resource_name": name,
    }


def metadata_url(*, default_resource: str) -> str:
    """Where this server's protected resource metadata is."""
    parts = urllib.parse.urlsplit(resource_url(default=default_resource))
    return f"{parts.scheme}://{parts.netloc}{OPR_PATHS[0]}"


def www_authenticate(*, default_resource: str, missing_scopes: Iterable[str] = ()) -> str:
    """The challenge for a 401, or for a 403 when ``missing_scopes`` is given."""
    value = f'Bearer resource_metadata="{metadata_url(default_resource=default_resource)}"'
    scopes = " ".join(missing_scopes)
    if scopes:
        value += f', error="insufficient_scope", scope="{scopes}"'
    return value


def is_opr_path(path: str) -> bool:
    p = (path or "").split("?", 1)[0]
    return p in OPR_PATHS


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


def _aud_list(claim: Any) -> list[str]:
    if claim is None:
        return []
    if isinstance(claim, str):
        return [claim]
    if isinstance(claim, (list, tuple)):
        return [str(x) for x in claim if x]
    return []


def audience_ok(claims: dict[str, Any], resource: str) -> bool:
    return resource.rstrip("/") in {a.rstrip("/") for a in _aud_list(claims.get("aud"))}


def granted_tools(claims: dict[str, Any], tools: Iterable[str]) -> set[str]:
    """The tools that the token's scope names."""
    return (_scope_set(claims.get("scope")) | _scope_set(claims.get("scp"))) & set(tools)


def _ssl_ctx() -> ssl.SSLContext:
    if (os.environ.get("IDSP_TLS_VERIFY") or "").strip().lower() in ("0", "false", "no"):
        return ssl._create_unverified_context()
    # Lab AgentMinder often uses the lab CA; default to unverified unless asked.
    if (os.environ.get("IDSP_TLS_VERIFY") or "").strip().lower() in ("1", "true", "yes"):
        return ssl.create_default_context()
    return ssl._create_unverified_context()


def _open_issuer(req: urllib.request.Request, timeout: float):
    """Reach the issuer by IP when the cell DNS does not know the Avi name."""
    ctx = _ssl_ctx()
    ip = (os.environ.get("AGENTMINDER_CONNECT_IP") or "").strip()
    parsed = urllib.parse.urlparse(req.full_url)
    host = parsed.hostname or ""
    if not ip or not host:
        return urllib.request.urlopen(req, context=ctx, timeout=timeout)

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

    return urllib.request.build_opener(Handler()).open(req, timeout=timeout)


def _load_jwks() -> dict[str, Any]:
    global _jwks_cache
    now = time.time()
    with _jwks_lock:
        if _jwks_cache and _jwks_cache[0] > now:
            return _jwks_cache[1]
    req = urllib.request.Request(jwks_uri(), method="GET")
    with _open_issuer(req, 10) as resp:
        doc = json.loads(resp.read().decode())
    if not isinstance(doc, dict) or not isinstance(doc.get("keys"), list):
        raise ValueError("jwks document missing keys")
    with _jwks_lock:
        _jwks_cache = (now + _JWKS_TTL, doc)
    return doc


def verify_idsp_jwt(token: str) -> dict[str, Any] | None:
    """Return claims if this is a live IDSP access token, else None.

    Does not check the audience or the scope; see claims_for.
    """
    try:
        import jwt  # PyJWT — already on the vcf-mcp / tanzu-mcp droplets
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
                "verify_aud": False,  # claims_for matches it
                "verify_iss": False,
                "require": ["exp", "iss"],
            },
        )
    except Exception:
        return None
    if not isinstance(claims, dict):
        return None
    got = str(claims.get("iss") or "").rstrip("/")
    want = issuer().rstrip("/")
    if got != want:
        return None
    return claims


def claims_for(token: str | None, *, default_resource: str) -> dict[str, Any] | None:
    """Claims of a live AgentMinder token issued for this server, else None."""
    if not token:
        return None
    claims = verify_idsp_jwt(token)
    if not claims or not audience_ok(claims, resource_url(default=default_resource)):
        return None
    return claims
