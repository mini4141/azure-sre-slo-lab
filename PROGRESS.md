# Progress

> Cloud window started 2026-12-12T13:55:21Z (first Azure resource); hard limit 2 h. Destroyed and verified 2026-12-12T15:07Z (about 70 min).

## Baseline (before the project was built, 2026-12-12)

- Free space on C: 35.99 GiB (`df`, 37,735,112 KB); Docker WSL disk `docker_data.vhdx` 12.97 GiB (13,922,992,128 bytes)
- `docker system df`: 3 images (2.842 GB), 3 containers, 10 volumes, build cache 0
- Containers: roblox-trend-analytics-postgres-1, casebook-embeddings, casebook-vector-db
- Networks: bridge, casebook_default, host, kind, none, roblox-trend-analytics_default
- kind clusters: none. `~/.azure` 9.1 MB (no Bicep CLI). Helm repos already present: traefik, cnpg, strimzi, metrics-server, kedacore, prometheus-community, grafana, argo, open-telemetry (none added by this project)
- Toolchain on the PC: Terraform 1.17.2, Helm 4.3.2, kind 0.33.0, kubectl 1.36.1, Azure CLI, Docker 29.10.1. Python 3.12 is not installed, so Python runs in containers.

## Coverage matrix (SPECS section 2)

- [x] Terraform for Azure infrastructure: `infra/`, `phase2-cloud/resources.txt`
- [x] Infrastructure templates (Bicep): `infra/bicep/async.bicep`, `logs/bicep-deploy.txt`
- [x] AKS and Kubernetes, Helm: `charts/`, `logs/helm-lint.txt`
- [x] SLOs and error budgets: `slo/`, `screenshots/01-slo.png`
- [x] Burn-rate alerting: `observability/rules`, `logs/promtool-test.txt`
- [x] Prometheus, Grafana, OpenTelemetry: `observability/`, `screenshots/02-grafana.png`
- [x] Incident response drill, runbooks, postmortem: `runbooks/`, `scripts/chaos.sh`, `logs/postmortem.md`
- [x] CI/CD with GitHub Actions and Jenkins: `.github/workflows`, `ci/Jenkinsfile`, `screenshots/03-ci.png`
- [x] Serverless pieces (Azure Functions): `functions/`, `logs/function-invoke.txt`
- [x] PostgreSQL, Redis, RabbitMQ operations: `service/`, `charts/`, `logs/tests-python.txt`
- [x] Python automation: `tools/`, `logs/budget-report.txt`
- [x] Identity, RBAC and tagging basics: `infra/identity.tf`, `phase2-cloud/resources.txt`

## Phase 0: scaffold

- [x] Layout, README, PROGRESS, DECISIONS, `.gitignore`, `.gitattributes`, `.env.example`, CI workflow

## Phase 1: local (SPECS section 9)

- [x] `tests/`: pytest, promtool, integration reports
- [x] `logs/`: webhook alert, budget report, postmortem, Jenkins run
- [x] `screenshots/01-slo.png`, `02-grafana.png`, `03-ci.png`
- [x] `scripts/test-all.sh` green, CI green on `main`, `proof/README.md` complete

## Phase 2: cloud (SPECS section 10)

- [x] `screenshots/01-cloud-slo.png`, `02-cloud-alert.png`
- [x] `logs/cloud-drill.txt`, `resources.txt`

## Phase 3: destroy (SPECS section 11)

- [x] `scripts/destroy.sh` and `scripts/verify-destroyed.sh` exit 0; output in `proof/phase3-destroy/`

## Phase 4: write-up

- [x] `docs/PORTFOLIO.md`, `README.md`
- [x] disk check (free 41.45 GiB vs baseline 35.99 GiB after compaction), everything pushed
