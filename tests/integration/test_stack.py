"""Integration: the real service against PostgreSQL, Redis and RabbitMQ started by Testcontainers."""
import json

import pika
import psycopg
import pytest
import redis
from fastapi.testclient import TestClient
from testcontainers.postgres import PostgresContainer
from testcontainers.rabbitmq import RabbitMqContainer
from testcontainers.redis import RedisContainer

from app.config import Settings
from app.main import build_deps, create_app

pytestmark = pytest.mark.integration


@pytest.fixture(scope="module")
def stack():
    with PostgresContainer("postgres:16.6-alpine", username="payments", password="payments", dbname="payments") as pg, \
         RedisContainer("redis:7.4.1-alpine") as rd, RabbitMqContainer("rabbitmq:3.13.7-management-alpine") as mq:
        yield {
            "pg": f"postgresql://payments:payments@{pg.get_container_host_ip()}:{pg.get_exposed_port(5432)}/payments",
            "redis": f"redis://{rd.get_container_host_ip()}:{rd.get_exposed_port(6379)}/0",
            "mq": f"amqp://guest:guest@{mq.get_container_host_ip()}:{mq.get_exposed_port(5672)}/%2F",
        }


def test_payment_flows_through_postgres_redis_and_rabbitmq(stack, monkeypatch):
    monkeypatch.setenv("DATABASE_URL", stack["pg"])
    monkeypatch.setenv("REDIS_URL", stack["redis"])
    monkeypatch.setenv("RABBITMQ_URL", stack["mq"])
    settings = Settings.from_env()
    client = TestClient(create_app(build_deps(settings), settings))

    payment = client.post("/payments", json={"amount": "42.00", "currency": "EUR"}).json()

    with psycopg.connect(stack["pg"]) as conn:  # row in PostgreSQL
        assert conn.execute("select status from payment where id = %s", (payment["id"],)).fetchone() == ("created",)
    cached = redis.Redis.from_url(stack["redis"], decode_responses=True)  # key in Redis with a TTL
    assert json.loads(cached.get(f"payment:{payment['id']}"))["amount"] == "42.00"
    assert 0 < cached.ttl(f"payment:{payment['id']}") <= 60
    channel = pika.BlockingConnection(pika.URLParameters(stack["mq"])).channel()  # message on both queues
    for queue in ("checks", "checks-async"):
        _method, _props, body = channel.basic_get(queue, auto_ack=True)
        assert json.loads(body)["payment_id"] == payment["id"]
    assert client.get("/healthz").json() == {"status": "ok"}
