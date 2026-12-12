"""Follow one payment through the system and print what each store holds (run inside the service container).

  python -m tools.flow_check
"""
import json
import os
import time

import pika
import psycopg
import redis

from tools.loadgen import call


def main() -> None:
    base = os.environ.get("SERVICE_URL", "http://localhost:8000")
    code, payment = call("POST", f"{base}/payments", {"amount": "42.00", "currency": "EUR"})
    print(f"POST /payments -> {code}\n{json.dumps(payment, indent=2)}")
    code, again = call("GET", f"{base}/payments/{payment['id']}")
    print(f"GET /payments/{{id}} -> {code} (served from the Redis cache)")
    time.sleep(2)
    with psycopg.connect(os.environ["DATABASE_URL"]) as conn:
        row = conn.execute("select id, amount, currency, status from payment where id = %s", (payment["id"],)).fetchone()
    print(f"PostgreSQL row: {row}  (status 'checked' = the worker consumed the RabbitMQ message)")
    cache = redis.Redis.from_url(os.environ["REDIS_URL"], decode_responses=True)
    print(f"Redis key payment:{payment['id']} ttl={cache.ttl('payment:' + payment['id'])}s")
    channel = pika.BlockingConnection(pika.URLParameters(os.environ["RABBITMQ_URL"])).channel()
    for queue in (os.environ.get("CHECKS_QUEUE", "checks"), os.environ.get("ASYNC_QUEUE", "checks-async")):
        depth = channel.queue_declare(queue=queue, durable=True, passive=True).method.message_count
        print(f"RabbitMQ queue {queue}: {depth} waiting")
    print("trace_id of the POST: see the collector log and Loki lines for", payment["id"])


if __name__ == "__main__":
    main()
