"""Fill runbooks/postmortem-template.md from the drill facts and the budget report.

  python -m tools.postmortem --facts facts.json --budget budget.json --out postmortem.md
facts.json keys: environment, error_rate, fault_start, alert_fired, fault_end, alert_resolved (UTC ISO times).
"""
import argparse
import json
from datetime import datetime


def minutes_between(start: str, end: str) -> str:
    if not start or not end:
        return "n/a"
    fmt = "%Y-%m-%dT%H:%M:%SZ"
    delta = datetime.strptime(end, fmt) - datetime.strptime(start, fmt)
    return f"{delta.total_seconds() / 60:.1f}"


def render(template: str, facts: dict, budget: list[dict]) -> str:
    values = dict(facts)
    values["time_to_detect_min"] = minutes_between(facts.get("fault_start"), facts.get("alert_fired"))
    values["time_to_recover_min"] = minutes_between(facts.get("fault_end"), facts.get("alert_resolved"))
    values["impact_min"] = minutes_between(facts.get("fault_start"), facts.get("fault_end"))
    values["budget_table"] = "\n".join(
        f"| {r['slo']} | {r['objective']}% | {r['requests']} | {r['bad_requests']} | {r['burn_rate']}x | {r['budget_consumed_pct']}% |"
        for r in budget)
    for key, value in values.items():
        template = template.replace("{{" + key + "}}", str(value))
    return template


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--facts", required=True)
    parser.add_argument("--budget", required=True)
    parser.add_argument("--template", default="runbooks/postmortem-template.md")
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    with open(args.template, encoding="utf-8") as f:
        template = f.read()
    with open(args.facts, encoding="utf-8") as f:
        facts = json.load(f)
    with open(args.budget, encoding="utf-8") as f:
        budget = json.load(f)
    with open(args.out, "w", encoding="utf-8", newline="\n") as f:
        f.write(render(template, facts, budget))


if __name__ == "__main__":
    main()
