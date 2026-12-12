import json
from decimal import Decimal

from transforms import daily_revenue, parse_events, to_order_items, to_orders

EVENTS = [
    {"order_id": 1, "customer_id": 7, "total": 30.5, "ts": "2026-12-01T10:00:00Z",
     "items": [{"sku": "A", "qty": 2, "price": 10.0}, {"sku": "B", "qty": 1, "price": 10.5}]},
    {"order_id": 2, "customer_id": 8, "total": 20.0, "ts": "2026-12-01T23:00:00Z", "items": [{"sku": "A", "qty": 1, "price": 20.0}]},
    {"order_id": 3, "customer_id": 9, "total": 5.25, "ts": "2026-12-02T01:00:00Z", "items": [{"sku": "C", "qty": 1, "price": 5.25}]},
]


def raw(spark, extra=()):
    rows = [(json.dumps(e).encode(),) for e in EVENTS] + [(b"not json",)] + list(extra)
    return spark.createDataFrame(rows, ["value"])


def test_parse_drops_bad_rows_and_types_orders(spark):
    orders = to_orders(parse_events(raw(spark)))
    assert orders.count() == 3
    assert orders.schema["total"].dataType.simpleString() == "decimal(12,2)"
    assert orders.schema["ts"].dataType.simpleString() == "timestamp"


def test_items_are_exploded(spark):
    items = to_order_items(parse_events(raw(spark)))
    assert items.count() == 4
    assert {r.sku for r in items.where("order_id = 1").collect()} == {"A", "B"}


def test_daily_revenue_has_one_row_per_day(spark):
    spark.conf.set("spark.sql.session.timeZone", "UTC")
    rows = daily_revenue(to_orders(parse_events(raw(spark)))).collect()
    assert [(str(r.day), r.orders, r.revenue) for r in rows] == [
        ("2026-12-01", 2, Decimal("50.50")),
        ("2026-12-02", 1, Decimal("5.25")),
    ]
