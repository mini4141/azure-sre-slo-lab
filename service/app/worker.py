"""RabbitMQ consumer: marks a payment as checked when its async check message arrives."""
import json
import logging
import time

import pika

from app import telemetry
from app.config import Settings
from app.stores import PaymentRepo

log = logging.getLogger("worker")


def handle(repo, body: bytes, tel) -> None:
    message = json.loads(body)
    repo.mark_checked(message["payment_id"])
    tel.checks_processed.add(1)
    log.info("check processed", extra={"payment_id": message["payment_id"]})


def main() -> None:
    settings = Settings.from_env("payments-worker")
    tel = telemetry.setup(settings.service_name, settings.otlp_endpoint)
    repo = PaymentRepo(settings.database_url)
    while True:
        try:
            connection = pika.BlockingConnection(pika.URLParameters(settings.rabbitmq_url))
            channel = connection.channel()
            channel.queue_declare(queue=settings.checks_queue, durable=True)
            channel.basic_qos(prefetch_count=10)
            for method, _props, body in channel.consume(settings.checks_queue):
                handle(repo, body, tel)
                channel.basic_ack(method.delivery_tag)
        except pika.exceptions.AMQPError:
            log.warning("rabbitmq connection lost, retrying")
            time.sleep(3)


if __name__ == "__main__":
    main()
