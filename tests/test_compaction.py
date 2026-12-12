from compact import compact_table


def test_compaction_reduces_file_count(spark):
    spark.sql("CREATE NAMESPACE IF NOT EXISTS lh.shop")
    spark.sql("CREATE TABLE lh.shop.orders (order_id BIGINT, customer_id BIGINT, total DECIMAL(12,2), ts TIMESTAMP) USING iceberg")
    for n in range(6):  # six small appends = six small files
        spark.sql(f"INSERT INTO lh.shop.orders VALUES ({n}, 1, 10.00, TIMESTAMP '2026-12-01 10:00:00')")
    result = compact_table(spark, "orders")
    assert result["before"]["files"] == 6
    assert result["after"]["files"] < result["before"]["files"]
    assert spark.table("lh.shop.orders").count() == 6
