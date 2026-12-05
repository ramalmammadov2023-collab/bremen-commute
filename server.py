#!/usr/bin/env python3
"""Tiny web server for the Bremen commute comparer.

It does no calculation itself: every request is handed to the C program
(through the Docker image, or through a local binary for development).

    python3 server.py                        -> uses `docker run --rm commute:1.0`
    COMMUTE_BIN=./commute python3 server.py  -> uses the local binary
    HOST=0.0.0.0 PORT=8000 python3 server.py -> listen on all interfaces
"""
import json
import os
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HOST = os.environ.get("HOST", "127.0.0.1")
PORT = int(os.environ.get("PORT", "8000"))
IMAGE = os.environ.get("IMAGE", "commute:1.0")
LOCAL_BIN = os.environ.get("COMMUTE_BIN")
HERE = os.path.dirname(os.path.abspath(__file__))

# query-string name -> position of the argument in the C program
PARAMS = ["distance", "trips", "single", "pass", "bikecost", "wait", "vot"]
MAX_VALUE_LENGTH = 20

# ---- numbers shown on /metrics (read by Prometheus in Level 5) ----
LOCK = threading.Lock()
STATS = {
    "ok": 0,                                  # calculations that returned a result
    "error": 0,                               # rejected or failed calculations
    "seconds_sum": 0.0,                       # total time spent calculating
    "seconds_count": 0,
    "best": {"walk": 0, "bike": 0, "tram": 0},  # how often each mode won
}


def record(result, seconds, best=None):
    with LOCK:
        STATS[result] += 1
        STATS["seconds_sum"] += seconds
        STATS["seconds_count"] += 1
        if best in STATS["best"]:
            STATS["best"][best] += 1


def render_metrics():
    with LOCK:
        s = json.loads(json.dumps(STATS))
    lines = [
        "# HELP commute_calculations_total Calculations by result.",
        "# TYPE commute_calculations_total counter",
        'commute_calculations_total{result="ok"} %d' % s["ok"],
        'commute_calculations_total{result="error"} %d' % s["error"],
        "# HELP commute_calculation_seconds Time spent in the C program.",
        "# TYPE commute_calculation_seconds summary",
        "commute_calculation_seconds_sum %.6f" % s["seconds_sum"],
        "commute_calculation_seconds_count %d" % s["seconds_count"],
        "# HELP commute_best_overall_total How often each mode was the best overall.",
        "# TYPE commute_best_overall_total counter",
    ]
    for mode, n in s["best"].items():
        lines.append('commute_best_overall_total{mode="%s"} %d' % (mode, n))
    return "\n".join(lines) + "\n"


def run_commute(values):
    """Run the C program with the given 7 strings. Returns (exit_code, text)."""
    if LOCAL_BIN:
        cmd = [LOCAL_BIN] + values
    else:
        cmd = ["docker", "run", "--rm", IMAGE] + values
    # a list (not a shell string) means user input can never run as a command
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
    return proc.returncode, proc.stdout.strip()


class Handler(BaseHTTPRequestHandler):
    def send_body(self, status, body, content_type="application/json"):
        data = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", content_type + "; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def send_error_json(self, status, message):
        self.send_body(status, json.dumps({"error": message}))

    def do_GET(self):
        url = urlparse(self.path)

        if url.path in ("/", "/index.html"):
            with open(os.path.join(HERE, "index.html"), encoding="utf-8") as f:
                self.send_body(200, f.read(), "text/html")
        elif url.path == "/health":
            self.send_body(200, json.dumps({"status": "ok"}))
        elif url.path == "/metrics":
            self.send_body(200, render_metrics(), "text/plain")
        elif url.path == "/calculate":
            self.handle_calculate(parse_qs(url.query))
        else:
            self.send_error_json(404, "not found")

    def handle_calculate(self, query):
        values = []
        for name in PARAMS:
            if name not in query:
                record("error", 0.0)
                self.send_error_json(400, "missing parameter: " + name)
                return
            value = query[name][0].strip()
            if value == "" or len(value) > MAX_VALUE_LENGTH:
                record("error", 0.0)
                self.send_error_json(400, "invalid value for parameter: " + name)
                return
            values.append(value)

        started = time.perf_counter()
        try:
            code, text = run_commute(values)
        except FileNotFoundError:
            self.send_error_json(500, "cannot start the calculator (is Docker running?)")
            return
        except subprocess.TimeoutExpired:
            self.send_error_json(504, "the calculator took too long")
            return

        # exit code 0 = result, 1 = the C program rejected the input
        elapsed = time.perf_counter() - started
        if code == 0:
            try:
                best = json.loads(text).get("best_overall")
            except ValueError:
                best = None
            record("ok", elapsed, best)
        else:
            record("error", elapsed)
        self.send_body(200 if code == 0 else 400, text)


if __name__ == "__main__":
    server = ThreadingHTTPServer((HOST, PORT), Handler)
    mode = "binary " + LOCAL_BIN if LOCAL_BIN else "docker image " + IMAGE
    print(f"Serving on http://{HOST}:{PORT}  (calculator: {mode})", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nbye")
