"""FastAPI payments service. Every collaborator is injected so unit tests run without containers."""
import logging
import random
import time
from dataclasses import dataclass
from decimal import Decimal

from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.responses import JSONResponse
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest
from pydantic import BaseModel, Field

from app import telemetry
from app.config import Settings

log = logging.getLogger("payments")


class PaymentIn(BaseModel):
    amount: Decimal = Field(gt=0, max_digits=12, decimal_places=2)
    currency: str = Field(min_length=3, max_length=3)


class FaultIn(BaseModel):
    error_rate: float = Field(ge=0, le=1)


@dataclass
class Fault:
    error_rate: float = 0.0

    def trips(self) -> bool:
        return self.error_rate > 0 and random.random() < self.error_rate


@dataclass
class Deps:
    repo: object
    cache: object
    publisher: object
    fault: Fault


def build_deps(settings: Settings) -> Deps:
    from app.stores import CheckPublisher, PaymentCache, PaymentRepo
    return Deps(
        repo=PaymentRepo(settings.database_url),
        cache=PaymentCache(settings.redis_url),
        publisher=CheckPublisher(settings.rabbitmq_url, settings.checks_queue, settings.async_queue,
                                 settings.servicebus_connection),
        fault=Fault(settings.fault_error_rate),
    )


def create_app(deps: Deps | None = None, settings: Settings | None = None) -> FastAPI:
    settings = settings or Settings.from_env()
    tel = telemetry.setup(settings.service_name, settings.otlp_endpoint)
    app = FastAPI(title="payments")
    app.state.deps = deps

    def get_deps() -> Deps:
        if app.state.deps is None:  # real collaborators are built on first use, not at import
            app.state.deps = build_deps(settings)
        return app.state.deps

    @app.middleware("http")
    async def observe(request: Request, call_next):
        if not request.url.path.startswith("/payments"):
            return await call_next(request)
        start = time.perf_counter()
        with tel.tracer.start_as_current_span(f"{request.method} {request.url.path.split('/')[1]}") as span:
            try:
                response = await call_next(request)
            except Exception:
                log.exception("unhandled error")
                response = JSONResponse({"detail": "internal error"}, status_code=500)
            route = getattr(request.scope.get("route"), "path", request.url.path)
            elapsed = time.perf_counter() - start
            attrs = {"method": request.method, "route": route, "code": str(response.status_code)}
            tel.requests.add(1, attrs)
            tel.duration.record(elapsed, {"method": request.method, "route": route})
            span.set_attribute("http.route", route)
            span.set_attribute("http.status_code", response.status_code)
            log.info("request", extra={**attrs, "duration_ms": round(elapsed * 1000, 1)})
        return response

    @app.get("/healthz")
    def healthz():
        d = get_deps()
        try:
            d.repo.ping()
            d.cache.ping()
        except Exception as exc:
            raise HTTPException(503, f"dependency down: {exc}") from exc
        return {"status": "ok"}

    @app.get("/metrics")
    def metrics():
        return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)

    @app.post("/payments", status_code=201)
    def create_payment(body: PaymentIn):
        d = get_deps()
        if d.fault.trips():
            raise HTTPException(503, "injected fault")
        with tel.tracer.start_as_current_span("db.insert_payment"):
            payment = d.repo.insert(str(body.amount), body.currency.upper())
        with tel.tracer.start_as_current_span("cache.set"):
            d.cache.put(payment)
        with tel.tracer.start_as_current_span("queue.publish_check"):
            d.publisher.publish({"payment_id": payment["id"], "amount": payment["amount"], "currency": payment["currency"]})
        tel.created.add(1)
        return payment

    @app.get("/payments/{payment_id}")
    def get_payment(payment_id: str):
        d = get_deps()
        if d.fault.trips():
            raise HTTPException(503, "injected fault")
        with tel.tracer.start_as_current_span("cache.get"):
            payment = d.cache.get(payment_id)
        if payment is None:
            with tel.tracer.start_as_current_span("db.get_payment"):
                payment = d.repo.get(payment_id)
            if payment is None:
                raise HTTPException(404, "payment not found")
            d.cache.put(payment)
        return payment

    if settings.admin_enabled:
        @app.put("/admin/fault")
        def set_fault(body: FaultIn):
            get_deps().fault.error_rate = body.error_rate
            log.warning("fault injection changed", extra={"error_rate": body.error_rate})
            return {"error_rate": body.error_rate}

        @app.get("/admin/fault")
        def read_fault():
            return {"error_rate": get_deps().fault.error_rate}

    return app


app = create_app()
