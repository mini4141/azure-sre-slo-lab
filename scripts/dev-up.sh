#!/usr/bin/env bash
# Start the whole stack (service, worker, function runner, PostgreSQL, Redis, RabbitMQ, OTel collector,
# Prometheus, Alertmanager, Grafana, Loki, webhook) and load demo data.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
docker compose up -d --build --wait payments worker checks-function webhook prometheus alertmanager grafana loki otel-collector
bash scripts/seed.sh
echo "service $SERVICE_URL  grafana http://localhost:3000/d/payments-slo  prometheus http://localhost:9090  alertmanager http://localhost:9093"
