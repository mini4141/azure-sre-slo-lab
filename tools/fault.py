"""Read or set the injected error rate: python -m tools.fault [RATE]  (no argument reads it)."""
import json
import os
import sys

from tools.loadgen import call

url = os.environ.get("SERVICE_URL", "http://localhost:8000") + "/admin/fault"
code, body = call("PUT", url, {"error_rate": float(sys.argv[1])}) if len(sys.argv) > 1 else call("GET", url)
print(json.dumps(body))
sys.exit(0 if code == 200 else 1)
