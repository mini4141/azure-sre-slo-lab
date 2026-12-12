"""Steady traffic against the payments API: creates payments and reads some back.

  python -m tools.loadgen --rps 10 --duration 60
Stops early when /tmp/loadgen.stop exists (scripts/chaos.sh uses that).
"""
import argparse
import json
import os
import random
import threading
import time
import urllib.error
import urllib.request
from collections import Counter

STOP_FILE = "/tmp/loadgen.stop"


def call(method: str, url: str, body: dict | None = None) -> tuple[int, dict]:
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=5) as resp:
            return resp.status, json.loads(resp.read() or b"{}")
    except urllib.error.HTTPError as err:
        return err.code, {}
    except OSError:
        return 0, {}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--url", default=os.environ.get("SERVICE_URL", "http://localhost:8000"))
    parser.add_argument("--rps", type=float, default=10)
    parser.add_argument("--duration", type=float, default=60)
    args = parser.parse_args()

    if os.path.exists(STOP_FILE):
        os.remove(STOP_FILE)
    counts: Counter = Counter()
    ids: list[str] = []
    lock = threading.Lock()

    def one() -> None:
        if ids and random.random() < 0.4:
            with lock:
                payment_id = random.choice(ids)
            code, _ = call("GET", f"{args.url}/payments/{payment_id}")
        else:
            code, payment = call("POST", f"{args.url}/payments",
                                 {"amount": round(random.uniform(1, 500), 2), "currency": random.choice(["EUR", "USD", "IDR"])})
            if code == 201:
                with lock:
                    ids.append(payment["id"])
                    del ids[:-200]
        with lock:
            counts[code] += 1

    end = time.time() + args.duration
    threads: list[threading.Thread] = []
    while time.time() < end and not os.path.exists(STOP_FILE):
        thread = threading.Thread(target=one)
        thread.start()
        threads.append(thread)
        time.sleep(1 / args.rps)
    for thread in threads:
        thread.join()
    print(json.dumps({"requests": sum(counts.values()), "by_status": dict(counts)}))


if __name__ == "__main__":
    main()
