# Proof index

Every artifact is captured by `scripts/capture-proof.sh` (and the test and CI scripts) from the running system. Subscription ids, keys and IPs are redacted in cloud output. Phase 2 and 3 entries are added after the cloud run.

## Phase 1: local (Docker Compose, plus kind and Jenkins)

| Artifact | What it proves |
|---|---|
| `phase1-local/screenshots/01-slo.png` | Grafana SLO dashboard while the page alert fires: burn rate 34.7x on the 5m window, 1 firing alert, the error ratio crossing the 7.2 percent threshold |
| `phase1-local/screenshots/02-grafana.png` | The same dashboard after the fault is reverted: error ratio falls back, 503s stop, Loki shows the request logs |
| `phase1-local/screenshots/03-ci.png` | GitHub Actions run list for `main`, green |
| `phase1-local/screenshots/04-jenkins.png`, `04b-jenkins-pipeline.png` | The Jenkins `payments-ci` pipeline: build, unit tests, rule tests, run 1 successful |
| `phase1-local/screenshots/05-alertmanager-firing.png`, `06-prometheus-alerts.png` | The burn-rate alert firing in Alertmanager and in Prometheus |
| `phase1-local/screenshots/07-alertmanager-resolved.png` | Alertmanager after recovery |
| `phase1-local/logs/payment-flow.txt` | One payment through the API: PostgreSQL row (status `checked` by the worker), Redis key with TTL, RabbitMQ queues |
| `phase1-local/logs/observability-flow.txt` | Worker and function-handler log lines, a trace as the collector received it, request logs read back from Loki |
| `phase1-local/logs/function-invoke.txt` | The Azure Function handler (local runner) consuming async checks |
| `phase1-local/logs/promtool-test.txt` | `promtool check rules` and `promtool test rules` for the generated burn-rate alerts |
| `phase1-local/logs/tests-python.txt` | pytest unit tests and the Testcontainers integration test (PostgreSQL, Redis, RabbitMQ) |
| `phase1-local/logs/helm-lint.txt` | `helm lint` and `helm template` for both value sets |
| `phase1-local/logs/kind-helm.txt` | The chart installed on a kind cluster: pods running, traffic, metrics in Prometheus, budget report |
| `phase1-local/logs/bicep-build.txt` | The Bicep template compiles |
| `phase1-local/logs/jenkins-run.txt` | Console of the Jenkins pipeline run |
| `phase1-local/logs/drill-transcript.txt`, `webhook-alerts.json` | The chaos drill: fault on, alert received by the webhook, fault off, alert resolved |
| `phase1-local/logs/budget-report.txt` | Error budget report from `tools/budget_report.py` |
| `phase1-local/logs/postmortem.md` | Postmortem generated from the drill facts and the template |
| `phase1-local/logs/drill/` | Raw drill files (facts, budget JSON, load generator result) |
| `phase1-local/tests/` | JUnit XML and plain logs for every test layer |
