#!/usr/bin/env bash
# Empty the demo data so a run starts from zero: Iceberg tables, the Kafka topic, the reporting tables.
source "$(dirname "$0")/common.sh"
load_env
kubectl -n lakehouse delete sparkapplication stream-orders --ignore-not-found --wait >/dev/null 2>&1 || true
"${COMPOSE[@]}" exec -T kafka /opt/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --delete --topic "$KAFKA_TOPIC" 2>/dev/null || true
sleep 3
"${COMPOSE[@]}" exec -T kafka /opt/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --create --if-not-exists \
  --topic "$KAFKA_TOPIC" --partitions 3 --replication-factor 1
trino_q 'DROP TABLE IF EXISTS iceberg.shop.orders' >/dev/null || true
trino_q 'DROP TABLE IF EXISTS iceberg.shop.order_items' >/dev/null || true
psql_report -c "TRUNCATE reporting.stg_daily_revenue, reporting.daily_revenue" >/dev/null
log "data reset"
