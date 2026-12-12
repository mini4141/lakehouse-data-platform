"""Structured Streaming: Kafka topic -> Iceberg `orders` and `order_items`.

Runs until the topic has been idle for IDLE_EXIT_SECONDS after the first rows (or MAX_WAIT_SECONDS with no rows).
The checkpoint lives on the driver's local disk (see docs/DECISIONS.md).
"""
import os
import time

from common import env, kafka_options, log, main_guard, spark_session, table
from metrics import Listener, serve
from transforms import parse_events, to_order_items, to_orders

MAX_PER_TRIGGER = env("MAX_OFFSETS_PER_TRIGGER", "5000")
IDLE_EXIT = int(env("IDLE_EXIT_SECONDS", "45"))
MAX_WAIT = int(env("MAX_WAIT_SECONDS", "600"))


def write_batch(batch_df, batch_id):
    events = parse_events(batch_df).persist()
    n = events.count()
    to_orders(events).writeTo(table("orders")).append()
    to_order_items(events).writeTo(table("order_items")).append()
    events.unpersist()
    log("batch_written", batch_id=batch_id, rows=n)


def run():
    spark = spark_session("stream-orders")
    serve(int(env("METRICS_PORT", "8000")))
    listener = Listener()
    spark.streams.addListener(listener)

    raw = (
        spark.readStream.format("kafka")
        .options(**kafka_options())
        .option("startingOffsets", "earliest")
        .option("maxOffsetsPerTrigger", MAX_PER_TRIGGER)
        .option("failOnDataLoss", "false")
        .load()
    )
    query = (
        raw.writeStream.foreachBatch(write_batch)
        .option("checkpointLocation", os.environ.get("CHECKPOINT_DIR", "/tmp/checkpoint/orders"))
        .trigger(processingTime="5 seconds")
        .start()
    )
    started = time.time()
    while query.isActive:
        query.awaitTermination(5)
        now = time.time()
        if listener.last_rows_at and now - listener.last_rows_at > IDLE_EXIT:
            break
        if not listener.last_rows_at and now - started > MAX_WAIT:
            break
    query.stop()
    if listener.last_progress:
        log("final_progress", progress=listener.last_progress)
    total = spark.table(table("orders")).count()
    log("stream_finished", orders_rows=total)


if __name__ == "__main__":
    main_guard(run)
