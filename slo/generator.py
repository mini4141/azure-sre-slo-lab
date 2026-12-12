"""Generate Prometheus recording and multi-window burn-rate alert rules from slo/slos.yaml."""
import argparse
import sys

import yaml

HEADER = "# Generated from slo/slos.yaml by slo/generator.py. Do not edit by hand.\n"


def error_budget(objective: float) -> float:
    """Allowed error ratio, e.g. 99.5 -> 0.005."""
    return round((100.0 - objective) / 100.0, 10)


def window_seconds(window: str) -> int:
    units = {"m": 60, "h": 3600, "d": 86400}
    return int(window[:-1]) * units[window[-1]]


def recording_rules(slo: dict, windows: list[str]) -> list[dict]:
    rules = []
    for w in windows:
        total = slo["total"].replace("{w}", w)
        bad = slo["bad"].replace("{w}", w)
        rules.append({
            "record": f"slo:sli_error:ratio_rate{w}",
            "expr": f"(({bad}) or vector(0)) / ({total})",
            "labels": {"slo": slo["name"]},
        })
    return rules


def burn_alerts(slo: dict, policies: list[dict]) -> list[dict]:
    budget = error_budget(slo["objective"])
    alerts = []
    for p in policies:
        threshold = round(p["burn_rate"] * budget, 10)
        short = f'slo:sli_error:ratio_rate{p["short"]}{{slo="{slo["name"]}"}}'
        long_ = f'slo:sli_error:ratio_rate{p["long"]}{{slo="{slo["name"]}"}}'
        alerts.append({
            "alert": f'SLOBurnRate{p["severity"].capitalize()}',
            "expr": f"{short} > {threshold} and {long_} > {threshold}",
            "for": p["for"],
            "labels": {"severity": p["severity"]},
            "annotations": {
                "summary": f'{slo["name"]} SLO is burning its error budget at {p["burn_rate"]}x or more '
                           f'({p["short"]} and {p["long"]} windows)',
                "runbook": "runbooks/high-burn-rate.md",
            },
        })
    return alerts


def generate(spec: dict) -> dict:
    windows = spec["rule_windows"]
    window = window_seconds(spec["window"])
    groups = []
    for slo in spec["slos"]:
        budget = error_budget(slo["objective"])
        rules = recording_rules(slo, windows)
        rules.append({
            "record": "slo:burn_rate:ratio_rate5m",
            "expr": f'slo:sli_error:ratio_rate5m{{slo="{slo["name"]}"}} / {budget}',
            "labels": {"slo": slo["name"]},
        })
        rules.append({
            "record": "slo:budget_consumed:ratio_1h",
            "expr": f'slo:sli_error:ratio_rate1h{{slo="{slo["name"]}"}} / {budget} * 3600 / {window}',
            "labels": {"slo": slo["name"]},
        })
        groups.append({"name": f'slo-{slo["name"]}-recording', "rules": rules})
        # alert rules are separate groups so the alerts of one SLO never block another
        alert_group = {"name": f'slo-{slo["name"]}-alerts', "rules": []}
        for alert in burn_alerts(slo, spec["burn_alerts"]):
            alert["labels"]["slo"] = slo["name"]
            alert_group["rules"].append(alert)
        groups.append(alert_group)
    return {"groups": groups}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("spec")
    parser.add_argument("output")
    args = parser.parse_args(argv)
    with open(args.spec, encoding="utf-8") as f:
        spec = yaml.safe_load(f)
    with open(args.output, "w", encoding="utf-8", newline="\n") as f:
        f.write(HEADER)
        yaml.safe_dump(generate(spec), f, sort_keys=False, width=1000)
    return 0


if __name__ == "__main__":
    sys.exit(main())
