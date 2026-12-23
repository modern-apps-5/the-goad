"""Who may call the MCP servers, and which tools. Decision 61.

Starts the three real servers' HTTP layers and calls them with tokens signed
by a throwaway key. No lab is needed.

    uv run --with 'mcp>=2' --with httpx --with PyYAML --with uvicorn \
      --with starlette --with 'PyJWT[crypto]' python tests/test_mcp_access.py
"""

from __future__ import annotations

import importlib.util
import json
import os
import pathlib
import socket
import sys
import threading
import time
import unittest
import urllib.error
import urllib.request

import jwt
from cryptography.hazmat.primitives.asymmetric import rsa

ROOT = pathlib.Path(__file__).resolve().parent.parent
ISSUER = "https://idsp.test/default"
GATEWAY = ISSUER + "/aigateway/v1/mcp/route"
KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
OTHER_KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
JWKS = {"keys": [{**json.loads(jwt.algorithms.RSAAlgorithm.to_jwk(KEY.public_key())), "kid": "k", "alg": "RS256"}]}
INTENT = "urn:iam:agent:intent:"


def token(aud, scope, *, key=KEY, issuer=ISSUER, ttl=60) -> str:
    claims = {"iss": issuer, "aud": aud, "scope": scope, "exp": int(time.time()) + ttl}
    return jwt.encode(claims, key, algorithm="RS256", headers={"kid": "k"})


def load(name: str, path: pathlib.Path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def post(url: str, bearer: str | None, method: str, params: dict | None = None):
    """(status, WWW-Authenticate, body text)"""
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or {}}).encode()
    headers = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream"}
    if bearer:
        headers["Authorization"] = f"Bearer {bearer}"
    try:
        with urllib.request.urlopen(urllib.request.Request(url, body, headers), timeout=20) as resp:
            return resp.status, "", resp.read().decode()
    except urllib.error.HTTPError as err:
        return err.code, err.headers.get("WWW-Authenticate") or "", err.read().decode()


class Rules:
    """The rules every server keeps. Subclasses start one server each."""

    url = ""
    resource = ""
    read_tool = other_read_tool = ""

    def init(self, bearer):
        return post(self.url, bearer, "initialize", {
            "protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "t", "version": "0"},
        })

    def assert_unauthorized(self, bearer):
        status, challenge, _ = self.init(bearer)
        self.assertEqual(status, 401)
        self.assertIn("/.well-known/oauth-protected-resource", challenge)

    def assert_no_scope(self, bearer):
        for method, params in (("initialize", {}), ("tools/list", {}), ("tools/call", {"name": self.read_tool})):
            status, challenge, _ = post(self.url, bearer, method, params)
            self.assertEqual(status, 403, method)
            self.assertIn('error="insufficient_scope"', challenge)

    def test_gateway_token_is_accepted(self):
        status, _, _ = self.init(token([self.resource, ISSUER + "/"], f"{self.read_tool} urn:iam:m.meclient"))
        self.assertEqual(status, 200)

    def test_no_bearer(self):
        self.assert_unauthorized(None)

    def test_agent_token_for_the_gateway_is_refused(self):
        self.assert_unauthorized(token([GATEWAY, ISSUER + "/"], INTENT + self.read_tool))

    def test_token_for_the_gateway_with_a_tool_scope_is_refused(self):
        self.assert_unauthorized(token([GATEWAY], self.read_tool))

    def test_intent_grants_nothing(self):
        self.assert_no_scope(token([GATEWAY, self.resource], INTENT + self.read_tool))
        self.assert_no_scope(token(self.resource, INTENT + self.read_tool))

    def test_no_tool_scope(self):
        self.assert_no_scope(token(self.resource, "urn:iam:m.meclient"))
        self.assert_no_scope(token(self.resource, "tools"))

    def test_bad_signature_issuer_or_age(self):
        self.assert_unauthorized(token(self.resource, self.read_tool, key=OTHER_KEY))
        self.assert_unauthorized(token(self.resource, self.read_tool, issuer="https://other.test"))
        self.assert_unauthorized(token(self.resource, self.read_tool, ttl=-60))


