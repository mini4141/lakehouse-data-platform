"""Download the jars that Spark needs for Iceberg, Kafka and PostgreSQL into /opt/spark/jars."""
import sys
import urllib.request

MAVEN = "https://repo1.maven.org/maven2"
ICEBERG = "1.7.1"
SPARK = "3.5.3"
JARS = [
    f"org/apache/iceberg/iceberg-spark-runtime-3.5_2.12/{ICEBERG}/iceberg-spark-runtime-3.5_2.12-{ICEBERG}.jar",
    f"org/apache/iceberg/iceberg-aws-bundle/{ICEBERG}/iceberg-aws-bundle-{ICEBERG}.jar",
    f"org/apache/iceberg/iceberg-azure-bundle/{ICEBERG}/iceberg-azure-bundle-{ICEBERG}.jar",
    f"org/apache/spark/spark-sql-kafka-0-10_2.12/{SPARK}/spark-sql-kafka-0-10_2.12-{SPARK}.jar",
    f"org/apache/spark/spark-token-provider-kafka-0-10_2.12/{SPARK}/spark-token-provider-kafka-0-10_2.12-{SPARK}.jar",
    "org/apache/kafka/kafka-clients/3.4.1/kafka-clients-3.4.1.jar",
    "org/apache/commons/commons-pool2/2.11.1/commons-pool2-2.11.1.jar",
    "org/postgresql/postgresql/42.7.4/postgresql-42.7.4.jar",
]

dest = sys.argv[1]
for path in JARS:
    name = path.rsplit("/", 1)[1]
    print("fetch", name, flush=True)
    urllib.request.urlretrieve(f"{MAVEN}/{path}", f"{dest}/{name}")
