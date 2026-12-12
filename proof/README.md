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
| `phase1-local/screenshots/03-ci.png` | GitHub Actions page for the repository (the first run failed on a report-directory permission and was fixed in the next commit) |
