#!/usr/bin/env bash
# Demo data: a few payments so dashboards and reads never start empty.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
wait_http "$SERVICE_URL/healthz" 60
for amount in 19.90 250.00 12000.00 7.25 89.99; do
  curl -sf --retry 10 --retry-delay 2 --retry-all-errors -X POST "$SERVICE_URL/payments" -H 'Content-Type: application/json' -d "{\"amount\": \"$amount\", \"currency\": \"EUR\"}" >/dev/null
done
echo "seeded 5 payments"
