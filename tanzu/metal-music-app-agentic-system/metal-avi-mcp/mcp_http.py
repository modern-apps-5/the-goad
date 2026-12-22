"""Small JSON-RPC MCP over HTTP. No third-party SDK.

Read and write tokens must both be set, and they must differ.
This server does not log Authorization headers.

Behind the AgentMinder AI Gateway the gateway presents an AgentMinder
access token of its own, issued for this server. `idsp_bearer` (the same
file as in metal-k8s-mcp) checks the signature, issuer and audience. Such a
caller only ever gets read access, and only the tools its scope names. A
token that names none gets 403.
"""

from __future__ import annotations

import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any, Callable

ToolFn = Callable[[dict[str, Any]], dict[str, Any]]


class Tool:
    def __init__(self, name: str, description: str, schema: dict, fn: ToolFn, *, read_only: bool):
        self.name = name
        self.description = description
        self.schema = schema
        self.fn = fn
        self.read_only = read_only

    def list_item(self) -> dict:
        return {"name": self.name, "description": self.description, "inputSchema": self.schema}


def _idsp():
    try:
        import idsp_bearer
    except ImportError:
        return None
    return idsp_bearer


class McpServer:
    def __init__(self, name: str, version: str, read_token: str, write_token: str):
        if not read_token or not write_token:
            raise SystemExit("MCP_READ_TOKEN and MCP_WRITE_TOKEN must be set")
        if read_token == write_token:
            raise SystemExit("MCP_READ_TOKEN and MCP_WRITE_TOKEN must differ")
        self.name = name
        self.version = version
        self.read_token = read_token
        self.write_token = write_token
        self.tools: dict[str, Tool] = {}
        self.health_extra: dict[str, Any] = {}
        self.resource_url = (os.environ.get("MCP_RESOURCE_URL") or "").strip().rstrip("/")

    def add(self, tool: Tool) -> None:
        self.tools[tool.name] = tool

    def protected_resource(self) -> dict:
        issuer = (os.environ.get("IDSP_ISSUER") or "https://${AGENTMINDER_HOST}/default").rstrip("/")
        return {
            "resource": self.resource_url,
            "authorization_servers": [issuer],
            "bearer_methods_supported": ["header"],
            "scopes_supported": [t.name for t in self.tools.values() if t.read_only],
            "resource_name": self.name,
        }

    @staticmethod
    def _bearer(header: str | None) -> str:
        if not header or not header.lower().startswith("bearer "):
            return ""
        return header.split(" ", 1)[1].strip()

    def access_for(self, header: str | None) -> tuple[str, set[str] | None] | None:
        """(role, granted tools) for a bearer, or None when it is not valid.

        A static token has a role and no list of tools (None). An
        AgentMinder token has the read tools its scope names, which can be
        none.
        """
        token = self._bearer(header)
        if not token:
            return None
        if token == self.write_token:
            return "write", None
        if token == self.read_token:
            return "read", None
        ib = _idsp()
        if ib is None or not self.resource_url:
            return None
        claims = ib.claims_for(token, default_resource=self.resource_url)
        if claims is None:
            return None
        return "read", ib.granted_tools(claims, self._read_tools())

    def _read_tools(self) -> list[str]:
        return [t.name for t in self.tools.values() if t.read_only]

    def challenge(self, *, insufficient_scope: bool = False) -> dict[str, str]:
        """WWW-Authenticate for a 401 or 403 (RFC 9728, RFC 6750)."""
        ib = _idsp()
        if ib is None or not self.resource_url:
            return {"WWW-Authenticate": "Bearer"}
        return {
            "WWW-Authenticate": ib.www_authenticate(
                default_resource=self.resource_url,
                missing_scopes=self._read_tools() if insufficient_scope else (),
            )
        }

    def handle(self, body: dict, role: str, granted: set[str] | None = None) -> dict:
        req_id = body.get("id")
        method = body.get("method") or ""
        params = body.get("params") or {}
        if method == "initialize":
            requested = str(params.get("protocolVersion") or "") if isinstance(params, dict) else ""
            supported = ("2025-06-18", "2025-03-26", "2024-11-05")
            version = requested if requested in supported else supported[0]
            return {
                "jsonrpc": "2.0",
                "id": req_id,
                "result": {
                    "protocolVersion": version,
                    "capabilities": {"tools": {}},
                    "serverInfo": {"name": self.name, "version": self.version},
                },
            }
        if method in ("notifications/initialized", "notifications/cancelled", "ping"):
            return {"jsonrpc": "2.0", "id": req_id, "result": {}}
        if method == "tools/list":
            tools = [
                t.list_item()
                for t in self.tools.values()
                if (role == "write" or t.read_only) and (granted is None or t.name in granted)
            ]
            return {"jsonrpc": "2.0", "id": req_id, "result": {"tools": tools}}
        if method == "tools/call":
            name = params.get("name") or ""
            args = params.get("arguments") or {}
            tool = self.tools.get(name)
            if tool is None:
                return _err(req_id, -32601, f"unknown tool {name}")
            if granted is not None and name not in granted:
                return _err(req_id, -32603, f"intent denied: {name} is not in this grant")
            if role == "read" and not tool.read_only:
                return _err(req_id, -32603, f"intent denied: {name} needs write access")
            try:
                result = tool.fn(args if isinstance(args, dict) else {})
            except Exception as exc:
                return _err(req_id, -32603, str(exc)[:400])
            return {
                "jsonrpc": "2.0",
                "id": req_id,
                "result": {"content": [{"type": "text", "text": json.dumps(result)}]},
            }
        return _err(req_id, -32601, f"unknown method {method}")


