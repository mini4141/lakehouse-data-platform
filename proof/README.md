# Proof index

Each artifact on one line, with what it proves. Everything is produced by `scripts/capture-proof.sh` (local) and `scripts/capture-cloud.sh` (Azure).

## Phase 1: local (Kafka, MinIO, PostgreSQL, Trino in compose; Spark operator, Argo, Prometheus, Grafana in kind)

| File | Proves |
|---|---|
| `phase1-local/logs/e2e-demo.txt` | The whole demo: 100,000 events produced, streamed into Iceberg by Spark on Kubernetes (21 micro-batches, 63 data files), counted by Trino, compacted by an Argo workflow (63 files to 1), time travel to the first snapshot (4,999 rows) and to the pre-compaction snapshot (100,000 rows), then the load workflow filling `daily_revenue` |
| `phase1-local/logs/spark-stream.txt` | Micro-batch log of the streaming driver (one JSON line per batch) |
| `phase1-local/logs/kafka-lag.txt` | Topic end offsets equal the offsets the stream processed: lag 0 |
| `phase1-local/logs/iceberg-timetravel.txt` | Snapshot list (append snapshots, then the `replace` snapshot from compaction) and the time travel test |
| `phase1-local/logs/flyway.txt` | Flyway `info`: migrations V1 to V3 applied |
| `phase1-local/logs/pgsql-test.txt` | Flyway on an empty database, then the PL/pgSQL test for `refresh_daily_revenue()` (4 ok lines) |
| `phase1-local/logs/storage-list.txt` | Iceberg data files in the object store after compaction |
| `phase1-local/logs/pytest.txt`, `helm-lint.txt`, `test-all.txt` | Unit tests (transforms, compaction), chart lint, full `scripts/test-all.sh` run |
| `phase1-local/tests/` | JUnit XML and logs of every test layer, including the server-side dry run of the Argo workflows |
| `phase1-local/screenshots/01-argo.png` | Argo UI: compaction and load workflows succeeded |
| `phase1-local/screenshots/02-grafana.png` | Grafana: rows per minute rising during ingest, 100 K rows, offset lag back to 0, workflows by status |
| `phase1-local/screenshots/03-ci.png` | GitHub Actions page for the repository (the list also shows the first run, which failed on a report-directory permission and was fixed in the next commit; the latest run is green) |

## Phase 2: Azure (AKS, Event Hubs, ADLS Gen2, PostgreSQL Flexible Server, ACR, Key Vault)

| File | Proves |
|---|---|
| `phase2-cloud/logs/cloud-stream.txt` | The same demo on AKS: 100,000 events through Event Hubs into Iceberg on ADLS Gen2, compaction 63 files to 1, time travel (4,999 rows at the first snapshot, 100,000 now), load workflow filling `daily_revenue` |
| `phase2-cloud/logs/spark-stream.txt` | Streaming driver micro-batch log on AKS |
| `phase2-cloud/tests/trino-timetravel.txt` | The Trino time travel test against the cloud tables |
| `phase2-cloud/resources.txt` | Deployed resources, nodes, pods and the ADLS data file after compaction (subscription id omitted) |
| `phase2-cloud/screenshots/01-cloud-argo.png` | Argo UI on AKS: both workflows succeeded |
| `phase2-cloud/screenshots/02-cloud-grafana.png` | Grafana on AKS: 100 K rows ingested, offset lag back to 0 |
| `phase2-cloud/logs/acr-build.txt` | `az acr build` was not available, so the image was pushed from the local build |

## Phase 3: destroy

| File | Proves |
|---|---|
| `phase3-destroy/verify-destroyed.txt` | Resource group gone, no AKS, Event Hubs, storage, PostgreSQL, ACR or Key Vault left (also none soft-deleted) |
