"""Alert receiver. Alertmanager posts to /hook; every alert is logged as one JSON line and kept for GET /alerts.

  python -m tools.webhook   (port 8099)
"""
import json
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ALERTS: list[dict] = []


class Handler(BaseHTTPRequestHandler):
    def _send(self, code: int, payload) -> None:
        body = json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self) -> None:
        if self.path != "/hook":
            return self._send(404, {})
        payload = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        for alert in payload.get("alerts", []):
            entry = {"received_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "status": alert["status"],
                     "alertname": alert["labels"].get("alertname"), "severity": alert["labels"].get("severity"),
                     "slo": alert["labels"].get("slo"), "summary": alert["annotations"].get("summary"),
                     "startsAt": alert.get("startsAt"), "endsAt": alert.get("endsAt")}
            ALERTS.append(entry)
            print(json.dumps({"event": "alert", **entry}), flush=True)
        self._send(200, {"received": len(payload.get("alerts", []))})

    def do_GET(self) -> None:
        if self.path == "/alerts":
            return self._send(200, ALERTS)
        self._send(200 if self.path == "/healthz" else 404, {"status": "ok"})

    def log_message(self, *args) -> None:  # request lines are noise; alerts are logged above
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", int(os.environ.get("PORT", "8099"))), Handler).serve_forever()
