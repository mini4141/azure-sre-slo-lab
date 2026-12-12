#!/usr/bin/env bash
# Install the Helm chart on a kind cluster once, drive traffic, check that metrics reach Prometheus, delete the cluster.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
P=proof/phase1-local/logs; mkdir -p "$P" .local
CLUSTER=slo
export KUBECONFIG="$(winpath "$ROOT/.local/kind-kubeconfig")"
trap 'kind delete cluster --name "$CLUSTER" >/dev/null 2>&1 || true' EXIT
{
  docker compose down >/dev/null 2>&1 || true      # free CPU and memory for the cluster
  docker build -q -t azure-sre-slo-lab:dev --target runtime .
  kind create cluster --name "$CLUSTER" --wait 120s
  kind load docker-image azure-sre-slo-lab:dev --name "$CLUSTER"
  helm upgrade --install payments charts/payments -n payments --create-namespace --wait --timeout 8m
  kubectl -n payments get pods
  kubectl -n payments exec deploy/payments -- python -m tools.loadgen --rps 8 --duration 25
  sleep 15
  kubectl -n payments exec deploy/payments -- python -c "
import json, urllib.parse, urllib.request
q = urllib.parse.urlencode({'query': 'sum by (code) (http_requests_total)'})
print(json.dumps(json.load(urllib.request.urlopen('http://prometheus:9090/api/v1/query?' + q))['data']['result'], indent=1))"
  kubectl -n payments exec deploy/payments -- python -m tools.budget_report --lookback 2m
  helm lint charts/payments
} 2>&1 | tee "$P/kind-helm.txt"
