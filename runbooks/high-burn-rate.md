# Runbook: SLOBurnRatePage / SLOBurnRateTicket

**Meaning.** The payments service is spending its error budget faster than the SLO allows.
`SLOBurnRatePage` = 14.4x over 5 minutes and 1 hour (2 percent of a 30 day budget gone in an hour). `SLOBurnRateTicket` = 6x over 30 minutes and 6 hours.

## 1. Confirm (2 minutes)
1. Open the **Payments SLO** dashboard in Grafana. Is the 5m burn rate above 14.4? Which status code is growing in "Requests per second by status code"?
2. `python -m tools.budget_report --lookback 10m` prints requests, bad requests, burn rate and the share of the 30 day budget used.
3. In Loki, filter `{service_name="payments"} |= "ERROR"` and read a recent `trace_id`.

## 2. Find the cause
| Symptom | Likely cause | Check |
|---|---|---|
| Only 503, `injected fault` in logs | Fault injection left on | `python -m tools.fault` (shows the error rate) |
| 5xx with `dependency down` or connection errors | PostgreSQL, Redis or RabbitMQ unreachable | `/healthz`, pod and container status |
| Slow requests, latency SLO burning | Database or cache saturation | p95 panel, Postgres connections |
| Burn only in the 1h window | An incident that already ended | Let it resolve, then write the postmortem |

## 3. Mitigate
- Fault injection: `python -m tools.fault 0` (or `scripts/chaos.sh` reverts it by itself).
- Bad deploy: roll back with `helm rollback payments`.
- Dependency down: restart or restore it, then watch the 5m window drop below 7.2 percent.

## 4. Close
- The alert resolves once the 5m window is under the threshold. Alertmanager sends `resolved` to the webhook.
- Fill `runbooks/postmortem-template.md` (`tools/postmortem.py` does it from the drill facts), file it under `docs/postmortems/`.
