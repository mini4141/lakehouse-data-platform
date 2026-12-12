#!/usr/bin/env bash
# capture-proof.sh phase1|phase2 : run the demo and save logs, test reports and screenshots under proof/.
source "$(dirname "$0")/common.sh"
PHASE="${1:?usage: capture-proof.sh phase1|phase2}"
N="${EVENTS:-100000}"

lag_report() { # kafka end offsets vs what the stream had processed
  local out="$1"
  {
    echo "Kafka end offsets (topic orders):"
    if [ "${MODE:-local}" = local ]; then "${COMPOSE[@]}" exec -T kafka /opt/kafka/bin/kafka-get-offsets.sh --bootstrap-server localhost:9092 --topic orders 2>/dev/null; fi
    echo "Last progress of the streaming query (from the driver log):"
    kubectl -n lakehouse logs stream-orders-driver 2>/dev/null | grep '"final_progress"' | tail -1 | python -c '
import json,sys
for line in sys.stdin:
    p=json.loads(json.loads(line)["progress"])
    for s in p["sources"]:
        print("  startOffset", s["startOffset"]); print("  endOffset  ", s["endOffset"]); print("  latestOffset", s["latestOffset"])
        end=sum(sum(v.values()) for v in s["endOffset"].values()); latest=sum(sum(v.values()) for v in s["latestOffset"].values())
        print("  lag (latest - processed) =", latest-end)
'
  } | tee "$out"
}

case "$PHASE" in
phase1)
  P=proof/phase1-local; mkdir -p $P/logs $P/screenshots $P/tests
  if [ -z "${SKIP_DEMO:-}" ]; then  # SKIP_DEMO=1 re-captures everything but the demo run
    scripts/reset-data.sh
    kubectl -n lakehouse delete workflows --all --ignore-not-found >/dev/null
    scripts/e2e.sh "$N" 2>&1 | tee $P/logs/e2e-demo.txt
  fi
  kubectl -n lakehouse logs stream-orders-driver | grep '^{"ts' | grep -v final_progress > $P/logs/spark-stream.txt
  lag_report $P/logs/kafka-lag.txt
  { trino_q "$(cat trino/queries/02-snapshots.sql)"; scripts/test-trino.sh; } > $P/logs/iceberg-timetravel.txt 2>&1
  docker run --rm --network kind -v "$ROOT_MOUNT/db/migrations:/flyway/sql:ro" flyway/flyway:11.1 \
    -url=jdbc:postgresql://postgres:5432/reporting -user=postgres -password="${PG_PASSWORD:-postgres-local}" -schemas=reporting info > $P/logs/flyway.txt 2>&1

  scripts/test-db.sh > $P/logs/pgsql-test.txt 2>&1
  { echo "Iceberg data files of shop.orders after compaction:"; trino_q 'SELECT file_path, file_size_in_bytes FROM iceberg.shop."orders$files"'
    echo "Warehouse bucket contents (MinIO volume):"; docker run --rm -v lakehouse_minio-data:/data busybox find /data/warehouse -maxdepth 4 -type d | sort | head -30; } > $P/logs/storage-list.txt 2>&1
  scripts/test-all.sh > $P/logs/test-all.txt 2>&1 && echo "test-all green" || { echo "test-all FAILED"; exit 1; }
  cp $P/tests/pytest.txt $P/logs/pytest.txt; cp $P/tests/helm-lint.txt $P/logs/helm-lint.txt
  export SHOT_NETWORK=container:lakehouse-control-plane SHOT_ARGS="-e WAIT_UNTIL=load"
  scripts/shot.sh "http://localhost:30746/workflows/lakehouse" $P/screenshots/01-argo.png 6000
  SHOT_ARGS="" scripts/shot.sh "http://localhost:30030/d/lakehouse/lakehouse-ingest?kiosk&from=now-30m&to=now" $P/screenshots/02-grafana.png 8000
  SHOT_NETWORK=bridge SHOT_ARGS="" scripts/shot.sh "https://github.com/mini4141/lakehouse-data-platform/actions" $P/screenshots/03-ci.png 4000
  ;;
*) echo "phase2 is captured by scripts/capture-cloud.sh"; exit 1 ;;
esac