def _err(req_id: Any, code: int, message: str) -> dict:
    return {"jsonrpc": "2.0", "id": req_id, "error": {"code": code, "message": message}}


def serve(server: McpServer, host: str, port: int) -> None:
    mcp = server

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, fmt: str, *args: Any) -> None:
            return

        def _json(self, code: int, payload: dict | list, headers: dict[str, str] | None = None) -> None:
            raw = json.dumps(payload).encode()
            try:
                self.send_response(code)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(raw)))
                for key, value in (headers or {}).items():
                    self.send_header(key, value)
                self.end_headers()
                self.wfile.write(raw)
            except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
                return

        def do_GET(self) -> None:
            path = self.path.split("?", 1)[0]
            if path == "/mcp":
                # No server-initiated stream. A 404 here reads as a dead session.
                self.send_response(405)
                self.send_header("Allow", "POST")
                self.end_headers()
                return
            if path in ("/health", "/"):
                body = {"ok": True, "server": mcp.name}
                body.update(mcp.health_extra)
                self._json(200, body)
                return
            if path in ("/.well-known/oauth-protected-resource", "/.well-known/oauth-protected-resource/mcp"):
                self._json(200, mcp.protected_resource())
                return
            self._json(404, {"ok": False})

        def do_POST(self) -> None:
            path = self.path.split("?", 1)[0]
            if path != "/mcp":
                self._json(404, {"ok": False})
                return
            auth = self.headers.get("Authorization")
            access = mcp.access_for(auth)
            if access is None:
                self._json(401, {"error": "unauthorized"}, mcp.challenge())
                return
            role, granted = access
            if granted is not None and not granted:
                self._json(403, {"error": "insufficient_scope"}, mcp.challenge(insufficient_scope=True))
                return
            length = int(self.headers.get("Content-Length") or "0")
            raw = self.rfile.read(length) if length else b"{}"
            try:
                body = json.loads(raw.decode())
            except json.JSONDecodeError:
                self._json(400, {"error": "bad json"})
                return
            if isinstance(body, list):
                self._json(200, [mcp.handle(item, role, granted) for item in body if isinstance(item, dict)])
                return
            self._json(200, mcp.handle(body, role, granted))

    ThreadingHTTPServer((host, port), Handler).serve_forever()
