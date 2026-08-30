#!/usr/bin/env python3
"""
OpenAgents inference shim — production version (2026-08-29, Livingry)

Bridges OpenAI-compatible clients (OpenCode, curl, SDKs) to the OpenAgents
inference proxy. The proxy answers ONLY at the bare path /api/inference/proxy
and only accepts per-thread grant tokens (sig_...), NOT account API tokens
(oa_pat_...). This shim listens on 127.0.0.1:8787, forwards POST /chat/completions
to the proxy with the bearer grant token from the environment, and streams SSE back.

Fix history:
  v1 (09-openagents-inference-shim.py): initial, forced Accept: text/event-stream -> 406
  v2 (this file): removed forced Accept header, works with proxy negotiation

Security:
  - Binds 127.0.0.1 ONLY (loopback). Never expose on a network interface.
  - Token comes from env var OPENAGENTS_INFERENCE_TOKEN only. Never from a file.
  - No logging of request/response bodies (metadata only).
  - Remove once OpenAgents serves /chat/completions natively.

Usage:
  OPENAGENTS_INFERENCE_TOKEN=sig_... python3 oa-inference-shim.py
  # or use the grant-mint launcher (oa-billing-session.sh) which mints the token for you
"""
import json
import os
import sys
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PROXY_URL = os.environ.get("OPENAGENTS_PROXY_URL", "https://openagents.com/api/inference/proxy")
TOKEN = os.environ.get("OPENAGENTS_INFERENCE_TOKEN", "")


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.path.split("?")[0] != "/chat/completions":
            self.send_error(404, "only /chat/completions is served")
            return
        if not TOKEN:
            self._json_error(500, "OPENAGENTS_INFERENCE_TOKEN not set")
            return
        try:
            length = int(self.headers.get("Content-Length", 0))
            body = self.rfile.read(length) if length else b"{}"
        except Exception:
            self._json_error(400, "could not read request body")
            return

        # Inject stream=true if the client didn't set it (proxy always streams)
        try:
            payload = json.loads(body)
            if "stream" not in payload:
                payload["stream"] = True
                body = json.dumps(payload).encode()
        except (json.JSONDecodeError, TypeError):
            pass  # forward as-is if not valid JSON

        req = urllib.request.Request(
            PROXY_URL,
            data=body,
            method="POST",
            headers={
                "Authorization": "Bearer " + TOKEN,
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                self.send_response(resp.status)
                self.send_header("Content-Type", resp.headers.get("Content-Type", "text/event-stream"))
                self.send_header("Cache-Control", "no-cache")
                self.end_headers()
                while True:
                    chunk = resp.read(4096)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    self.wfile.flush()
        except urllib.error.HTTPError as e:
            err_body = e.read(2048)
            self.send_response(e.code)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(err_body)
        except Exception as e:
            self._json_error(502, f"upstream error: {e}")

    def do_GET(self):
        """Health check endpoint."""
        if self.path == "/health":
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(json.dumps({"status": "ok", "token_set": bool(TOKEN)}).encode())
        else:
            self.send_error(404, "use POST /chat/completions or GET /health")

    def _json_error(self, code, message):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps({"error": {"message": message}}).encode())

    def log_message(self, fmt, *args):
        sys.stderr.write("[shim] %s\n" % (fmt % args))


def main():
    port = int(os.environ.get("OPENAGENTS_SHIM_PORT", "8787"))
    if not TOKEN:
        print("WARNING: OPENAGENTS_INFERENCE_TOKEN is not set; requests will 500.", file=sys.stderr)
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"OpenAgents inference shim on http://127.0.0.1:{port} -> {PROXY_URL}", file=sys.stderr)
    print(f"  Health:  GET  http://127.0.0.1:{port}/health", file=sys.stderr)
    print(f"  Infer:   POST http://127.0.0.1:{port}/chat/completions", file=sys.stderr)
    server.serve_forever()


if __name__ == "__main__":
    main()