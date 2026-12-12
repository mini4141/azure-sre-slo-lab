#!/usr/bin/env bash
# Generate the Prometheus rules from slo/slos.yaml and copy the observability configs into the Helm chart.
#   scripts/gen-slo.sh           write both
#   scripts/gen-slo.sh --check   fail when the committed files are stale (test-all.sh runs this)
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
mkdir -p .local
RULES=observability/rules/slo-rules.yml
[ "${1:-}" = "--check" ] && RULES=.local/slo-rules.check.yml
docker run --rm -v "$(winpath "$ROOT"):/w" -w /w -e PYTHONPATH=/w python:3.12.8-slim \
  sh -c "pip install -q --root-user-action=ignore pyyaml==6.0.2 && python -m slo.generator slo/slos.yaml $RULES"

# chart/files mirrors the canonical files so the Helm chart and Compose run identical configs
declare -A MAP=(
  [observability/prometheus.yml]=prometheus.yml
  [observability/alertmanager.yml]=alertmanager.yml
  [observability/otel-collector.yaml]=otel-collector.yaml
  [observability/loki.yaml]=loki.yaml
  [observability/grafana/datasources.yml]=datasources.yml
  [observability/grafana/dashboards.yml]=dashboards.yml
  [observability/grafana/slo-dashboard.json]=slo-dashboard.json
  [$RULES]=slo-rules.yml
)
rc=0
for src in "${!MAP[@]}"; do
  dst="charts/payments/files/${MAP[$src]}"
  if [ "${1:-}" = "--check" ]; then
    diff -q "$src" "$dst" >/dev/null 2>&1 || { echo "stale: $dst (run scripts/gen-slo.sh)"; rc=1; }
  else
    cp "$src" "$dst"
  fi
done
if [ "${1:-}" = "--check" ]; then
  diff -q observability/rules/slo-rules.yml "$RULES" >/dev/null || { echo "stale: observability/rules/slo-rules.yml"; rc=1; }
fi
exit $rc
