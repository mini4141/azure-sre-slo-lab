# Postmortem: payments error budget burn ({{environment}} drill)

| | |
|---|---|
| Environment | {{environment}} |
| Injected error rate | {{error_rate}} |
| Fault started (UTC) | {{fault_start}} |
| Page alert fired (UTC) | {{alert_fired}} |
| Fault reverted (UTC) | {{fault_end}} |
| Alert resolved (UTC) | {{alert_resolved}} |

## Summary
A fault injection raised the error rate of `POST /payments` and `GET /payments/{id}` to {{error_rate}} for {{impact_min}} minutes. The multi-window burn-rate alert paged the webhook {{time_to_detect_min}} minutes after the fault started and resolved {{time_to_recover_min}} minutes after the fault was reverted.

## Impact: error budget
| SLO | Objective | Requests | Bad requests | Burn rate | Share of 30 day budget used |
|---|---|---|---|---|---|
{{budget_table}}

## Timeline (UTC)
- {{fault_start}}: fault enabled with `tools.fault`.
- {{alert_fired}}: `SLOBurnRatePage` fired; the webhook received it.
- {{fault_end}}: fault reverted following `runbooks/high-burn-rate.md`.
- {{alert_resolved}}: alert resolved.

## What went well
- The alert fired within {{time_to_detect_min}} minutes, from the SLO definition in `slo/slos.yaml` and not from a hand written rule.
- The runbook led straight to the mitigation.

## What to improve
- Add a deploy-time check that fails when `FAULT_ERROR_RATE` is not 0.
- Page on the 5 minute window alone when traffic is high enough to make it reliable.

## Action items
- [ ] Owner: SRE. Add the burn-rate panel to the on-call handover page.
- [ ] Owner: service team. Guard `/admin/fault` behind `ADMIN_ENABLED=false` in production.
