#!/usr/bin/env bash
# Phase 2: Terraform (VNet, AKS, PostgreSQL, Redis, ACR, Log Analytics, identity), Bicep (Service Bus + Function App),
# push the image, helm install on AKS. Secrets go from Terraform outputs into a Kubernetes secret and .local/, never into git.
source "$(dirname "${BASH_SOURCE[0]}")/cloud-lib.sh"
az_check
P=proof/phase2-cloud; mkdir -p "$P/logs" "$P/screenshots" "$P/tests" .local
[ -f .local/cloud-start.txt ] || date -u +%Y-%m-%dT%H:%M:%SZ > .local/cloud-start.txt
log "cloud window starts $(cat .local/cloud-start.txt) (subscription id redacted from logs)"

log "registering resource providers"
for ns in ContainerService ContainerRegistry DBforPostgreSQL Cache OperationalInsights OperationsManagement ServiceBus Web Storage Network ManagedIdentity; do
  az provider register -n "Microsoft.$ns" --subscription "$SUB" -o none
done

log "terraform apply (in the background; Redis Basic C0 takes about 25 minutes)"
tfx init -input=false -upgrade=false >"$P/logs/terraform-init.txt" 2>&1
(cd infra && terraform apply -auto-approve -input=false -state="$TF_STATE" -var "subscription_id=$SUB" >"$ROOT/.local/tf-apply.log" 2>&1) &
TF_PID=$!

log "waiting for the resource group, then Bicep (Service Bus and Function App) in the background"
until [ "$(az group exists -n "$RG" --subscription "$SUB" | tr -d '\r')" = true ]; do sleep 5; kill -0 $TF_PID 2>/dev/null || break; done
(az deployment group create --subscription "$SUB" -g "$RG" -n async -f infra/bicep/async.bicep -o json >"$ROOT/.local/bicep-out.json" 2>"$ROOT/.local/bicep-err.txt") &
BICEP_PID=$!

log "waiting for the registry, then pushing the image"
until ACR="$(az acr list -g "$RG" --subscription "$SUB" --query '[0].name' -o tsv 2>/dev/null | tr -d '\r')" && [ -n "$ACR" ]; do sleep 10; kill -0 $TF_PID 2>/dev/null || break; done
az acr login -n "$ACR" --subscription "$SUB" >/dev/null
IMAGE="$ACR.azurecr.io/azure-sre-slo-lab:1"
docker build -q --target runtime -t "$IMAGE" . >/dev/null
docker push "$IMAGE" 2>&1 | tail -2

log "waiting for Terraform (Redis) and Bicep"
wait $TF_PID || { echo "terraform apply failed, see .local/tf-apply.log" >&2; tail -30 .local/tf-apply.log >&2; exit 1; }
wait $BICEP_PID || { echo "bicep deployment failed" >&2; cat .local/bicep-err.txt >&2; exit 1; }
tail -3 .local/tf-apply.log

AKS="$(out aks_name)"; PG_FQDN="$(out postgres_fqdn)"; PG_PASS="$(out postgres_password)"
REDIS_HOST="$(out redis_hostname)"; REDIS_KEY="$(out redis_primary_key)"
SB="$(python -c "import json; print(json.load(open('.local/bicep-out.json'))['properties']['outputs']['serviceBusName']['value'])")"
FN="$(python -c "import json; print(json.load(open('.local/bicep-out.json'))['properties']['outputs']['functionAppName']['value'])")"
SA="$(python -c "import json; print(json.load(open('.local/bicep-out.json'))['properties']['outputs']['storageAccountName']['value'])")"
printf 'RG=%s\nACR=%s\nAKS=%s\nSB=%s\nFN=%s\nSA=%s\n' "$RG" "$ACR" "$AKS" "$SB" "$FN" "$SA" > .local/cloud-names.env

