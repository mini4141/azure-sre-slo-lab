# AI usage

Claude Code wrote the first version of the service, the SLO generator, the Terraform and Bicep, the Helm chart and the scripts, working from `SPECS.md`.

How the output was reviewed and tested:
- Every layer has a test that runs in `scripts/test-all.sh`: pytest unit tests, `promtool test rules` for the generated burn-rate alerts, Testcontainers integration tests against real PostgreSQL, Redis and RabbitMQ, `helm lint`, `terraform fmt`.
- The generated alert rules were checked twice: by `promtool` with synthetic series, and by the chaos drill, which injects real errors and waits for the webhook to receive the page.
- Cloud work ran from scripts against a throwaway resource group; `scripts/verify-destroyed.sh` proves nothing was left behind.
- Failures met on the way (and the fixes) are in `docs/DECISIONS.md`.
