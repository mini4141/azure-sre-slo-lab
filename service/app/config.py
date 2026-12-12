"""Settings read from environment variables (see .env.example)."""
import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    service_name: str
    database_url: str
    redis_url: str
    rabbitmq_url: str
    checks_queue: str
    async_queue: str
    servicebus_connection: str
    otlp_endpoint: str
    fault_error_rate: float
    admin_enabled: bool

    @classmethod
    def from_env(cls, service_name: str = "payments") -> "Settings":
        env = os.environ.get
        return cls(
            service_name=env("OTEL_SERVICE_NAME", service_name),
            database_url=env("DATABASE_URL", "postgresql://payments:payments@postgres:5432/payments"),
            redis_url=env("REDIS_URL", "redis://redis:6379/0"),
            rabbitmq_url=env("RABBITMQ_URL", "amqp://guest:guest@rabbitmq:5672/%2F"),
            checks_queue=env("CHECKS_QUEUE", "checks"),
            async_queue=env("ASYNC_QUEUE", "checks-async"),
            servicebus_connection=env("SERVICEBUS_CONNECTION", ""),
            otlp_endpoint=env("OTEL_EXPORTER_OTLP_ENDPOINT", ""),
            fault_error_rate=float(env("FAULT_ERROR_RATE", "0")),
            admin_enabled=env("ADMIN_ENABLED", "true").lower() == "true",
        )
