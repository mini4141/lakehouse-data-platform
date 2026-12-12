#!/usr/bin/env bash
# Phase 2: create the Azure resources with Terraform, push the image, install the platform on AKS, run Flyway and create tables.
# Reads nothing secret from the repo: secrets come from Terraform outputs and Key Vault and land in .local/ (gitignored).
source "$(dirname "$0")/common.sh"

SPARK_OPERATOR_CHART="${SPARK_OPERATOR_CHART:-2.6.1}"
ARGO_CHART="${ARGO_CHART:-2.0.21}"
TRINO_CHART="${TRINO_CHART:-1.37.0}"
mkdir -p .local proof/phase2-cloud/logs

az account show >/dev/null || { echo "az login needed"; exit 1; }
SUB="$(az account show --query id -o tsv)"
export TF_VAR_subscription_id="$SUB"
[ -f .local/cloud-start.txt ] || date -u +%Y-%m-%dT%H:%M:%SZ > .local/cloud-start.txt
log "cloud window starts $(cat .local/cloud-start.txt)"

log "terraform apply"
terraform -chdir=infra init -input=false >/dev/null
terraform -chdir=infra apply -auto-approve -input=false ${TF_ARGS:-}
tf() { terraform -chdir=infra output -raw "$1"; }
RG="$(tf resource_group)"; ACR="$(tf acr_name)"; AKS="$(tf aks_name)"; KV="$(tf key_vault)"
ACCT="$(tf storage_account)"; EH="$(tf eventhubs_namespace)"; PGHOST_FQDN="$(tf postgres_fqdn)"
kv() { az keyvault secret show --vault-name "$KV" --subscription "$SUB" -n "$1" --query value -o tsv; }
PGPASS="$(kv pg-password)"; STKEY="$(kv storage-key)"; EHCONN="$(kv eventhubs-connection)"

cat > .local/cloud.env <<EOF
STORAGE_BACKEND=adls
WAREHOUSE=abfss://warehouse@${ACCT}.dfs.core.windows.net/
ADLS_ACCOUNT=${ACCT}
ADLS_KEY=${STKEY}
CATALOG_JDBC_URL=jdbc:postgresql://${PGHOST_FQDN}:5432/iceberg_catalog?sslmode=require
CATALOG_JDBC_USER=pgadmin
CATALOG_JDBC_PASSWORD=${PGPASS}
REPORT_JDBC_URL=jdbc:postgresql://${PGHOST_FQDN}:5432/reporting?sslmode=require
REPORT_JDBC_USER=pgadmin
REPORT_JDBC_PASSWORD=${PGPASS}
KAFKA_BOOTSTRAP=${EH}.servicebus.windows.net:9093
KAFKA_SECURITY=SASL_SSL
KAFKA_SASL_PASSWORD=${EHCONN}
KAFKA_TOPIC=orders
PGHOST=${PGHOST_FQDN}
PGDATABASE=reporting
PGUSER=pgadmin
PGPASSWORD=${PGPASS}
PGSSLMODE=require
EOF
printf 'RG=%s\nACR=%s\nAKS=%s\nKV=%s\n' "$RG" "$ACR" "$AKS" "$KV" > .local/cloud-names.env

log "kubeconfig"
export KUBECONFIG="$(cygpath -m "$ROOT/.local/kubeconfig" 2>/dev/null || echo "$ROOT/.local/kubeconfig")"
az aks get-credentials -g "$RG" -n "$AKS" --subscription "$SUB" --file "$KUBECONFIG" --overwrite-existing >/dev/null
kubectl wait --for=condition=Ready nodes --all --timeout=300s

log "image to ACR"
CLOUD_IMAGE="${ACR}.azurecr.io/lakehouse-spark:1"
if ! az acr build -r "$ACR" --subscription "$SUB" -t lakehouse-spark:1 -f docker/spark/Dockerfile . >proof/phase2-cloud/logs/acr-build.txt 2>&1; then
  log "acr build unavailable, pushing the local image"
  az acr login -n "$ACR" --subscription "$SUB" >/dev/null
  docker tag "$IMAGE" "$CLOUD_IMAGE" && docker push "$CLOUD_IMAGE"
fi
export IMAGE_REPO="${ACR}.azurecr.io/lakehouse-spark" IMAGE_TAG=1

helm repo add spark-operator https://kubeflow.github.io/spark-operator >/dev/null 2>&1 || true
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo add trino https://trinodb.github.io/charts >/dev/null 2>&1 || true
helm repo update spark-operator argo trino >/dev/null

kubectl create namespace lakehouse --dry-run=client -o yaml | kubectl apply -f -
kubectl -n lakehouse create secret generic lakehouse-env --from-env-file=.local/cloud.env --dry-run=client -o yaml | kubectl apply -f -

log "helm: spark operator, argo, lakehouse chart"
helm upgrade --install spark-operator spark-operator/spark-operator --version "$SPARK_OPERATOR_CHART" \
  -n spark-operator --create-namespace -f charts/values/spark-operator.yaml --wait --timeout 8m
helm upgrade --install argo argo/argo-workflows --version "$ARGO_CHART" \
  -n argo --create-namespace -f charts/values/argo.yaml --wait --timeout 8m
helm upgrade --install lakehouse charts/lakehouse -n lakehouse --wait --timeout 8m \
  --set "image.repository=$IMAGE_REPO" --set "image.tag=$IMAGE_TAG"

log "helm: trino (Iceberg over ADLS Gen2)"
load_env .local/cloud.env
{
  echo "catalogs:"
  echo "  iceberg: |-"
  envsubst < trino/catalog/iceberg.adls.properties.tmpl | sed 's/^/    /'
} > .local/trino-values-catalog.yaml
helm upgrade --install trino trino/trino --version "$TRINO_CHART" -n trino --create-namespace \
  -f charts/values/trino.yaml -f .local/trino-values-catalog.yaml --wait --timeout 10m

log "flyway migrations (Job in the cluster: the database is private)"
kubectl -n lakehouse create configmap flyway-sql --from-file=db/migrations --dry-run=client -o yaml | kubectl apply -f -
kubectl -n lakehouse delete job flyway --ignore-not-found --wait >/dev/null
kubectl -n lakehouse apply -f - <<YAML
apiVersion: batch/v1
kind: Job
metadata: {name: flyway}
spec:
  backoffLimit: 0
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: flyway
          image: flyway/flyway:11.1
          args: ["migrate"]
          env:
            - {name: FLYWAY_URL, value: "jdbc:postgresql://${PGHOST_FQDN}:5432/reporting?sslmode=require"}
            - {name: FLYWAY_USER, value: pgadmin}
            - {name: FLYWAY_PASSWORD, valueFrom: {secretKeyRef: {name: lakehouse-env, key: PGPASSWORD}}}
            - {name: FLYWAY_SCHEMAS, value: reporting}
          volumeMounts: [{name: sql, mountPath: /flyway/sql}]
      volumes: [{name: sql, configMap: {name: flyway-sql}}]
YAML
kubectl -n lakehouse wait --for=condition=complete job/flyway --timeout=300s || { kubectl -n lakehouse logs job/flyway --tail=40; exit 1; }
kubectl -n lakehouse logs job/flyway | tail -6
log "deploy done: kubeconfig .local/kubeconfig, env .local/cloud.env"
