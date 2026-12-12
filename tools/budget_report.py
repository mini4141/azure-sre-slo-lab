"""Error budget report from Prometheus, using the indicator queries in slo/slos.yaml.

  python -m tools.budget_report --lookback 10m [--json]
The 30 day budget share is burn rate x lookback / 30 days, the standard way to read a short window.
"""
import argparse
import json
import os
import urllib.parse
import urllib.request

import yaml

from slo.generator import error_budget, window_seconds


def query(prom: str, expr: str) -> float:
    url = f"{prom}/api/v1/query?" + urllib.parse.urlencode({"query": expr})
    with urllib.request.urlopen(url, timeout=10) as resp:
        result = json.load(resp)["data"]["result"]
    return float(result[0]["value"][1]) if result else 0.0


def report(prom: str, spec: dict, lookback: str) -> list[dict]:
    seconds = window_seconds(lookback)
    rows = []
    for slo in spec["slos"]:
        total = query(prom, slo["total"].replace("{w}", lookback)) * seconds
        bad = query(prom, slo["bad"].replace("{w}", lookback)) * seconds
        budget = error_budget(slo["objective"])
        ratio = bad / total if total else 0.0
        burn = ratio / budget
        rows.append({"slo": slo["name"], "objective": slo["objective"], "lookback": lookback,
                     "requests": round(total), "bad_requests": round(bad), "error_ratio": round(ratio, 4),
                     "burn_rate": round(burn, 2),
                     "budget_consumed_pct": round(burn * seconds / window_seconds(spec["window"]) * 100, 3),
                     "window": spec["window"]})
    return rows


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--prometheus", default=os.environ.get("PROMETHEUS_URL", "http://prometheus:9090"))
    parser.add_argument("--spec", default=os.environ.get("SLO_SPEC", "slo/slos.yaml"))
    parser.add_argument("--lookback", default="10m")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    with open(args.spec, encoding="utf-8") as f:
        spec = yaml.safe_load(f)
    rows = report(args.prometheus, spec, args.lookback)
    if args.json:
        print(json.dumps(rows))
        return
    print(f"Error budget report, last {args.lookback} (SLO window {spec['window']})")
    print(f"{'slo':14}{'objective':>10}{'requests':>10}{'bad':>8}{'error ratio':>13}{'burn rate':>11}{'30d budget used':>17}")
    for r in rows:
        print(f"{r['slo']:14}{r['objective']:>9}%{r['requests']:>10}{r['bad_requests']:>8}{r['error_ratio']:>13.4f}"
              f"{r['burn_rate']:>10}x{r['budget_consumed_pct']:>16}%")


if __name__ == "__main__":
    main()