class SmallServerRules(Rules):
    """k8s and avi: the JSON-RPC layer in mcp_http.py."""

    module = ""

    @classmethod
    def setUpClass(cls):
        app = ROOT / cls.module
        cls.resource = f"https://{cls.module}.test/mcp"
        os.environ.update(
            IDSP_ISSUER=ISSUER, MCP_RESOURCE_URL=cls.resource,
            MCP_READ_TOKEN="static-read-token", MCP_WRITE_TOKEN="static-write-token",
        )
        bearer = load(f"idsp_bearer_{cls.module}", app / "idsp_bearer.py")
        bearer._load_jwks = lambda: JWKS
        cls.http = load(f"mcp_http_{cls.module}", app / "mcp_http.py")
        cls.server = cls.make_server()
        for name, read_only in ((cls.read_tool, True), (cls.other_read_tool, True), ("write_tool", False)):
            cls.server.add(cls.http.Tool(name, name, {"type": "object"}, lambda args: {"ran": True}, read_only=read_only))
        port = free_port()
        cls.url = f"http://127.0.0.1:{port}/mcp"
        cls.bearer = bearer
        threading.Thread(target=cls.http.serve, args=(cls.server, "127.0.0.1", port), daemon=True).start()
        time.sleep(0.3)

    def setUp(self):
        # Each server imports its own copy by this name.
        sys.modules["idsp_bearer"] = self.bearer

    def tools(self, bearer):
        doc = json.loads(post(self.url, bearer, "tools/list")[2])
        return {t["name"] for t in doc["result"]["tools"]}

    def call(self, bearer, name):
        return json.loads(post(self.url, bearer, "tools/call", {"name": name, "arguments": {}})[2])

    def test_only_the_named_tools(self):
        bearer = token(self.resource, self.read_tool)
        self.assertEqual(self.tools(bearer), {self.read_tool})
        self.assertIn("result", self.call(bearer, self.read_tool))
        self.assertIn("error", self.call(bearer, self.other_read_tool))
        self.assertIn("error", self.call(bearer, "write_tool"))

    def test_static_tokens_still_work(self):
        self.assertEqual(self.tools("static-read-token"), {self.read_tool, self.other_read_tool})
        self.assertIn("write_tool", self.tools("static-write-token"))


class K8s(SmallServerRules, unittest.TestCase):
    module, read_tool, other_read_tool = "metal-k8s-mcp", "k8s_list_pods", "k8s_events"

    @classmethod
    def make_server(cls):
        return cls.http.McpServer("k8s-mcp")


class Avi(SmallServerRules, unittest.TestCase):
    module, read_tool, other_read_tool = "metal-avi-mcp", "avi_vs_health", "avi_latency"

    @classmethod
    def make_server(cls):
        return cls.http.McpServer("avi-mcp", "1", "static-read-token", "static-write-token")

    def test_write_scope_is_not_enough(self):
        self.assert_no_scope(token(self.resource, "write_tool"))


class Vcf(Rules, unittest.TestCase):
    read_tool, other_read_tool = "vcf_list_vms", "vcf_get_vm"
    resource = "https://metal-vcf-mcp.test/mcp"

    @classmethod
    def setUpClass(cls):
        import uvicorn

        app = ROOT / "metal-vcf-mcp"
        sys.path.insert(0, str(app))
        port = free_port()
        cls.url = f"http://127.0.0.1:{port}/mcp"
        os.environ.update(
            VCF_MCP_OAUTH_ISSUER=ISSUER, VCF_MCP_RESOURCE_URL=cls.resource,
            VCF_ALLOWED_HOSTS=f"127.0.0.1:{port}", VCF_MCP_HOSTS_FILE=str(app / "hosts.json"),
            VCF_MCP_SPEC_DIR=str(app / "specs"), VCF_READ_TOKEN="static-read-token",
        )
        from vcf_mcp import oauth_bearer, server, tools

        oauth_bearer._load_jwks = lambda: JWKS
        # No VCF here: the tool answers without calling one.
        cls.ran = []
        tools.list_vms = lambda *a, **k: cls.ran.append("list_vms") or {"ok": True}
        config = uvicorn.Config(server.build_http_app(), host="127.0.0.1", port=port, log_level="error")
        threading.Thread(target=uvicorn.Server(config).run, daemon=True).start()
        for _ in range(100):
            try:
                socket.create_connection(("127.0.0.1", port), 0.2).close()
                break
            except OSError:
                time.sleep(0.1)

    def session_call(self, bearer, name):
        """tools/call in a real MCP session, as the gateway makes it."""
        headers = {
            "Content-Type": "application/json", "Accept": "application/json, text/event-stream",
            "Authorization": f"Bearer {bearer}",
        }

        def send(payload):
            req = urllib.request.Request(self.url, json.dumps(payload).encode(), headers)
            with urllib.request.urlopen(req, timeout=20) as resp:
                return resp.status, resp.headers.get("Mcp-Session-Id"), resp.read().decode()

        _, session, _ = send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {
            "protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "t", "version": "0"}}})
        if session:
            headers["Mcp-Session-Id"] = session
        headers["MCP-Protocol-Version"] = "2025-06-18"
        send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        try:
            return send({"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": name, "arguments": {}}})
        except urllib.error.HTTPError as err:
            return err.code, err.headers.get("WWW-Authenticate"), err.read().decode()

    def test_named_tool_runs(self):
        status, _, body = self.session_call(token(self.resource, self.read_tool), self.read_tool)
        self.assertEqual(status, 200, body)
        self.assertIn('"result"', body)
        self.assertNotIn('"isError":true', body)

    def test_only_the_named_tools(self):
        for name in (self.other_read_tool, "vcf_call", "vcf_stop_vm"):
            status, challenge, _ = self.session_call(token(self.resource, self.read_tool), name)
            self.assertEqual(status, 403, name)
            self.assertIn(f'scope="{name}"', challenge)

    def test_batch_cannot_hide_a_call(self):
        from vcf_mcp.server import _called_tools

        batch = [{"method": "ping"}, {"method": "tools/call", "params": {"name": "vcf_call"}}]
        self.assertEqual(_called_tools(json.dumps(batch).encode()), {"vcf_call"})


if __name__ == "__main__":
    unittest.main()
