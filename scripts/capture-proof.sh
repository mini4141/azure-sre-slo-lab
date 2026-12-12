#!/usr/bin/env bash
# Capture proof from the running system, never by hand.
#   scripts/capture-proof.sh phase1-local   needs the stack (dev-up.sh); runs the chaos drill
#   scripts/capture-proof.sh phase2-cloud   needs deploy.sh to have run; runs the same drill on AKS
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
PHASE="${1:?phase1-local or phase2-cloud}"
P="proof/$PHASE"
mkdir -p "$P/logs" "$P/screenshots" "$P/tests"
PFPIDS=()
cleanup() { for pid in "${PFPIDS[@]:-}"; do [ -n "$pid" ] && kill "$pid" 2>/dev/null || true; done; }
trap cleanup EXIT

if [ "$PHASE" = phase2-cloud ]; then
  MODE=cloud; source scripts/cloud-lib.sh
  export KUBECONFIG="$(winpath "$ROOT/.local/kubeconfig")"
  run() { kubectl -n payments exec -i deploy/payments -- "$@"; }
  for spec in grafana:3000:13000 alertmanager:9093:19093 prometheus:9090:19090; do
    IFS=: read -r svc port local_port <<<"$spec"
    kubectl -n payments port-forward --address 0.0.0.0 "svc/$svc" "$local_port:$port" >/dev/null 2>&1 &
    PFPIDS+=($!)
  done
  sleep 5
  NET=bridge; GRAFANA=http://host.docker.internal:13000; ALERTM=http://host.docker.internal:19093; PROM=http://host.docker.internal:19090
  PREFIX=cloud-
else
  MODE=local
  run() { docker compose exec -T payments "$@"; }
  NET=slo_default; GRAFANA=http://grafana:3000; ALERTM=http://alertmanager:9093; PROM=http://prometheus:9090
  PREFIX=""
fi
DASH="/d/payments-slo/payments-slo?orgId=1&from=now-15m&to=now&kiosk"
shots() { bash scripts/playwright.sh "$NET" "$ROOT/$P/screenshots" "$1"; }

run python -m tools.fault 0 >/dev/null   # a drill that was interrupted earlier must not leave the fault on
echo "== one payment through PostgreSQL, Redis and RabbitMQ"
run python -m tools.flow_check 2>&1 | redact | tee "$P/logs/${PREFIX}payment-flow.txt"

if [ "$MODE" = local ]; then
  set +o pipefail   # head closes the pipe early on purpose
  echo "== worker, function handler, trace and Loki lines"
  { echo "--- worker"; docker compose logs worker --no-log-prefix 2>&1 | grep 'check processed' | tail -3
    echo "--- function handler (the same code Azure Functions runs; RabbitMQ stand-in for Service Bus)"
    docker compose logs checks-function --no-log-prefix 2>&1 | grep 'check handled' | tail -3
    echo "--- one trace as the collector received it (spans of POST /payments)"
    docker compose logs otel-collector --no-log-prefix 2>&1 | grep -B2 -A12 'Name           : POST payments' | head -45
    echo "--- Loki: structured request logs for the service"
    curl -sG localhost:3100/loki/api/v1/query_range --data-urlencode 'query={service_name="payments"} |= "request"' --data-urlencode 'limit=3' |
      python -c "import json,sys; [print(v[1]) for s in json.load(sys.stdin)['data']['result'] for v in s['values'][:3]]"
  } > "$P/logs/observability-flow.txt"
  docker compose logs checks-function --no-log-prefix 2>&1 | grep 'check handled' | tail -8 > "$P/logs/function-invoke.txt"
  cp -f "$P/tests/promtool-test.txt" "$P/logs/promtool-test.txt" 2>/dev/null || true
  cat "$P/tests/pytest-unit.txt" "$P/tests/pytest-integration.txt" > "$P/logs/tests-python.txt" 2>/dev/null || true
  cp -f "$P/tests/helm-lint.txt" "$P/logs/helm-lint.txt" 2>/dev/null || true
  set -o pipefail
  az bicep build --file infra/bicep/async.bicep --stdout >/dev/null 2>"$P/logs/bicep-build.txt" && echo "bicep build: ok" >> "$P/logs/bicep-build.txt"
fi

echo "== incident drill with screenshots while the alert fires"
DRILL="$ROOT/$P/logs/drill"
FIRING_SHOTS="[{\"url\":\"$GRAFANA$DASH\",\"out\":\"${PREFIX}01-slo.png\",\"wait\":8000},{\"url\":\"$ALERTM/#/alerts\",\"out\":\"${PREFIX}05-alertmanager-firing.png\"},{\"url\":\"$PROM/alerts\",\"out\":\"${PREFIX}06-prometheus-alerts.png\"}]"
export ON_FIRING="bash scripts/playwright.sh '$NET' '$ROOT/$P/screenshots' '$FIRING_SHOTS'"   # chaos.sh evals this when the page arrives
OUT="$DRILL" bash scripts/chaos.sh "$MODE" 2>&1 | tee "$P/logs/${PREFIX}drill-transcript.txt"
cp "$DRILL/budget-report.txt" "$P/logs/${PREFIX}budget-report.txt"
cp "$DRILL/postmortem.md" "$P/logs/${PREFIX}postmortem.md"
cp "$DRILL/webhook-alerts.json" "$P/logs/${PREFIX}webhook-alerts.json"
[ "$MODE" = cloud ] && cp "$P/logs/cloud-drill-transcript.txt" "$P/logs/cloud-drill.txt"

echo "== dashboard after recovery"
shots "[{\"url\":\"$GRAFANA$DASH\",\"out\":\"${PREFIX}02-grafana.png\",\"wait\":8000},{\"url\":\"$ALERTM/#/alerts?silenced=false&inhibited=false&active=true\",\"out\":\"${PREFIX}07-alertmanager-resolved.png\"}]"
echo "proof captured in $P"
