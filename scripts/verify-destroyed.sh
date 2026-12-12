#!/usr/bin/env bash
# Exits non-zero if anything billable from this project is still in the subscription.
source "$(dirname "${BASH_SOURCE[0]}")/cloud-lib.sh"
az_check
fail=0
if [ "$(az group exists -n "$RG" --subscription "$SUB" | tr -d '\r')" = true ]; then echo "FAIL resource group $RG still exists"; fail=1; else echo "ok   resource group $RG does not exist"; fi
NODE_RG="MC_${RG}_aks-slo_southeastasia"
if [ "$(az group exists -n "$NODE_RG" --subscription "$SUB" | tr -d '\r')" = true ]; then echo "FAIL AKS node resource group $NODE_RG still exists"; fail=1; else echo "ok   AKS node resource group does not exist"; fi
for type in "Microsoft.ContainerService/managedClusters:AKS cluster" "Microsoft.DBforPostgreSQL/flexibleServers:PostgreSQL Flexible Server" \
            "Microsoft.Cache/redis:Azure Cache for Redis" "Microsoft.Web/sites:Function App" "Microsoft.ServiceBus/namespaces:Service Bus namespace" \
            "Microsoft.ContainerRegistry/registries:Container Registry" "Microsoft.Network/loadBalancers:load balancer" \
            "Microsoft.Compute/disks:managed disk" "Microsoft.Network/publicIPAddresses:public IP" "Microsoft.Storage/storageAccounts:Storage account"; do
  rt="${type%%:*}"; label="${type##*:}"
  ids="$(az resource list --subscription "$SUB" --resource-type "$rt" --query "[?tags.Project=='$TAG_PROJECT' || contains(id, '$RG')].id" -o tsv 2>/dev/null | tr -d '\r')"
  live=""
  for id in $ids; do az resource show --ids "$id" >/dev/null 2>&1 && live="$live $id"; done   # the tag index can lag: confirm with a direct call
  if [ -n "$live" ]; then echo "FAIL $label still present:$live"; fail=1; else echo "ok   no $label for $TAG_PROJECT"; fi
done
left="$(az resource list --subscription "$SUB" --tag "Project=$TAG_PROJECT" --query '[].id' -o tsv 2>/dev/null | tr -d '\r' | while read -r id; do [ -n "$id" ] && az resource show --ids "$id" >/dev/null 2>&1 && echo "$id"; done)"
if [ -n "$left" ]; then echo "FAIL tagged resources remain: $left"; fail=1; else echo "ok   no resource tagged Project=$TAG_PROJECT"; fi
exit $fail
