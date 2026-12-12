"""Publish N synthetic order events to Kafka (or the Event Hubs Kafka endpoint)."""
import json
import random
import sys
import time
from datetime import datetime, timedelta, timezone

from confluent_kafka import Producer

from common import env, log

DAYS = 7
SKUS = [f"SKU-{n:03d}" for n in range(1, 41)]


def make_event(order_id, now, rng):
    items = [
        {"sku": rng.choice(SKUS), "qty": rng.randint(1, 4), "price": round(rng.uniform(2, 120), 2)}
        for _ in range(rng.randint(1, 3))
    ]
    ts = now - timedelta(days=rng.randrange(DAYS), seconds=rng.randrange(86400))
    return {
        "order_id": order_id,
        "customer_id": rng.randint(1, 5000),
        "total": round(sum(i["qty"] * i["price"] for i in items), 2),
        "ts": ts.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "items": items,
    }


def producer_config():
    conf = {"bootstrap.servers": env("KAFKA_BOOTSTRAP"), "linger.ms": 50, "compression.type": "none"}
    if env("KAFKA_SECURITY", "PLAINTEXT") == "SASL_SSL":
        conf.update({
            "security.protocol": "SASL_SSL",
            "sasl.mechanisms": "PLAIN",
            "sasl.username": "$ConnectionString",
            "sasl.password": env("KAFKA_SASL_PASSWORD"),
        })
    return conf


def main(count, start_id):
    rng = random.Random(42 + start_id)
    now = datetime.now(timezone.utc).replace(microsecond=0)
    topic = env("KAFKA_TOPIC", "orders")
    producer = Producer(producer_config())
    failed = []
    started = time.time()
    for n in range(count):
        event = make_event(start_id + n, now, rng)
        while True:
            try:
                producer.produce(topic, json.dumps(event).encode(), key=str(event["order_id"]).encode(),
                                 on_delivery=lambda err, _m: err and failed.append(str(err)))
                break
            except BufferError:
                producer.poll(0.5)
        producer.poll(0)
    producer.flush(120)
    log("produced", topic=topic, requested=count, failed=len(failed), seconds=round(time.time() - started, 1))
    if failed:
        raise SystemExit(f"{len(failed)} deliveries failed, first: {failed[0]}")


if __name__ == "__main__":
    main(int(sys.argv[1]) if len(sys.argv) > 1 else 1000, int(sys.argv[2]) if len(sys.argv) > 2 else 1)
