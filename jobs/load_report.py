"""Aggregate daily revenue from Iceberg into the PostgreSQL staging table; the PL/pgSQL procedure does the rest."""
from common import env, log, main_guard, spark_session, table
from transforms import daily_revenue


def run():
    spark = spark_session("load-report")
    daily = daily_revenue(spark.table(table("orders")))
    (
        daily.write.format("jdbc")
        .option("url", env("REPORT_JDBC_URL"))
        .option("dbtable", "reporting.stg_daily_revenue")
        .option("user", env("REPORT_JDBC_USER"))
        .option("password", env("REPORT_JDBC_PASSWORD"))
        .option("driver", "org.postgresql.Driver")
        .option("truncate", "true")
        .mode("overwrite")
        .save()
    )
    log("staged", days=daily.count())


if __name__ == "__main__":
    main_guard(run)
