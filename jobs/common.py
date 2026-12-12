"""Shared Spark session setup. Every setting comes from environment variables (see .env.example)."""
import json
import os
import sys
import time


CATALOG = "lh"
NAMESPACE = "shop"


def env(name, default=None):
    value = os.environ.get(name, default)
    if value is None:
        raise SystemExit(f"missing environment variable {name}")
    return value


def log(event, **fields):
    """One JSON line on stdout."""
    print(json.dumps({"ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "event": event, **fields}), flush=True)


def catalog_conf():
    """Iceberg JDBC catalog (state in PostgreSQL) on S3-compatible storage or ADLS Gen2."""
    p = f"spark.sql.catalog.{CATALOG}"
    conf = {
        "spark.sql.extensions": "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions",
        p: "org.apache.iceberg.spark.SparkCatalog",
        f"{p}.catalog-impl": "org.apache.iceberg.jdbc.JdbcCatalog",
        f"{p}.uri": env("CATALOG_JDBC_URL"),
        f"{p}.jdbc.user": env("CATALOG_JDBC_USER"),
        f"{p}.jdbc.password": env("CATALOG_JDBC_PASSWORD"),
        f"{p}.warehouse": env("WAREHOUSE"),
    }
    if env("STORAGE_BACKEND", "s3") == "s3":
        conf.update({
            f"{p}.io-impl": "org.apache.iceberg.aws.s3.S3FileIO",
            f"{p}.s3.endpoint": env("S3_ENDPOINT"),
            f"{p}.s3.path-style-access": "true",
            f"{p}.s3.access-key-id": env("S3_ACCESS_KEY"),
            f"{p}.s3.secret-access-key": env("S3_SECRET_KEY"),
            f"{p}.client.region": "us-east-1",
        })
    else:
        conf.update({
            f"{p}.io-impl": "org.apache.iceberg.azure.adlsv2.ADLSFileIO",
            f"{p}.adls.auth.shared-key.account.name": env("ADLS_ACCOUNT"),
            f"{p}.adls.auth.shared-key.account.key": env("ADLS_KEY"),
        })
    return conf


def spark_session(app_name):
    from pyspark.sql import SparkSession  # imported here so the producer runs with plain python3

    builder = SparkSession.builder.appName(app_name)
    for key, value in catalog_conf().items():
        builder = builder.config(key, value)
    return builder.getOrCreate()


def kafka_options():
    """Kafka client options for the Spark source: plain locally, SASL_SSL against the Event Hubs Kafka endpoint."""
    opts = {"kafka.bootstrap.servers": env("KAFKA_BOOTSTRAP"), "subscribe": env("KAFKA_TOPIC", "orders")}
    if env("KAFKA_SECURITY", "PLAINTEXT") == "SASL_SSL":
        opts["kafka.security.protocol"] = "SASL_SSL"
        opts["kafka.sasl.mechanism"] = "PLAIN"
        opts["kafka.sasl.jaas.config"] = (
            "org.apache.kafka.common.security.plain.PlainLoginModule required "
            f'username="$ConnectionString" password="{env("KAFKA_SASL_PASSWORD")}";'
        )
    return opts


def table(name):
    return f"{CATALOG}.{NAMESPACE}.{name}"


def main_guard(fn):
    try:
        fn()
    except Exception as exc:  # surface the failure as a JSON line, then fail the pod
        log("job_failed", error=repr(exc))
        raise
    sys.stdout.flush()
