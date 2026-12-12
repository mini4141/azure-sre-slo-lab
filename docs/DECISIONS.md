# Decisions

One line each: date, decision, reason.

- 2026-12-12 Cloud changed from AWS to Azure before any code was written. The whole week 3 plan moved to Azure; the AWS services in the original spec map to AKS, ACR, PostgreSQL Flexible Server, Azure Cache for Redis, Functions, Service Bus and Bicep.
- 2026-12-12 Python 3.12 is not installed on the PC (3.14 is), so every Python step (service, tests, tools, generator) runs in `python:3.12.8-slim` containers. Nothing is installed on the host; the disk rule stays intact.
- 2026-12-12 Datadog is not used. OpenTelemetry (SDK in the service, collector in front), Prometheus, Alertmanager, Grafana and Loki cover metrics, traces, alerts, dashboards and logs, as the project rules say.
- 2026-12-12 Grafana, Loki, Prometheus, Alertmanager, the collector and RabbitMQ are installed from one own Helm chart (`charts/payments`) with official upstream images, not from the community charts. Reason: Compose and the chart then mount the same config files (`charts/payments/files` mirrors `observability/`, `scripts/gen-slo.sh --check` fails when they drift), and no Bitnami chart or image is involved.
- 2026-12-12 Traces end at the collector's `debug` exporter (sampled), because the stack list has no trace backend. `logs/observability-flow.txt` shows one trace as the collector received it. Logs go collector to Loki over OTLP.
- 2026-12-12 The latency SLO is written as a ratio, "95 percent of requests finish within 0.3 s", which is what "p95 under 300 ms" means and what burn-rate math needs. 0.3 is a histogram bucket boundary (`service/app/telemetry.py`).
- 2026-12-12 Demo timing: scrape and rule evaluation every 5 s, page alert `for: 1m`, ticket alert `for: 5m`. A production setup would use 30 s to 1 m and `for: 2m`. The burn-rate thresholds (14.4x on 5m and 1h, 6x on 30m and 6h) are the standard ones.
- 2026-12-12 "Share of the 30 day budget used" is burn rate x lookback / 30 days. Prometheus keeps one day here, so a real 30 day ratio cannot be queried.
- 2026-12-12 Async path: the service sends each check to RabbitMQ `checks` (consumed by the worker, which marks the payment `checked`) and to a second path. In the cloud that path is Service Bus queue `checks` and the Azure Function; locally it is RabbitMQ `checks-async`, consumed by `functions/local_runner.py` which calls the same `handle` function.
- 2026-12-12 Jenkins runs in a container with the repo mounted read-only at `/repo` and the host Docker socket, the pipeline job is created by an init script. It builds the same image, runs the unit tests and the promtool rule tests, like GitHub Actions. No SCM polling because there is no Git server in the lab.
- 2026-12-12 Testcontainers runs from inside the test container with the Docker socket and `TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal`; Ryuk is disabled because the tests clean up with context managers.
- 2026-12-12 `az bicep build` needed the Bicep CLI, which `az` downloaded into `~/.azure/bin` (about 120 MB). It is removed again in the cleanup because it is not part of the project.
- 2026-12-12 The Jenkins image installs the latest compatible `workflow-aggregator` (Pipeline) plugin: the newest plugins need Jenkins 2.516.3, so the base image is the current LTS (2.541.3).
