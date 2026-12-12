# Postmortem: payments error budget burn (cloud drill)

| | |
|---|---|
| Environment | cloud |
| Injected error rate | 0.3 |
| Fault started (UTC) | 2026-12-12T14:49:40Z |
| Page alert fired (UTC) | 2026-12-12T14:51:13Z |
| Fault reverted (UTC) | 2026-12-12T14:52:40Z |
| Alert resolved (UTC) | 2026-12-12T14:56:43Z |

## Summary
A fault injection raised the error rate of `POST /payments` and `GET /payments/{id}` to 0.3 for 3.0 minutes. The multi-window burn-rate alert paged the webhook 1.6 minutes after the fault started and resolved 4.0 minutes after the fault was reverted.

## Impact: error budget
| SLO | Objective | Requests | Bad requests | Burn rate | Share of 30 day budget used |
|---|---|---|---|---|---|
| availability | 99.5% | 2393 | 553 | 46.18x | 0.428% |
| latency | 95.0% | 2393 | 1 | 0.01x | 0.0% |

## Timeline (UTC)
- 2026-12-12T14:49:40Z: fault enabled with `tools.fault`.
- 2026-12-12T14:51:13Z: `SLOBurnRatePage` fired; the webhook received it.
- 2026-12-12T14:52:40Z: fault reverted following `runbooks/high-burn-rate.md`.
- 2026-12-12T14:56:43Z: alert resolved.

## What went well
- The alert fired within 1.6 minutes, from the SLO definition in `slo/slos.yaml` and not from a hand written rule.
- The runbook led straight to the mitigation.

## What to improve
- Add a deploy-time check that fails when `FAULT_ERROR_RATE` is not 0.
- Page on the 5 minute window alone when traffic is high enough to make it reliable.

## Action items
- [ ] Owner: SRE. Add the burn-rate panel to the on-call handover page.
- [ ] Owner: service team. Guard `/admin/fault` behind `ADMIN_ENABLED=false` in production.

