#!/usr/bin/env bash
# Phase 2 proof: run the demo against AKS (after scripts/deploy.sh) and save logs, a resource list and screenshots.
source "$(dirname "$0")/common.sh"
P=proof/phase2-cloud; mkdir -p $P/logs $P/screenshots $P/tests
RG="rg-lakehouse-data-platform"
SUB="$(az account show --query id -o tsv)"
. .local/cloud-names.env
export KUBECONFIG="$(cygpath -m "$ROOT/.local/kubeconfig" 2>/dev/null || echo "$ROOT/.local/kubeconfig")"
export ENV_FILE=.local/cloud.env MODE=cloud IMAGE_REPO="${ACR}.azurecr.io/lakehouse-spark" IMAGE_TAG=1
export TRINO_EXEC="kubectl -n trino exec deploy/trino-coordinator --"
redact() { sed -e "s/$SUB/<subscription>/g" -e 's/\(AccountKey\|SharedAccessKey\|password\)=[^;" ]*/\1=<redacted>/Ig'; }

kubectl -n lakehouse delete workflows --all --ignore-not-found >/dev/null
scripts/e2e.sh "${EVENTS:-100000}" 2>&1 | redact | tee $P/logs/cloud-stream.txt
kubectl -n lakehouse logs stream-orders-driver | grep '^{"ts' | grep -v final_progress | redact > $P/logs/spark-stream.txt
scripts/test-trino.sh 2>&1 | tee $P/tests/trino-timetravel.txt
{
  echo "Resource group $RG (resource ids and subscription omitted)"
  az resource list -g "$RG" --subscription "$SUB" --query "[].{name:name, type:type, location:location}" -o table
  echo; echo "AKS nodes:"; kubectl get nodes -o wide | awk '{print $1,$2,$5,$6}'
  echo; echo "Pods:"; kubectl get pods -A --no-headers | awk '{print $1,$2,$4}'
  echo; echo "ADLS Gen2 warehouse files:"; trino_q 'SELECT file_path, file_size_in_bytes FROM iceberg.shop."orders$files"' | sed 's#abfss://warehouse@[a-z0-9]*#abfss://warehouse@<account>#'
} 2>&1 | redact > $P/resources.txt

kubectl -n argo port-forward --address 0.0.0.0 svc/argo-argo-workflows-server 12746:2746 >/dev/null 2>&1 & PF1=$!
kubectl -n lakehouse port-forward --address 0.0.0.0 svc/grafana 13000:3000 >/dev/null 2>&1 & PF2=$!
sleep 5
export SHOT_NETWORK=bridge
SHOT_ARGS="-e WAIT_UNTIL=load" scripts/shot.sh "http://host.docker.internal:12746/workflows/lakehouse" $P/screenshots/01-cloud-argo.png 6000
SHOT_ARGS="" scripts/shot.sh "http://host.docker.internal:13000/d/lakehouse/lakehouse-ingest?kiosk&from=now-60m&to=now" $P/screenshots/02-cloud-grafana.png 8000
kill $PF1 $PF2 2>/dev/null || true
