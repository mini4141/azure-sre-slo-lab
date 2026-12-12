#!/usr/bin/env bash
# Every local test layer. Exits non-zero on the first failure. Reports land in $TEST_OUT.
#   RUN_DRILL=0 skips the chaos drill (about 9 minutes, needs the stack); CI sets it.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
OUT="${TEST_OUT:-proof/phase1-local/tests}"
mkdir -p "$OUT"
OUTM="$(winpath "$ROOT/$OUT")"

log "1/7 generated files are in sync with slo/slos.yaml"
bash scripts/gen-slo.sh --check 2>&1 | grep -v notice | tee "$OUT/gen-slo-check.txt"

log "2/7 Python unit tests"
docker build -q --target test -t azure-sre-slo-lab-test:dev . >/dev/null
docker run --rm -v "$OUTM:/out" azure-sre-slo-lab-test:dev pytest -m "not integration" -q --junitxml=/out/unit.xml | tee "$OUT/pytest-unit.txt"

log "3/7 Prometheus rules: promtool check and test"
{ bash scripts/promtool.sh check rules observability/rules/slo-rules.yml
  bash scripts/promtool.sh test rules observability/rules/tests/slo-rules.test.yml; } 2>&1 | tee "$OUT/promtool-test.txt"

log "4/7 Integration tests (Testcontainers: PostgreSQL, Redis, RabbitMQ)"
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$OUTM:/out" --add-host host.docker.internal:host-gateway \
  -e TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal -e TESTCONTAINERS_RYUK_DISABLED=true \
  azure-sre-slo-lab-test:dev pytest -m integration -q --junitxml=/out/integration.xml | tee "$OUT/pytest-integration.txt"

log "5/7 Helm lint and template"
{ helm lint charts/payments
  helm template payments charts/payments -n payments >/dev/null && echo "helm template: ok"
  helm template payments charts/payments -n payments --set datastores.enabled=false --set secrets.create=false >/dev/null && echo "helm template (managed datastores): ok"; } 2>&1 | tee "$OUT/helm-lint.txt"

log "6/7 Terraform format"
terraform fmt -check -recursive infra | tee "$OUT/terraform-fmt.txt"; echo "terraform fmt: ok" | tee -a "$OUT/terraform-fmt.txt"

if [ "${RUN_DRILL:-1}" = 1 ]; then
  log "7/7 Chaos drill end to end"
  bash scripts/dev-up.sh
  OUT_DRILL="$OUT/drill"; mkdir -p "$OUT_DRILL"
  OUT="$ROOT/$OUT_DRILL" bash scripts/chaos.sh local
  grep -q 'SLOBurnRatePage' "$OUT_DRILL/webhook-alerts.json" && grep -q '"resolved"' "$OUT_DRILL/webhook-alerts.json"
  test -s "$OUT_DRILL/postmortem.md"
  echo "drill: alert fired, resolved, postmortem written" | tee "$OUT_DRILL/result.txt"
else
  log "7/7 chaos drill skipped (RUN_DRILL=0)"
fi
log "all layers green"
