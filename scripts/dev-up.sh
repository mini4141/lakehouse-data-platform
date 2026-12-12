#!/usr/bin/env bash
# Start the local platform: compose services (Kafka, MinIO, PostgreSQL, Flyway, Trino) and a kind cluster with the
# Spark operator, Argo Workflows, Prometheus and Grafana.
source "$(dirname "$0")/common.sh"

SPARK_OPERATOR_CHART="${SPARK_OPERATOR_CHART:-2.6.1}"
ARGO_CHART="${ARGO_CHART:-2.0.21}"

[ -f .env ] || cp .env.example .env
load_env

docker network inspect kind >/dev/null 2>&1 || docker network create kind >/dev/null

mkdir -p .local/trino-catalog
envsubst < trino/catalog/iceberg.s3.properties.tmpl > .local/trino-catalog/iceberg.properties

log "compose services"
"${COMPOSE[@]}" up -d kafka minio postgres trino
wait_for "kafka" "${COMPOSE[@]}" exec -T kafka /opt/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --list
"${COMPOSE[@]}" exec -T kafka /opt/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 \
  --create --if-not-exists --topic "$KAFKA_TOPIC" --partitions 3 --replication-factor 1
"${COMPOSE[@]}" run --rm flyway

docker image inspect "$IMAGE" >/dev/null 2>&1 || docker build -t "$IMAGE" -f docker/spark/Dockerfile .

if ! kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  log "kind cluster"
  kind create cluster --name "$CLUSTER" --wait 120s
fi
kubectl config use-context "kind-$CLUSTER" >/dev/null
# kind keeps an older image of the same tag on the node, so remove it first
docker exec "$CLUSTER-control-plane" crictl rmi "docker.io/library/$IMAGE" >/dev/null 2>&1 || true
kind load docker-image "$IMAGE" --name "$CLUSTER"

helm repo add spark-operator https://kubeflow.github.io/spark-operator >/dev/null 2>&1 || true
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update spark-operator argo >/dev/null

kubectl create namespace lakehouse --dry-run=client -o yaml | kubectl apply -f -
helm upgrade --install spark-operator spark-operator/spark-operator --version "$SPARK_OPERATOR_CHART" \
  -n spark-operator --create-namespace -f charts/values/spark-operator.yaml --wait --timeout 10m
helm upgrade --install argo argo/argo-workflows --version "$ARGO_CHART" \
  -n argo --create-namespace -f charts/values/argo.yaml --wait --timeout 10m

kubectl -n lakehouse create secret generic lakehouse-env --from-env-file=.env --dry-run=client -o yaml | kubectl apply -f -
helm upgrade --install lakehouse charts/lakehouse -n lakehouse --wait --timeout 10m
"$ROOT/scripts/seed.sh"
log "local platform is up"
