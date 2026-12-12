"""F1: a payment is created, cached, queued and shows up in metrics. One happy path per feature."""
import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import Deps, Fault, create_app
from tests.fakes import FakeCache, FakePublisher, FakeRepo


@pytest.fixture
def parts():
    return Deps(repo=FakeRepo(), cache=FakeCache(), publisher=FakePublisher(), fault=Fault())


@pytest.fixture
def client(parts):
    return TestClient(create_app(parts, Settings.from_env()))


def test_create_then_read_payment(client, parts):
    created = client.post("/payments", json={"amount": "12.50", "currency": "eur"})
    assert created.status_code == 201
    payment = created.json()
    assert payment["currency"] == "EUR" and payment["status"] == "created"
    assert parts.cache.get(payment["id"]) is not None
    assert parts.publisher.messages[0]["payment_id"] == payment["id"]
    assert client.get(f"/payments/{payment['id']}").json()["id"] == payment["id"]


def test_requests_and_latency_appear_in_metrics(client):
    client.post("/payments", json={"amount": "3.00", "currency": "USD"})
    text = client.get("/metrics").text
    assert 'http_requests_total{code="201",method="POST",route="/payments"' in text
    assert 'http_request_duration_seconds_bucket{le="0.3"' in text


def test_injected_fault_returns_503_and_is_counted(client, parts):
    assert client.put("/admin/fault", json={"error_rate": 1}).json() == {"error_rate": 1}
    assert client.post("/payments", json={"amount": "1.00", "currency": "USD"}).status_code == 503
    assert 'code="503"' in client.get("/metrics").text
    client.put("/admin/fault", json={"error_rate": 0})
    assert client.post("/payments", json={"amount": "1.00", "currency": "USD"}).status_code == 201
