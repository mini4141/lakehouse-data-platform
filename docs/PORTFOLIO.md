# Lakehouse data platform: Kafka to Iceberg with Spark, Argo and PostgreSQL

## The problem

Analysts need tables they can trust, fed by event streams and by relational systems. Raw streams produce many small files, reports need a stable schema, and every step should be repeatable and observable. This project builds the whole path at small scale: order events stream through Kafka into Apache Iceberg tables on object storage with Spark, an Argo workflow compacts the files, Trino queries the tables (including time travel to an earlier snapshot), and a second workflow loads a PostgreSQL reporting schema owned by Flyway migrations and a PL/pgSQL procedure. The same code runs locally (Kafka, MinIO, PostgreSQL, kind) and on Azure (Event Hubs, ADLS Gen2, PostgreSQL Flexible Server, AKS), created and destroyed from Terraform.

Oracle sources are the usual migration origin for this kind of platform: the reporting schema and procedure are written so an Oracle report could be ported to PostgreSQL migrations and PL/pgSQL one table at a time. No Oracle system is part of this repository.

## Architecture

```mermaid
flowchart LR
  P[Producer] --> K[Kafka or Event Hubs]
  K --> SP[Spark streaming on K8s]
  SP --> IC[(Iceberg on MinIO or ADLS Gen2)]
  AW[Argo Workflows] --> CP[Compaction job]
  CP --> IC
  AW --> LD[Load job]
  IC --> LD
  LD --> PG[(PostgreSQL reporting)]
  FW[Flyway] --> PG
  TR[Trino] --> IC
  SP --> PR[Prometheus] --> GF[Grafana]
```

Iceberg's catalog is a JDBC catalog whose state lives in PostgreSQL, so Spark and Trino share one view of the tables without a metastore service.

## What it shows

| Requirement | Where it is done | Proof |
|---|---|---|
| Python data pipelines | `jobs/` (producer, ingest, compaction, load), `tests/` | `proof/phase1-local/logs/pytest.txt` |
| Spark batch and structured streaming | `jobs/stream_orders.py` on the Spark operator; `compact.py` and `load_report.py` as batch | `proof/phase1-local/logs/spark-stream.txt` |
| Iceberg tables and time travel | `jobs/create_tables.py`, `trino/queries/` | `proof/phase1-local/logs/iceberg-timetravel.txt` |
| Kafka streaming ingest | `jobs/produce_orders.py`, `scripts/produce.sh` | `proof/phase1-local/logs/kafka-lag.txt` |
| Kubernetes and Helm | `charts/lakehouse` plus pinned upstream charts | `proof/phase1-local/logs/helm-lint.txt` |
| Argo Workflows | `compact`, `load-report`, nightly `CronWorkflow` | `proof/phase1-local/screenshots/01-argo.png` |
| Terraform on Azure | `infra/` | `proof/phase2-cloud/resources.txt` |
| Flyway migrations | `db/migrations` | `proof/phase1-local/logs/flyway.txt` |
| PL/pgSQL and SQL tests | `refresh_daily_revenue()`, `db/tests/` | `proof/phase1-local/logs/pgsql-test.txt` |
| Object storage | MinIO locally, ADLS Gen2 in `infra/storage.tf` | `proof/phase1-local/logs/storage-list.txt` |
| CI for data and database code | `.github/workflows/ci.yml` | `proof/phase1-local/screenshots/03-ci.png` |
| Monitoring of data jobs | Prometheus and Grafana in the chart | `proof/phase1-local/screenshots/02-grafana.png` |

## Results

100,000 events went through the stream into `iceberg.shop.orders`, in 21 micro-batches that left 63 data files per table. The Argo compaction workflow rewrote each table into one file, and the snapshot list shows the extra `replace` snapshot. A Trino query `FOR VERSION AS OF` the first snapshot returned 4,999 rows while the current table has 100,000. The load workflow then wrote one row per day (8 days) to `reporting.daily_revenue`. The same run on Azure produced the same numbers.

![Argo workflows on AKS](../proof/phase2-cloud/screenshots/01-cloud-argo.png)

![Grafana during ingest on AKS](../proof/phase2-cloud/screenshots/02-cloud-grafana.png)

Local runs: [Argo](../proof/phase1-local/screenshots/01-argo.png), [Grafana](../proof/phase1-local/screenshots/02-grafana.png), [CI](../proof/phase1-local/screenshots/03-ci.png). Full index: [`proof/README.md`](../proof/README.md).

## What was hard

- **Registries and versions moved.** The upstream MinIO images and binaries are gone, so the local object store is a pinned Chainguard build; the Argo chart jumped to Argo 4 (the CronWorkflow `schedule` field became `schedules`, metrics moved to HTTPS) and the Spark image had to carry Iceberg, Kafka and PostgreSQL jars that match Spark 3.5.3.
- **Checkpoints without Hadoop connectors.** Iceberg writes through its own S3 and ADLS file IO, but Spark's streaming checkpoint needs a Hadoop filesystem. The checkpoint stays on the driver's disk and the job runs to completion, which is a documented trade-off.
- **Event Hubs is not quite Kafka.** The Kafka endpoint needs the Standard tier and rejected compressed batches, so the producer sends uncompressed.
- **Small clusters.** AKS add-ons take about half of each 2 vCPU node, so the Spark pods reserve 250m CPU. Burstable PostgreSQL and B-series VMs were not offered in the region; the SKUs used are in `docs/DECISIONS.md`.
- **Time travel versus expiry.** Snapshot expiry keeps a week of history, otherwise the compaction run would remove the snapshots the time travel query needs.

## Approximate cloud cost

The cloud stack lived for about 52 minutes (Terraform apply, deploy, one 100,000 event run, destroy). Two FX-series AKS nodes, a General Purpose PostgreSQL server, Event Hubs Standard (2 units), ACR Basic and a storage account came to roughly 1 to 2 USD. Everything was destroyed and checked with `scripts/verify-destroyed.sh` (`proof/phase3-destroy/verify-destroyed.txt`).

## Reproduce

```bash
scripts/dev-up.sh && scripts/e2e.sh 100000        # local
scripts/test-all.sh                                # every test layer
az login && scripts/deploy.sh                      # Azure: Terraform, image, Helm, Flyway
scripts/capture-cloud.sh                           # demo on AKS plus proof
scripts/destroy.sh && scripts/verify-destroyed.sh
```
