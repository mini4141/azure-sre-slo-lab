# azure-sre-slo-lab

An SRE reference setup on Azure: a small Python payments service with SLOs, burn-rate alerts, an incident drill with a postmortem, infrastructure as code (Terraform and Bicep) and CI/CD (GitHub Actions and Jenkins).

[![ci](https://github.com/mini4141/azure-sre-slo-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/mini4141/azure-sre-slo-lab/actions/workflows/ci.yml)

Proof of everything below is in [proof/README.md](proof/README.md). The write-up is [docs/PORTFOLIO.md](docs/PORTFOLIO.md).

## Architecture

```mermaid
flowchart LR
  U[Load script] --> S[FastAPI payments]
  S --> PG[(PostgreSQL)]
  S --> R[(Redis)]
  S --> Q[RabbitMQ] --> W[Worker]
  S -->|OTLP| O[OTel collector]
  O --> PR[Prometheus]
  O --> L[Loki]
  PR --> AM[Alertmanager]
  AM --> WH[Webhook]
  PR --> G[Grafana]
  L --> G
  S --> SB[Service Bus] --> FN[Azure Function]
```

## Quickstart (Docker Desktop, Git Bash)

```bash
scripts/dev-up.sh          # service, worker, PostgreSQL, Redis, RabbitMQ, collector, Prometheus, Alertmanager, Grafana, Loki
scripts/test-all.sh        # unit, promtool, Testcontainers, Helm lint, Terraform fmt, chaos drill (about 15 minutes)
scripts/chaos.sh           # the incident drill alone (about 9 minutes), writes the postmortem
scripts/dev-down.sh        # stop and remove everything
```

Grafana: http://localhost:3000/d/payments-slo (anonymous viewer). Service: http://localhost:8000/docs.

## What is where

| Path | Content |
|---|---|
| `service/` | FastAPI payments service, RabbitMQ worker, OpenTelemetry setup |
| `slo/` | `slos.yaml` (two SLOs) and the generator for the Prometheus rules |
| `observability/` | collector, Prometheus, Alertmanager, Loki, Grafana configs, generated rules and their `promtool` test |
| `runbooks/` | burn-rate runbook and the postmortem template |
| `functions/` | async check: Azure Function and the local runner for the same handler |
| `charts/payments/` | Helm chart (service, worker, RabbitMQ, observability stack) |
| `infra/` | Terraform (VNet, AKS, PostgreSQL, Redis, ACR, Log Analytics, identity) and `bicep/async.bicep` (Service Bus and Function App) |
| `ci/` | Jenkinsfile and a Jenkins image; `.github/workflows/ci.yml` is the GitHub Actions side |
| `tools/` | load generator, fault switch, error budget report, postmortem generator, alert webhook |

## Deploy to Azure and destroy

```bash
az login                    # once
scripts/deploy.sh           # Terraform + Bicep, push the image, helm install on AKS
scripts/capture-proof.sh phase2-cloud
scripts/destroy.sh && scripts/verify-destroyed.sh
```

Cloud resources are tagged `Project=azure-sre-slo-lab`, live in `rg-azure-sre-slo-lab` and are meant to exist for under two hours. Cost of one run is a few US dollars.
