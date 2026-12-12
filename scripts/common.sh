#!/usr/bin/env bash
# Shared helpers. Source this file; do not run it.
set -euo pipefail
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
# Windows-style path for docker bind mounts under Git Bash; unchanged on Linux.
ROOT_MOUNT="$( (cd "$ROOT" && pwd -W) 2>/dev/null || echo "$ROOT")"
IMAGE_REPO="${IMAGE_REPO:-lakehouse-spark}"
IMAGE_TAG="${IMAGE_TAG:-dev}"
IMAGE="lakehouse-spark:dev"          # the locally built image; the cloud tag is pushed from it
CLUSTER="lakehouse"
COMPOSE=(docker compose -p lakehouse --env-file .env)

log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*"; }

# Read KEY=VALUE lines without shell parsing, so values may hold ';' and '=' (the Event Hubs connection string does).
load_env() {
  local file="${1:-${ENV_FILE:-.env}}" line
  [ -f "$file" ] || { log "missing $file"; exit 1; }
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    export "${line%%=*}=${line#*=}"
  done < "$file"
}

# Run a Spark job in a throwaway container on the kind network, with the env file and the working-tree jobs mounted.
spark_local() {
  local script="$1"; shift
  docker run --rm --network kind --env-file "${ENV_FILE:-.env}" -v "$ROOT_MOUNT/jobs:/opt/jobs:ro" \
    -e PYTHONPATH=/opt/jobs "$IMAGE" \
    /opt/spark/bin/spark-submit --master "local[2]" --driver-memory 1g \
    --conf spark.ui.enabled=false --conf spark.driver.extraJavaOptions=-Divy.home=/tmp/ivy \
    "/opt/jobs/$script" "$@"
}

psql_report() {
  "${COMPOSE[@]}" exec -T postgres psql -U postgres -d reporting -v ON_ERROR_STOP=1 "$@"
}

wait_for() { # wait_for "description" command...
  local what="$1"; shift
  for _ in $(seq 1 90); do "$@" >/dev/null 2>&1 && return 0; sleep 2; done
  log "timed out waiting for $what"; return 1
}

# Run one Trino statement against the local (or, with TRINO_CONTAINER unset and TRINO_EXEC set, the cloud) coordinator.
trino_q() {
  if [ -n "${TRINO_EXEC:-}" ]; then
    $TRINO_EXEC trino --output-format "${TRINO_FORMAT:-CSV_HEADER}" --execute "$1" 2>/dev/null
  else
    docker exec lakehouse-trino-1 trino --output-format "${TRINO_FORMAT:-CSV_HEADER}" --execute "$1" 2>/dev/null
  fi
}

# Submit a workflow from a WorkflowTemplate in the lakehouse namespace and wait for it. Prints the workflow name.
run_workflow() {
  local template="$1" name
  name="$(kubectl -n lakehouse create -o name -f - <<YAML
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: ${template}-
spec:
  workflowTemplateRef:
    name: ${template}
YAML
)"
  name="${name#*/}"
  for _ in $(seq 1 120); do
    phase="$(kubectl -n lakehouse get workflow "$name" -o jsonpath='{.status.phase}' 2>/dev/null || true)"
    case "$phase" in
      Succeeded) echo "$name"; return 0 ;;
      Failed|Error) echo "$name"; return 1 ;;
    esac
    sleep 5
  done
  echo "$name"; return 1
}

# Start the streaming job as a SparkApplication; waits for it to finish.
run_stream() {
  kubectl -n lakehouse delete sparkapplication stream-orders --ignore-not-found --wait >/dev/null
  helm template lakehouse charts/lakehouse -n lakehouse --set stream.enabled=true \
    --set "image.repository=$IMAGE_REPO" --set "image.tag=$IMAGE_TAG" \
    --show-only templates/spark-stream.yaml | kubectl -n lakehouse apply -f -
}

wait_stream() {
  for _ in $(seq 1 180); do
    state="$(kubectl -n lakehouse get sparkapplication stream-orders -o jsonpath='{.status.applicationState.state}' 2>/dev/null || true)"
    case "$state" in
      COMPLETED) return 0 ;;
      FAILED|SUBMISSION_FAILED) log "stream job $state"; return 1 ;;
    esac
    sleep 5
  done
  log "stream job did not finish"; return 1
}

# Run a one-off command in the cluster with the job environment, e.g. k8s_job create-tables /opt/spark/bin/spark-submit ...
k8s_job() {
  local name="$1"; shift
  local args; args="$(printf '"%s", ' "$@")"; args="[${args%, }]"
  kubectl -n lakehouse delete job "$name" --ignore-not-found --wait >/dev/null
  kubectl -n lakehouse apply -f - <<YAML
apiVersion: batch/v1
kind: Job
metadata:
  name: ${name}
spec:
  backoffLimit: 0
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: main
          image: ${K8S_JOB_IMAGE:-$IMAGE_REPO:$IMAGE_TAG}
          imagePullPolicy: IfNotPresent
          command: ${args}
          envFrom:
            - secretRef: {name: lakehouse-env}
YAML
  kubectl -n lakehouse wait --for=condition=complete "job/$name" --timeout=600s \
    || { kubectl -n lakehouse logs "job/$name" --tail=60; return 1; }
  kubectl -n lakehouse logs "job/$name" | grep -E '^\{|^ok|^not ok|^[0-9]+\.\.' || true
}

SPARK_SUBMIT=(/opt/spark/bin/spark-submit --master "local[2]" --driver-memory 1g --conf spark.ui.enabled=false --conf spark.driver.extraJavaOptions=-Divy.home=/tmp/ivy)
