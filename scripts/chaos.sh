#!/usr/bin/env bash
# Incident drill: steady traffic, inject 30 percent errors, wait for the burn-rate page to reach the webhook,
# revert the fault, wait for the alert to resolve, then write the error budget report and the postmortem.
#   scripts/chaos.sh [local|cloud]      env: ERROR_RATE=0.3  BASELINE=60  OUT=<dir for the drill files>
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
MODE="${1:-local}"
ERROR_RATE="${ERROR_RATE:-0.3}"
BASELINE="${BASELINE:-60}"
OUT="${OUT:-.local/drill}"
mkdir -p "$OUT"

if [ "$MODE" = cloud ]; then
  export KUBECONFIG="$(winpath "$ROOT/.local/kubeconfig")"
  run() { kubectl -n payments exec -i deploy/payments -- "$@"; }
  runw() { kubectl -n payments exec -i deploy/webhook -- "$@"; }
else
  run() { docker compose exec -T payments "$@"; }
  runw() { docker compose exec -T webhook "$@"; }
fi
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
alerts() { run python -c "import urllib.request as u; print(u.urlopen('http://webhook:8099/alerts').read().decode())"; }
# first received_at of an alert with the given status ("" when none yet)
first_alert() { alerts | python -c "
import json, sys
rows = [a for a in json.load(sys.stdin) if a['alertname'] == 'SLOBurnRatePage' and a['status'] == '$1' and a['received_at'] >= '$2']
print(rows[0]['received_at'] if rows else '')"; }
wait_alert() { # status, since, timeout seconds
  local t=0 at
  while [ $t -lt "$3" ]; do at="$(first_alert "$1" "$2")"; [ -n "$at" ] && { echo "$at"; return 0; }; sleep 5; t=$((t + 5)); done
  return 1
}

# a page that is still firing from an earlier run would never produce a new notification: start from quiet
firing_count() { run python -c "import json, urllib.parse as p, urllib.request as u; print(len(json.load(u.urlopen('http://prometheus:9090/api/v1/query?' + p.urlencode({'query': 'ALERTS{alertname=\"SLOBurnRatePage\",alertstate=\"firing\"}'})))['data']['result']))"; }
run python -m tools.fault 0 >/dev/null
for _ in $(seq 1 60); do [ "$(firing_count)" = 0 ] && break; log "an alert from an earlier run is still firing, waiting"; sleep 10; done
[ "$(firing_count)" = 0 ] || { echo "an alert is still firing: revert the fault (python -m tools.fault 0) and wait for it to resolve" >&2; exit 1; }
log "drill ($MODE): fault is off, resetting"
run python -m tools.fault 0 >/dev/null
run sh -c 'rm -f /tmp/loadgen.stop; nohup python -m tools.loadgen --rps 10 --duration 1500 > /tmp/loadgen.out 2>&1 &'
log "baseline traffic for ${BASELINE}s"
sleep "$BASELINE"

FAULT_START="$(now)"
log "injecting $ERROR_RATE errors at $FAULT_START"
run python -m tools.fault "$ERROR_RATE" | tee "$OUT/fault-on.txt"
ALERT_FIRED="$(wait_alert firing "$FAULT_START" 600)" || { log "no page within 10 minutes"; run touch /tmp/loadgen.stop; exit 1; }
log "page received by the webhook at $ALERT_FIRED"
[ -n "${ON_FIRING:-}" ] && eval "$ON_FIRING"   # capture-proof.sh takes screenshots while the alert is firing
sleep 20     # a little longer under fault so the dashboard and the budget report show it

FAULT_END="$(now)"
log "reverting the fault at $FAULT_END (runbooks/high-burn-rate.md, step 3)"
run python -m tools.fault 0 | tee "$OUT/fault-off.txt"
run python -m tools.budget_report --lookback "$(( ($(date -u +%s) - $(date -u -d "$FAULT_START" +%s)) / 60 + 1 ))m" --json > "$OUT/budget.json"
run python -m tools.budget_report --lookback "$(( ($(date -u +%s) - $(date -u -d "$FAULT_START" +%s)) / 60 + 1 ))m" | tee "$OUT/budget-report.txt"

ALERT_RESOLVED=""
if [ "${WAIT_RESOLVE:-1}" = 1 ]; then
  log "waiting for the alert to resolve"
  ALERT_RESOLVED="$(wait_alert resolved "$FAULT_START" 900)" || log "alert did not resolve in 15 minutes"
  log "resolved at ${ALERT_RESOLVED:-never}"
fi
run touch /tmp/loadgen.stop
sleep 3; run cat /tmp/loadgen.out | tee "$OUT/loadgen.txt"
alerts | python -m json.tool > "$OUT/webhook-alerts.json"

cat > "$OUT/facts.json" <<JSON
{"environment": "$MODE", "error_rate": "$ERROR_RATE", "fault_start": "$FAULT_START", "alert_fired": "$ALERT_FIRED",
 "fault_end": "$FAULT_END", "alert_resolved": "${ALERT_RESOLVED:-}"}
JSON
# the postmortem is rendered inside the container: the template and tools.postmortem live in the image
render='import json, sys; from tools.postmortem import render; print(render(open("runbooks/postmortem-template.md", encoding="utf-8").read(), json.loads(sys.argv[1]), json.loads(sys.argv[2])))'
run python -c "$render" "$(cat "$OUT/facts.json")" "$(cat "$OUT/budget.json")" > "$OUT/postmortem.md"
log "drill finished: $OUT/postmortem.md"
