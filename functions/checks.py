"""The async payment check. One handler, two hosts: Azure Functions (function_app.py, Service Bus trigger)
and local_runner.py (RabbitMQ consumer in a container)."""
import json
import logging

log = logging.getLogger("checks")
REVIEW_ABOVE = 10000  # amounts above this need a manual review


def handle(body: str) -> dict:
    message = json.loads(body)
    result = {
        "payment_id": message["payment_id"],
        "verdict": "review" if float(message["amount"]) > REVIEW_ABOVE else "ok",
    }
    log.info("check handled %s", json.dumps(result))
    return result
