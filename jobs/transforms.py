"""Pure DataFrame transforms, unit tested with a local Spark session."""
from pyspark.sql import DataFrame, functions as F, types as T

ITEM = T.StructType([
    T.StructField("sku", T.StringType()),
    T.StructField("qty", T.IntegerType()),
    T.StructField("price", T.DoubleType()),
])
EVENT = T.StructType([
    T.StructField("order_id", T.LongType()),
    T.StructField("customer_id", T.LongType()),
    T.StructField("total", T.DoubleType()),
    T.StructField("ts", T.StringType()),
    T.StructField("items", T.ArrayType(ITEM)),
])


def parse_events(raw: DataFrame) -> DataFrame:
    """Kafka rows (value as bytes) to one typed row per order event."""
    return (
        raw.select(F.from_json(F.col("value").cast("string"), EVENT).alias("e"))
        .select("e.*")
        .where(F.col("order_id").isNotNull())
    )


def to_orders(events: DataFrame) -> DataFrame:
    return events.select(
        "order_id",
        "customer_id",
        F.col("total").cast("decimal(12,2)").alias("total"),
        F.to_timestamp("ts").alias("ts"),
    )


def to_order_items(events: DataFrame) -> DataFrame:
    return events.select("order_id", F.explode("items").alias("i")).select(
        "order_id",
        F.col("i.sku").alias("sku"),
        F.col("i.qty").alias("qty"),
        F.col("i.price").cast("decimal(10,2)").alias("price"),
    )


def daily_revenue(orders: DataFrame) -> DataFrame:
    """One row per UTC day: number of orders and revenue."""
    return (
        orders.groupBy(F.to_date("ts").alias("day"))
        .agg(F.count("*").alias("orders"), F.sum("total").cast("decimal(14,2)").alias("revenue"))
        .orderBy("day")
    )
