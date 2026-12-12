"""Iceberg maintenance: compact small files, then expire old snapshots (keeps a week of history for time travel)."""
from common import CATALOG, NAMESPACE, log, main_guard, spark_session, table

TABLES = ("orders", "order_items")


def file_stats(spark, name):
    row = spark.sql(f"SELECT count(*) AS n, coalesce(sum(file_size_in_bytes), 0) AS bytes FROM {table(name)}.files").first()
    return {"files": row.n, "bytes": int(row.bytes)}


def compact_table(spark, name):
    """Rewrite small data files into larger ones; returns file counts before and after."""
    before = file_stats(spark, name)
    spark.sql(
        f"""CALL {CATALOG}.system.rewrite_data_files(
                table => '{NAMESPACE}.{name}',
                options => map('min-input-files', '2', 'target-file-size-bytes', '134217728'))"""
    ).show(truncate=False)
    week_ago = spark.sql("SELECT date_format(current_timestamp() - INTERVAL 7 DAYS, 'yyyy-MM-dd HH:mm:ss')").first()[0]
    spark.sql(
        f"""CALL {CATALOG}.system.expire_snapshots(
                table => '{NAMESPACE}.{name}', older_than => TIMESTAMP '{week_ago}', retain_last => 5)"""
    ).show(truncate=False)
    return {"table": name, "before": before, "after": file_stats(spark, name)}


def run():
    spark = spark_session("compact")
    for name in TABLES:
        log("compacted", **compact_table(spark, name))


if __name__ == "__main__":
    main_guard(run)
