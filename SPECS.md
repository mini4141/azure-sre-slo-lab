# SPECS.md: AWS SRE SLO Lab

## 1. Summary

A payments-style API with one endpoint set, run like a production service. The team defines SLOs, measures them with OpenTelemetry metrics in Prometheus, alerts on burn rate, rehearses an incident and writes a postmortem. Infrastructure is code on AWS and delivery runs through GitHub Actions and Jenkins.

**Demo story:**
1. Deploy the service and open the Grafana SLO dashboard.
2. Send steady traffic; the budget stays flat.
3. Run the chaos script; the burn-rate alert fires to a webhook.
4. Open the runbook, revert the fault and watch recovery.
5. Generate the postmortem and the error budget report.
6. Show Terraform and CloudFormation outputs and both CI runs.

## 2. Requirement coverage matrix

Each row is a requirement found in the mapped jobs, in generic words (no company names). `Covered by` points to code or config. `Proof` points to a file in `proof/`.

| Requirement | Covered by | Proof |
|---|---|---|
| Terraform for AWS infrastructure | `infra/` | `phase2-cloud/resources.txt` |
| CloudFormation | `infra/cfn/async.yaml` | `logs/cfn-deploy.txt` |
| EKS and Kubernetes, Helm | `charts/` | `logs/helm-lint.txt` |
| SLOs and error budgets | `slo/` | `screenshots/01-slo.png` |
| Burn-rate alerting | `observability/rules` | `logs/promtool-test.txt` |
| Prometheus, Grafana, OpenTelemetry | `observability/` | `screenshots/02-grafana.png` |
| Incident response drill, runbooks, postmortem | `runbooks/`, `scripts/chaos.sh` | `logs/postmortem.md` |
| CI/CD with GitHub Actions and Jenkins | `.github/workflows`, `ci/Jenkinsfile` | `screenshots/03-ci.png` |
| Lambda and serverless pieces | `lambda/` | `logs/lambda-invoke.txt` |
| PostgreSQL, Redis, RabbitMQ operations | `service/`, `charts/` | `logs/tests-python.txt` |
| Python automation | `tools/` | `logs/budget-report.txt` |
| IAM and tagging basics | `infra/iam.tf` | `phase2-cloud/resources.txt` |

Mapped jobs (internal, kept out of the repo): 53, 54, 60. Headline items: Terraform + AWS (EKS), SLOs and alerting, Prometheus/Grafana/OpenTelemetry, CI/CD, incident response.

## 3. Architecture

```mermaid
flowchart LR
  U[Load script] --> S[FastAPI payments]
  S --> PG[(PostgreSQL)]
  S --> R[(Redis)]
  S --> Q[RabbitMQ]
  S -->|OTLP| O[OTel collector]
  O --> PR[Prometheus]
  PR --> AM[Alertmanager]
  AM --> WH[Webhook]
  PR --> G[Grafana]
  S --> SQ[SQS] --> LA[Lambda]
```

## 4. Repository layout

```
service/        FastAPI payments service
lambda/         async check function
slo/            SLO definitions and generator
observability/  collector, Prometheus rules, Grafana dashboards
runbooks/       incident runbooks, postmortem template
ci/             Jenkinsfile
charts/         Helm
infra/          Terraform and cfn/
scripts/  docs/  tests/  proof/
```

## 5. Features (end-to-end)

### F1: Payments service
- `POST /payments` and `GET /payments/{id}`; writes PostgreSQL, caches in Redis, queues a check on RabbitMQ.
- Metrics and traces through OpenTelemetry.
- **Accept:** a payment is created and appears in traces and metrics.

### F2: SLOs and alerts
- `slo/slos.yaml` generates recording and multi-window burn-rate rules.
- Alertmanager posts to a local webhook receiver.
- **Accept:** `promtool test rules` passes and the alert appears in the webhook log.

### F3: Incident drill
- `chaos.sh` raises the error rate and reverts it; a runbook lists the steps.
- `tools/postmortem.py` fills the template with times and budget used.
- **Accept:** the drill ends with a generated postmortem file.

### F4: Delivery
- GitHub Actions builds, tests and pushes; a Jenkins pipeline runs the same steps.
- **Accept:** both runs are green and are shown in screenshots.

### F5: Async Lambda
- A CloudFormation stack creates SQS and a Lambda; the service sends a message and the Lambda logs it. Locally the same handler runs in a container.
- **Accept:** a message produces a Lambda log line.

## 6. Data model

- `payment(id, amount, currency, status, created_at)` in PostgreSQL
- Redis key `payment:{id}` with a 60 second TTL
- `slos.yaml`: name, objective, window, indicator query

## 7. Interfaces

- **REST:** `POST /payments`, `GET /payments/{id}`, `/healthz`, `/metrics`
- **Alert webhook:** `POST /hook`
- **Messages:** RabbitMQ queue `checks`, SQS queue `checks`

## 8. Test plan

| Layer | Test |
|---|---|
| Unit | pytest for payment logic and SLO generator |
| Rules | `promtool test rules` for burn-rate alerts |
| Integration | Testcontainers: Postgres, Redis, RabbitMQ |
| Drill | `chaos.sh` end to end locally |
| Chart | `helm lint` |

## 9. Phase 1: Local

Docker Compose runs the service, PostgreSQL, Redis, RabbitMQ, the OTel collector, Prometheus, Alertmanager, Grafana, Loki and a Jenkins container. kind runs the Helm chart once.

- [ ] `tests/`: pytest, promtool, integration reports
- [ ] `logs/`: webhook alert, budget report, postmortem, Jenkins run
- [ ] `screenshots/01-slo.png`, `02-grafana.png`, `03-ci.png`

## 10. Phase 2: Cloud (AWS)

| Local | AWS |
|---|---|
| PostgreSQL container | RDS PostgreSQL db.t4g.micro |
| Redis container | ElastiCache cache.t4g.micro |
| kind | EKS |
| Lambda container | AWS Lambda plus SQS |
| local registry | ECR |
| Loki | Loki stays in cluster; node logs go to CloudWatch Logs |

`scripts/deploy.sh`:
1. `terraform apply` creates VPC, EKS, RDS, ElastiCache and ECR; the CloudFormation stack creates SQS and Lambda.
2. Push images and `helm upgrade --install` (service, RabbitMQ, observability).
3. Run migrations and seed.
4. Run the load script and the chaos drill against the cloud service; capture the alert and the dashboard.

- [ ] `screenshots/01-cloud-slo.png`, `02-cloud-alert.png`
- [ ] `logs/cloud-drill.txt`, `resources.txt`

## 11. Phase 3: Destroy

`destroy.sh` deletes Helm releases and LoadBalancers, empties ECR and S3, deletes the CloudFormation stack, then runs `terraform destroy`. `verify-destroyed.sh` checks for no EKS, RDS, ElastiCache, Lambda, SQS, load balancers or volumes.

## 12. Out of scope

No Datadog, no real paging service, no multi-region, no real payments.
