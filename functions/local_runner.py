"""Local stand-in for the Azure Function host: feeds RabbitMQ `checks-async` messages to the same handler."""
import logging
import os
import sys
import time

import pika

from checks import handle

logging.basicConfig(level=logging.INFO, stream=sys.stdout, format='{"level":"%(levelname)s","logger":"%(name)s","msg":"%(message)s"}')


def main() -> None:
    url = os.environ.get("RABBITMQ_URL", "amqp://guest:guest@rabbitmq:5672/%2F")
    queue = os.environ.get("ASYNC_QUEUE", "checks-async")
    while True:
        try:
            channel = pika.BlockingConnection(pika.URLParameters(url)).channel()
            channel.queue_declare(queue=queue, durable=True)
            for method, _props, body in channel.consume(queue):
                handle(body.decode())
                channel.basic_ack(method.delivery_tag)
        except pika.exceptions.AMQPError:
            time.sleep(3)


if __name__ == "__main__":
    main()
