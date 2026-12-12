#!/usr/bin/env bash
# Start Jenkins in a container, let it run the payments-ci pipeline (ci/Jenkinsfile) once and save the result.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
P=proof/phase1-local
mkdir -p "$P/logs" "$P/screenshots"
docker compose --profile ci up -d --build jenkins
wait_http http://localhost:8081/login 300
log "waiting for the pipeline run"
for _ in $(seq 1 180); do
  state="$(curl -sf http://localhost:8081/job/payments-ci/lastBuild/api/json 2>/dev/null | python -c "import json,sys; d=json.load(sys.stdin); print('building' if d['building'] else d['result'])" 2>/dev/null || echo waiting)"
  [ "$state" != building ] && [ "$state" != waiting ] && break
  sleep 5
done
curl -sf http://localhost:8081/job/payments-ci/lastBuild/consoleText > "$P/logs/jenkins-run.txt"
tail -5 "$P/logs/jenkins-run.txt"
[ "$state" = SUCCESS ] || { echo "Jenkins build result: $state" >&2; exit 1; }
bash scripts/playwright.sh slo_default "$ROOT/$P/screenshots" \
  '[{"url":"http://jenkins:8080/job/payments-ci/1/console","out":"04-jenkins.png","wait":3000},{"url":"http://jenkins:8080/job/payments-ci/","out":"04b-jenkins-pipeline.png","wait":3000}]'
