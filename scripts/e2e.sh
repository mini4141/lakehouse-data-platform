#!/usr/bin/env bash
# The demo story, end to end, against the platform that dev-up.sh (or deploy.sh) started.
# Usage: e2e.sh [events]   Output goes to stdout; capture-proof.sh tees it into proof/.
source "$(dirname "$0")/common.sh"
load_env "${ENV_FILE:-.env}"
N="${1:-100000}"
MODE="${MODE:-local}"   # local: compose + kind. cloud: AKS (scripts/deploy.sh ran; ENV_FILE points at .local/cloud.env)
if [ "$MODE" = cloud ]; then TRINO_EXEC="kubectl -n trino exec deploy/trino-coordinator --"; export TRINO_EXEC; fi

step() { printf '\n=== %s ===\n' "$*"; }

step "1. tables"
if [ "$MODE" = cloud ]; then k8s_job create-tables "${SPARK_SUBMIT[@]}" /opt/jobs/create_tables.py; else spark_local create_tables.py 2>&1 | grep '^{' || true; fi

step "2. start Spark structured streaming on Kubernetes (SparkApplication)"
run_stream

step "3. publish $N order events to Kafka"
scripts/produce.sh "$N" 1 2>&1 | grep '^{'
[ "$MODE" = cloud ] || "${COMPOSE[@]}" exec -T kafka /opt/kafka/bin/kafka-get-offsets.sh --bootstrap-server localhost:9092 --topic orders 2>/dev/null || true

step "4. wait for the stream to drain the topic"
wait_stream
kubectl -n lakehouse logs stream-orders-driver 2>/dev/null | grep -E '^\{"ts.*(batch_written|stream_finished)' | cut -c1-200 || true

step "5. Trino: count and snapshots before compaction"
trino_q "$(cat trino/queries/01-count.sql)"
trino_q "$(cat trino/queries/02-snapshots.sql)" | tee .local/snapshots-before.csv
trino_q 'SELECT count(*) AS data_files FROM iceberg.shop."orders$files"'

step "6. Argo workflow: compaction"
WF="$(run_workflow compact)"; echo "workflow $WF Succeeded"
kubectl -n lakehouse logs -l "workflows.argoproj.io/workflow=$WF" -c main --tail=-1 2>/dev/null | grep -E '^\{"ts.*compacted' | cut -c1-300 || true

step "7. Trino: files after compaction and time travel"
trino_q 'SELECT count(*) AS data_files FROM iceberg.shop."orders$files"'
trino_q "$(cat trino/queries/02-snapshots.sql)"
FIRST="$(sed -n 2p .local/snapshots-before.csv | cut -d, -f1 | tr -d '"')"
LAST="$(tail -n 1 .local/snapshots-before.csv | cut -d, -f1 | tr -d '"')"
echo "-- earlier snapshot ($FIRST), first micro-batch only"
trino_q "SELECT count(*) AS rows_at_first_snapshot FROM iceberg.shop.orders FOR VERSION AS OF $FIRST"
echo "-- snapshot before compaction ($LAST)"
trino_q "SELECT count(*) AS rows_before_compaction FROM iceberg.shop.orders FOR VERSION AS OF $LAST"
echo "-- current"
trino_q "SELECT count(*) AS rows_now FROM iceberg.shop.orders"

step "8. Argo workflow: load the reporting table"
WF="$(run_workflow load-report)"; echo "workflow $WF Succeeded"
kubectl -n lakehouse logs -l "workflows.argoproj.io/workflow=$WF" -c main --tail=-1 2>/dev/null | grep -vE '^\{|INFO|WARN' | tail -15 || true
