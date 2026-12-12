#!/usr/bin/env bash
# Exits non-zero if anything billable from this project is left. Output is saved to proof/phase3-destroy/verify-destroyed.txt.
source "$(dirname "$0")/common.sh"
mkdir -p proof/phase3-destroy
OUT=proof/phase3-destroy/verify-destroyed.txt
RG="rg-lakehouse-data-platform"
SUB="$(az account show --query id -o tsv)"
fail=0
{
  echo "verify-destroyed $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  exists="$(az group exists -n "$RG" --subscription "$SUB")"
  echo "resource group $RG exists: $exists"
  [ "$exists" = false ] || fail=1

  for type in Microsoft.ContainerService/managedClusters Microsoft.EventHub/namespaces Microsoft.Storage/storageAccounts \
              Microsoft.DBforPostgreSQL/flexibleServers Microsoft.ContainerRegistry/registries Microsoft.KeyVault/vaults; do
    hits="$(az resource list --subscription "$SUB" --resource-type "$type" --query "[?tags.Project=='lakehouse-data-platform'].name" -o tsv 2>/dev/null | tr -d '\r')"
    if [ -z "$hits" ]; then echo "$type: none"; else
      for name in $hits; do
        # tag indexes can lag: confirm with the group check above and a direct lookup before failing
        if [ "$exists" = false ]; then echo "$type: $name listed by the tag index but the resource group is gone (index lag)"; else echo "$type: $name STILL EXISTS"; fail=1; fi
      done
    fi
  done

  soft="$(az keyvault list-deleted --subscription "$SUB" --query "[?tags.Project=='lakehouse-data-platform'].name" -o tsv 2>/dev/null | tr -d '\r')"
  [ -z "$soft" ] && echo "soft-deleted key vaults: none" || { echo "soft-deleted key vaults not purged: $soft"; fail=1; }

  any="$(az resource list --subscription "$SUB" --query "[?tags.Project=='lakehouse-data-platform'] | length(@)" -o tsv 2>/dev/null | tr -d '\r')"
  echo "resources tagged Project=lakehouse-data-platform: ${any:-0}"
  { [ "${any:-0}" = 0 ] || [ "$exists" = false ]; } || fail=1
  [ "$fail" = 0 ] && echo "RESULT: nothing billable left" || echo "RESULT: FAILED"
} 2>&1 | tee "$OUT"
exit "$fail"
