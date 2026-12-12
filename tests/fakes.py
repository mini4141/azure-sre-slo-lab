"""In-memory stand-ins for PostgreSQL, Redis and the queue, for fast unit tests."""
import uuid
from datetime import datetime, timezone


class FakeRepo:
    def __init__(self):
        self.rows: dict[str, dict] = {}

    def insert(self, amount, currency):
        pid = str(uuid.uuid4())
        self.rows[pid] = {"id": pid, "amount": amount, "currency": currency, "status": "created",
                          "created_at": datetime.now(timezone.utc).isoformat()}
        return dict(self.rows[pid])

    def get(self, payment_id):
        return self.rows.get(payment_id)

    def mark_checked(self, payment_id):
        self.rows[payment_id]["status"] = "checked"

    def ping(self):
        pass


class FakeCache:
    def __init__(self):
        self.items: dict[str, dict] = {}

    def put(self, payment):
        self.items[payment["id"]] = payment

    def get(self, payment_id):
        return self.items.get(payment_id)

    def ping(self):
        pass


class FakePublisher:
    def __init__(self):
        self.messages: list[dict] = []

    def publish(self, payload):
        self.messages.append(payload)