log "kubeconfig and the cluster secret"
export KUBECONFIG="$(winpath "$ROOT/.local/kubeconfig")"
az aks get-credentials -g "$RG" -n "$AKS" --subscription "$SUB" --file "$KUBECONFIG" --overwrite-existing >/dev/null
kubectl wait --for=condition=Ready nodes --all --timeout=300s
SB_SEND="$(az servicebus namespace authorization-rule keys list -g "$RG" --namespace-name "$SB" -n send --subscription "$SUB" --query primaryConnectionString -o tsv | tr -d '\r')"
kubectl create namespace payments --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n payments create secret generic payments-env \
  --from-literal=DATABASE_URL="postgresql://pgadmin:${PG_PASS}@${PG_FQDN}:5432/payments?sslmode=require" \
  --from-literal=REDIS_URL="rediss://:${REDIS_KEY}@${REDIS_HOST}:6380/0" \
  --from-literal=RABBITMQ_URL="amqp://guest:guest@rabbitmq:5672/%2F" \
  --from-literal=SERVICEBUS_CONNECTION="$SB_SEND" --from-literal=ASYNC_QUEUE=checks \
  --dry-run=client -o yaml | kubectl apply -f - >/dev/null

log "helm install"
helm upgrade --install payments charts/payments -n payments --wait --timeout 12m \
  --set "image.repository=$ACR.azurecr.io/azure-sre-slo-lab" --set image.tag=1 \
  --set datastores.enabled=false --set secrets.create=false
kubectl -n payments get pods | tee "$P/logs/pods.txt"

log "function code (zip deploy with remote build)"
docker run --rm -v "$(winpath "$ROOT"):/w" -w /w/functions python:3.12.8-slim python -m zipfile -c /w/.local/functions.zip host.json function_app.py checks.py requirements.txt
az functionapp deployment source config-zip -g "$RG" -n "$FN" --subscription "$SUB" --src "$(winpath "$ROOT/.local/functions.zip")" --build-remote true --timeout 600 -o none

log "resources"
{ echo "# az resource list -g $RG (ids redacted)"; az resource list -g "$RG" --subscription "$SUB" --query "[].{name:name, type:type, location:location, project:tags.Project}" -o table
  echo; echo "# AKS node"; kubectl get nodes -o wide | cut -d' ' -f1-8
  echo; echo "# PostgreSQL"; az postgres flexible-server list -g "$RG" --subscription "$SUB" --query "[].{name:name, sku:sku.name, version:version, public:network.publicNetworkAccess}" -o table
  echo; echo "# Redis"; az redis list -g "$RG" --subscription "$SUB" --query "[].{name:name, sku:sku.name, tlsOnly:enableNonSslPort, minTls:minimumTlsVersion}" -o table
  echo; echo "# Function App and Service Bus"; az functionapp show -g "$RG" -n "$FN" --subscription "$SUB" --query "{name:name, state:state, runtime:siteConfig.linuxFxVersion}" -o table
  az servicebus queue show -g "$RG" --namespace-name "$SB" -n checks --subscription "$SUB" --query "{queue:name, status:status, maxDeliveryCount:maxDeliveryCount}" -o table
  echo; echo "# Identity and RBAC"; az role assignment list --all --subscription "$SUB" --query "[?contains(scope, '$RG')].{role:roleDefinitionName, scopeType:type}" -o table
} 2>&1 | redact > "$P/resources.txt"
{ echo "# az deployment group create -f infra/bicep/async.bicep (ids redacted)"; az deployment group show -g "$RG" -n async --subscription "$SUB" --query "{state:properties.provisioningState, outputs:properties.outputs}" -o json
  az deployment operation group list -g "$RG" -n async --subscription "$SUB" --query "[].{resource:properties.targetResource.resourceName, type:properties.targetResource.resourceType, state:properties.provisioningState}" -o table
} 2>&1 | redact > "$P/logs/bicep-deploy.txt"
log "deploy finished; cloud window started $(cat .local/cloud-start.txt)"
