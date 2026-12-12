#!/usr/bin/env bash
# Phase 3: remove what could block the destroy, then destroy everything Terraform made. Safe to re-run.
source "$(dirname "$0")/common.sh"
az account show >/dev/null || { echo "az login needed"; exit 1; }
SUB="$(az account show --query id -o tsv)"
export TF_VAR_subscription_id="$SUB"
RG="rg-lakehouse-data-platform"

if [ -f .local/kubeconfig ] && az group exists -n "$RG" --subscription "$SUB" | grep -q true; then
  export KUBECONFIG="$(cygpath -m "$ROOT/.local/kubeconfig" 2>/dev/null || echo "$ROOT/.local/kubeconfig")"
  log "removing workflows and Spark applications"
  kubectl -n lakehouse delete workflows,cronworkflows --all --ignore-not-found --timeout=60s || true
  kubectl -n lakehouse delete sparkapplications --all --ignore-not-found --timeout=60s || true
  kubectl -n lakehouse scale deployment --all --replicas=0 || true
fi

if [ -f .local/cloud-names.env ] && az group exists -n "$RG" --subscription "$SUB" | grep -q true; then
  . .local/cloud-names.env
  ACCT="$(grep '^ADLS_ACCOUNT=' .local/cloud.env | cut -d= -f2)"
  log "emptying the storage container and the registry"
  az storage fs file delete-batch -h >/dev/null 2>&1 || true
  KEY="$(grep '^ADLS_KEY=' .local/cloud.env | cut -d= -f2)"
  az storage blob delete-batch --account-name "$ACCT" --account-key "$KEY" -s warehouse --only-show-errors >/dev/null 2>&1 || true
  for repo in $(az acr repository list -n "$ACR" --subscription "$SUB" -o tsv 2>/dev/null); do
    az acr repository delete -n "$ACR" --subscription "$SUB" --repository "$repo" --yes >/dev/null 2>&1 || true
  done
fi

log "terraform destroy"
if [ -f infra/terraform.tfstate ] && [ "$(wc -c < infra/terraform.tfstate)" -gt 200 ]; then
  terraform -chdir=infra destroy -auto-approve -input=false || true
fi
if az group exists -n "$RG" --subscription "$SUB" | grep -q true; then
  log "resource group still there, deleting it directly"
  az group delete -n "$RG" --subscription "$SUB" --yes --no-wait false 2>/dev/null || az group delete -n "$RG" --subscription "$SUB" --yes
fi
for kv in $(az keyvault list-deleted --subscription "$SUB" --query "[?tags.Project=='lakehouse-data-platform'].name" -o tsv 2>/dev/null); do
  az keyvault purge --name "$kv" --subscription "$SUB" >/dev/null 2>&1 || true
done
date -u +%Y-%m-%dT%H:%M:%SZ > .local/cloud-end.txt
log "destroy finished"
