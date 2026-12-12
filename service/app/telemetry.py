"""OpenTelemetry setup: metrics and logs go to the collector over OTLP/HTTP, spans too.

Created once per process. With no endpoint (unit tests) the instruments still work and are only
readable through /metrics.
"""
import json
import logging
import sys
import time
from dataclasses import dataclass

from opentelemetry import trace
from opentelemetry.exporter.prometheus import PrometheusMetricReader
from opentelemetry.sdk._logs import LoggerProvider, LoggingHandler
from opentelemetry.sdk._logs.export import BatchLogRecordProcessor
from opentelemetry.sdk.metrics import MeterProvider
from opentelemetry.sdk.metrics.export import PeriodicExportingMetricReader
from opentelemetry.sdk.metrics.view import ExplicitBucketHistogramAggregation, View
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor

# 0.3 s is the latency SLO threshold, so it must be a bucket boundary.
LATENCY_BUCKETS = [0.005, 0.01, 0.025, 0.05, 0.1, 0.2, 0.3, 0.5, 1.0, 2.5, 5.0]


_STANDARD = set(logging.makeLogRecord({}).__dict__) | {"message", "asctime", "taskName"}


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        entry = {
            "ts": time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(record.created)) + f".{int(record.msecs):03d}Z",
            "level": record.levelname,
            "logger": record.name,
            "msg": record.getMessage(),
        }
        entry.update({k: v for k, v in record.__dict__.items() if k not in _STANDARD})  # fields passed as extra=
        ctx = trace.get_current_span().get_span_context()
        if ctx.is_valid:
            entry["trace_id"] = format(ctx.trace_id, "032x")
        return json.dumps(entry)


@dataclass
class Telemetry:
    tracer: trace.Tracer
    requests: object
    duration: object
    created: object
    checks_processed: object


_telemetry: Telemetry | None = None


def setup(service_name: str, endpoint: str = "") -> Telemetry:
    global _telemetry
    if _telemetry is not None:
        return _telemetry
    resource = Resource.create({"service.name": service_name})

    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonFormatter())
    root = logging.getLogger()
    root.handlers = [handler]
    root.setLevel(logging.INFO)
    logging.getLogger("pika").setLevel(logging.WARNING)

    readers = [PrometheusMetricReader()]
    tracer_provider = TracerProvider(resource=resource)
    if endpoint:
        from opentelemetry.exporter.otlp.proto.http._log_exporter import OTLPLogExporter
        from opentelemetry.exporter.otlp.proto.http.metric_exporter import OTLPMetricExporter
        from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter

        readers.append(PeriodicExportingMetricReader(OTLPMetricExporter(endpoint=f"{endpoint}/v1/metrics"),
                                                     export_interval_millis=5000))
        tracer_provider.add_span_processor(BatchSpanProcessor(OTLPSpanExporter(endpoint=f"{endpoint}/v1/traces")))
        logger_provider = LoggerProvider(resource=resource)
        logger_provider.add_log_record_processor(BatchLogRecordProcessor(OTLPLogExporter(endpoint=f"{endpoint}/v1/logs")))
        root.addHandler(LoggingHandler(level=logging.INFO, logger_provider=logger_provider))

    meter_provider = MeterProvider(
        resource=resource,
        metric_readers=readers,
        views=[View(instrument_name="http_request_duration",
                    aggregation=ExplicitBucketHistogramAggregation(LATENCY_BUCKETS))],
    )
    meter = meter_provider.get_meter("payments")
    _telemetry = Telemetry(
        tracer=tracer_provider.get_tracer("payments"),
        requests=meter.create_counter("http_requests", unit="1", description="HTTP requests by route and status code"),
        duration=meter.create_histogram("http_request_duration", unit="s", description="HTTP request duration"),
        created=meter.create_counter("payments_created", unit="1", description="Payments created"),
        checks_processed=meter.create_counter("checks_processed", unit="1", description="Async checks processed by the worker"),
    )
    return _telemetry
