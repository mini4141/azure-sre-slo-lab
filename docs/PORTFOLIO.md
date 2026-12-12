# SRE SLO Lab on Azure

## The problem

Reliability work needs measurable targets and a rehearsed response. This project runs a small payments API like a production service: two SLOs, burn-rate alerts generated from them, an incident drill that burns the error budget on purpose, a runbook, a generated postmortem, and infrastructure and delivery as code. It runs locally in Docker Compose and kind, and on Azure (AKS) for a short, scripted window.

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
  S --> SB[Service Bus] --> FN[Azure Function] --> B[(Blob)]
```

The service sends metrics, traces and logs to an OpenTelemetry collector. Prometheus scrapes the collector; rules generated from `slo/slos.yaml` record error ratios over 5m, 30m, 1h and 6h and raise multi-window burn-rate alerts (14.4x on 5m and 1h pages, 6x on 30m and 6h opens a ticket). Alertmanager posts to a webhook.

## Stack against requirements

| Requirement | Used here | Proof |
|---|---|---|
| Terraform for Azure | VNet, AKS, private PostgreSQL Flexible Server, Redis, ACR, Log Analytics, identity (`infra/`) | `proof/phase2-cloud/resources.txt` |
| Templates (Bicep) | Service Bus and the Function App (`infra/bicep/async.bicep`) | `proof/phase2-cloud/logs/bicep-deploy.txt` |
| AKS, Kubernetes, Helm | one chart for the service, worker, RabbitMQ and the observability stack; kind locally, AKS in the cloud | `proof/phase1-local/logs/kind-helm.txt`, `proof/phase2-cloud/logs/pods.txt` |
| SLOs and error budgets | `slo/slos.yaml`, generator, `tools/budget_report.py` | `proof/phase1-local/screenshots/01-slo.png` |
| Burn-rate alerting | generated rules, tested with `promtool` on synthetic series | `proof/phase1-local/logs/promtool-test.txt` |
| Prometheus, Grafana, OpenTelemetry, Loki | `observability/`, SDK in the service | `proof/phase1-local/screenshots/02-grafana.png` |
| Incident response | `scripts/chaos.sh`, runbook, `tools/postmortem.py` | `proof/phase1-local/logs/postmortem.md`, `proof/phase2-cloud/logs/cloud-postmortem.md` |
| CI/CD | GitHub Actions and a Jenkins pipeline in a container | `proof/phase1-local/screenshots/03-ci.png`, `04-jenkins.png` |
| Serverless | Azure Function (Service Bus trigger) writing a verdict blob; the same handler runs locally | `proof/phase2-cloud/logs/function-invoke.txt` |
| PostgreSQL, Redis, RabbitMQ | the service, the worker, Testcontainers tests | `proof/phase1-local/logs/tests-python.txt`, `payment-flow.txt` |
| Identity, RBAC, tagging | AcrPull for the kubelet identity, a reader-only workload identity, tags on everything | `proof/phase2-cloud/resources.txt` |

## What the drill shows

Steady traffic, then 30 percent injected errors:

| | Local | AKS |
|---|---|---|
| Fault on to page received | 1.7 min | 1.6 min |
| Burn rate during the fault | 46x | 46x |
| 30 day budget used | 0.43 percent | 0.43 percent |
| Fault reverted to alert resolved | 4.1 min | 4.0 min |

Screenshots: `proof/phase1-local/screenshots/01-slo.png` and `proof/phase2-cloud/screenshots/01-cloud-slo.png` (dashboard while the page fires), `02-cloud-alert.png` (Alertmanager). The postmortem is generated from the drill facts, not written by hand.

## What was hard

- **Quota.** The classic Functions Consumption plan has quota 0 in the subscription, so the Function runs on Flex Consumption. B-series VMs are not offered, so AKS uses `Standard_FX2ms_v2` and PostgreSQL `GP_Standard_D2ds_v4`.
- **Alert timing.** A real 30 day window cannot be queried with a day of retention. The report shows burn rate and the budget share of a short lookback, which is how burn-rate alerting reads it anyway. Demo timings (5 s scrape, `for: 1m`) are listed in `docs/DECISIONS.md`.
- **Broker start-up.** RabbitMQ reported healthy before it accepted connections, and on Kubernetes needed to run as its own user. Both are fixed in the chart and in the publisher.
- **A page that never ends.** Alertmanager sends no new notification for an alert that is still firing, so an aborted drill poisoned the next one. The drill script now waits for quiet.

## Cost

About 70 minutes of cloud time (13:55Z to about 15:05Z, destroyed and verified): one AKS node, PostgreSQL Flexible Server, Redis Basic C0, a Basic registry, Service Bus Basic, Flex Consumption. Roughly 1 to 2 USD.

## Reproduce

```bash
scripts/test-all.sh                       # every local layer, including the drill
scripts/capture-proof.sh phase1-local
az login && scripts/deploy.sh             # Terraform + Bicep + image + Helm on AKS (about 40 minutes, Redis is the slow part)
scripts/capture-proof.sh phase2-cloud
scripts/destroy.sh && scripts/verify-destroyed.sh
```
