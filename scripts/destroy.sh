#!/usr/bin/env bash
# Phase 3: tear everything down. Idempotent: safe to re-run, also after a failed deploy.
source "$(dirname "${BASH_SOURCE[0]}")/cloud-lib.sh"
az_check
if [ "$(az group exists -n "$RG" --subscription "$SUB" | tr -d '\r')" = true ]; then
  # remove what could block the destroy: Helm release (frees load balancers and disks), then empty the registry and the blob container
  if [ -f .local/kubeconfig ]; then
    export KUBECONFIG="$(winpath "$ROOT/.local/kubeconfig")"
    helm uninstall payments -n payments --wait --timeout 3m 2>/dev/null || true
    kubectl delete svc --all-namespaces -l '!kubernetes.io/cluster-service' --field-selector spec.type=LoadBalancer --ignore-not-found 2>/dev/null || true
  fi
  for r in $(az acr list -g "$RG" --subscription "$SUB" --query '[].name' -o tsv 2>/dev/null | tr -d '\r'); do
    for repo in $(az acr repository list -n "$r" --subscription "$SUB" -o tsv 2>/dev/null | tr -d '\r'); do
      az acr repository delete -n "$r" --subscription "$SUB" --repository "$repo" --yes >/dev/null 2>&1 || true
    done
    docker logout "$r.azurecr.io" >/dev/null 2>&1 || true
  done
  if [ -f "$TF_STATE" ] && [ "$(wc -c < "$TF_STATE")" -gt 200 ]; then
    (cd infra && terraform destroy -auto-approve -input=false -state="$TF_STATE" -var "subscription_id=$SUB") || true
  fi
  # whatever Terraform lost track of (the Bicep resources, a half-finished deploy) goes with the resource group
  if [ "$(az group exists -n "$RG" --subscription "$SUB" | tr -d '\r')" = true ]; then
    az group delete -n "$RG" --subscription "$SUB" --yes
  fi
fi
date -u +%Y-%m-%dT%H:%M:%SZ > .local/cloud-end.txt
echo "destroy finished"
