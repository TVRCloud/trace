#!/usr/bin/env python3
"""Tiny stand-in for POST /api/integrations/captures, for on-device tests of
the native upload path without a real backend or real key.

  key etk_000...0  -> 401 UNAUTHORIZED
  key etk_111...1  -> 201 created (one per request)
  anything else    -> 401

Every request is appended to ./build/mock_requests.jsonl (method, path,
headers of interest, body) so the test run can be inspected.
"""
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

BAD = "etk_" + "0" * 64
GOOD = "etk_" + "1" * 64
LOG = os.path.join(os.path.dirname(__file__), "..", "build", "mock_requests.jsonl")


class Handler(BaseHTTPRequestHandler):
    counter = 0

    def _send(self, status, payload):
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length).decode() if length else ""
        auth = self.headers.get("Authorization", "")
        os.makedirs(os.path.dirname(LOG), exist_ok=True)
        with open(LOG, "a") as f:
            f.write(json.dumps({
                "path": self.path,
                "idempotencyKey": self.headers.get("Idempotency-Key"),
                "authOk": auth == "Bearer " + GOOD,
                "body": json.loads(raw) if raw else None,
            }) + "\n")
        if self.path != "/api/integrations/captures":
            return self._send(404, {"success": False, "error": {"code": "NOT_FOUND", "message": "no"}, "requestId": "m"})
        if auth != "Bearer " + GOOD:
            return self._send(401, {"success": False, "error": {"code": "UNAUTHORIZED", "message": "Invalid API key"}, "requestId": "m"})
        Handler.counter += 1
        n = Handler.counter
        return self._send(201, {"success": True, "data": {"status": "created", "kind": "transaction", "id": f"tx{n}",
                                                          "transactionId": f"tx{n}", "captureId": f"cap{n}"}, "requestId": "m"})

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 3999
    HTTPServer(("0.0.0.0", port), Handler).serve_forever()
