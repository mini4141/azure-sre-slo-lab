#!/usr/bin/env bash
# Shared cloud helpers (Azure). Source after lib.sh.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
RG=rg-azure-sre-slo-lab
TAG_PROJECT=azure-sre-slo-lab
mkdir -p "$ROOT/.local"
TF_DATA_DIR="$(winpath "$ROOT/.local/tfdata")"
TF_STATE="$(winpath "$ROOT/.local/terraform.tfstate")"
export TF_DATA_DIR AZURE_CORE_ONLY_SHOW_ERRORS=1 AZURE_CORE_COLLECT_TELEMETRY=false
az_check() {
  SUB="$(az account show --query id -o tsv 2>/dev/null | tr -d '\r')" || { echo "az login is required (az account show failed)" >&2; return 1; }
  [ -n "$SUB" ] || { echo "no subscription selected" >&2; return 1; }
  export SUB ARM_SUBSCRIPTION_ID="$SUB"
}
tfx() { (cd "$ROOT/infra" && terraform "$@"); }   # terraform in infra/ (state path is passed with -state where it matters)
out() { (cd "$ROOT/infra" && terraform output -state="$TF_STATE" -raw "$1" | tr -d '\r'); }
# Removes ids, keys and addresses from CLI output before it is saved as proof.
redact() {
  sed -E "s/${SUB:-no-sub}/<SUBSCRIPTION_ID>/g; s/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/<ID>/g;
          s/[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/<IP>/g; s/(password=|key=|AccountKey=|SharedAccessKey=)[^ \";&]+/\1<REDACTED>/Ig"
}
