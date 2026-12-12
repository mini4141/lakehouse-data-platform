"""Create the Iceberg namespace and tables (idempotent)."""
from common import NAMESPACE, CATALOG, log, main_guard, spark_session, table


def run():
    spark = spark_session("create-tables")
    spark.sql(f"CREATE NAMESPACE IF NOT EXISTS {CATALOG}.{NAMESPACE}")
    spark.sql(
        f"""CREATE TABLE IF NOT EXISTS {table('orders')}
            (order_id BIGINT, customer_id BIGINT, total DECIMAL(12,2), ts TIMESTAMP)
            USING iceberg TBLPROPERTIES ('format-version'='2')"""
    )
    spark.sql(
        f"""CREATE TABLE IF NOT EXISTS {table('order_items')}
            (order_id BIGINT, sku STRING, qty INT, price DECIMAL(10,2))
            USING iceberg TBLPROPERTIES ('format-version'='2')"""
    )
    log("tables_ready", tables=[r.tableName for r in spark.sql(f"SHOW TABLES IN {CATALOG}.{NAMESPACE}").collect()])


if __name__ == "__main__":
    main_guard(run)
