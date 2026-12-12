"""F2: the SLO generator turns slos.yaml into recording rules and multi-window burn-rate alerts."""
import yaml

from functions.checks import handle
from slo.generator import error_budget, generate, window_seconds


def spec():
    with open("slo/slos.yaml", encoding="utf-8") as f:
        return yaml.safe_load(f)


def test_error_budget_and_windows():
    assert error_budget(99.5) == 0.005
    assert window_seconds("30d") == 2592000


def test_generator_emits_burn_rate_alerts_with_the_right_threshold():
    rules = {r.get("alert") or r["record"]: r for g in generate(spec())["groups"] for r in g["rules"]}
    page = [r for g in generate(spec())["groups"] for r in g["rules"] if r.get("alert") == "SLOBurnRatePage"]
    assert len(page) == 2  # one per SLO
    availability = next(r for r in page if r["labels"]["slo"] == "availability")
    assert "ratio_rate5m" in availability["expr"] and "ratio_rate1h" in availability["expr"]
    assert "> 0.072" in availability["expr"]  # 14.4 x 0.5 percent
    assert "slo:sli_error:ratio_rate5m" in rules


def test_async_check_handler_flags_large_amounts():
    assert handle('{"payment_id": "p1", "amount": "20.00"}')["verdict"] == "ok"
    assert handle('{"payment_id": "p2", "amount": "50000.00"}')["verdict"] == "review"
