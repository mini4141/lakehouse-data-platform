# Decisions

One line each: date, decision, reason.

- 2026-12-12 Spark image: `apache/spark:3.5.3-scala2.12-java17-python3-ubuntu` with the Iceberg, Kafka and PostgreSQL jars added at build time. It ships Python 3.10 (Ubuntu 22.04), not 3.12; the jobs use nothing newer than 3.10 and CI runs the tests inside this image so what is tested is what runs.
- 2026-12-12 Iceberg catalog: JDBC catalog with its state in PostgreSQL (`iceberg_catalog` database). Spark and Trino both speak it, so no REST catalog or Hive metastore is needed.
- 2026-12-12 Iceberg file IO: Iceberg's own `S3FileIO` (MinIO) and `ADLSFileIO` (ADLS Gen2, shared key) instead of Hadoop `s3a`/`abfss`, which keeps the image free of the Hadoop cloud connectors.
- 2026-12-12 MinIO: the upstream `minio/minio` images and binaries are no longer published (registry 404, download 410). Used the Chainguard build of MinIO (`chainguard/minio`, pinned by digest, version RELEASE.2026-12-10). A busybox init container creates the `warehouse` bucket directory.
- 2026-12-12 Streaming checkpoint is on the driver's local disk, not object storage: Spark's checkpoint code needs a Hadoop filesystem, and the Hadoop S3/ADLS connectors are left out (see above). A restarted job re-reads the topic from the start; the showcase runs the job once to completion.
- 2026-12-12 Streaming job exits after `IDLE_EXIT_SECONDS` without new rows, so the SparkApplication reaches COMPLETED and the demo is repeatable. Rows per minute reach Prometheus from a `StreamingQueryListener` through `prometheus_client` on port 8000 of the driver.
- 2026-12-12 Compaction and the load job run `spark-submit --master local[2]` inside Argo workflow pods (one pod, one Spark JVM); the long-running stream uses the Spark operator with a driver and an executor pod. Both run on Kubernetes, and a workflow pod is simpler to schedule on two small nodes.
- 2026-12-12 Snapshot expiry keeps a week of snapshots (`older_than` = 7 days, `retain_last` 5), so the time travel snapshots from the same demo run are still there after compaction.
- 2026-12-12 Event Hubs Standard (capacity 2), not Basic: the Kafka endpoint is not offered on Basic. Spark and the producer connect with SASL_SSL and the namespace connection string.
- 2026-12-12 AKS nodes `Standard_FX2ms_v2` (2 nodes): B- and D-series sizes are not offered in this subscription and region (checked with `az vm list-skus`).
- 2026-12-12 Argo Workflows chart 2.0.21 (Argo 4.1.7) and Spark operator chart 2.6.1; both pinned in `scripts/dev-up.sh`. The Spark operator chart's own service-account creation is off; `charts/lakehouse` creates the `spark` account.
- 2026-12-12 Local compose services join the existing `kind` Docker network, so pods in the kind cluster reach `kafka`, `minio` and `postgres` by name.
- 2026-12-12 Grafana dashboard and Prometheus config live in `charts/lakehouse/files/` (Helm can only read files inside the chart); there is no separate `observability/` folder.
- 2026-12-12 Argo "dry run": `kubectl --dry-run=server` against the installed CRDs for the templates and a Workflow that references one, plus `argo lint --offline` in CI.
- 2026-12-12 PostgreSQL Flexible Server `GP_Standard_D2s_v3`: the Burstable B1ms SKU the guardrails name is listed but fails with SkuNotAvailable in southeastasia for this subscription (seen in the first apply).
- 2026-12-12 Producer sends uncompressed: the Event Hubs Kafka endpoint rejects lz4 and gzip batches here (UNSUPPORTED_FOR_MESSAGE_FORMAT). 100,000 small events are about 20 MB.
- 2026-12-12 Spark pods reserve 250m CPU (still 1 task slot each): AKS add-ons already hold about half of each 2 vCPU node, so a 1 CPU driver could not be scheduled.
