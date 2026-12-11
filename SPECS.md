# SPECS.md: Lakehouse Data Platform

## 1. Summary

A small lakehouse. Order events stream from Kafka into Iceberg tables with Spark on Kubernetes. Argo Workflows run compaction and a batch job that aggregates daily revenue into a PostgreSQL reporting schema managed by Flyway migrations and PL/pgSQL procedures. Trino queries Iceberg including time travel, and Grafana shows job health.

**Demo story:**
1. Start the platform and create the tables.
2. Publish 100,000 events; watch Spark write micro-batches.
3. Query the table with Trino and count rows.
4. Run the Argo compaction workflow and show fewer, larger files.
5. Run a time travel query for the earlier snapshot.
6. Run Flyway and `refresh_daily_revenue()` and show the report table.

## 2. Requirement coverage matrix

Each row is a requirement found in the mapped jobs, in generic words (no company names). `Covered by` points to code or config. `Proof` points to a file in `proof/`.

| Requirement | Covered by | Proof |
|---|---|---|
| Python data pipelines | `jobs/` | `logs/pytest.txt` |
| Apache Spark batch and structured streaming | `jobs/stream_orders.py` | `logs/spark-stream.txt` |
| Apache Iceberg tables and time travel | `jobs/`, `trino/` | `logs/iceberg-timetravel.txt` |
| Kafka streaming ingest | `scripts/produce.sh` | `logs/kafka-lag.txt` |
| Kubernetes and Helm | `charts/` | `logs/helm-lint.txt` |
| Argo Workflows and GitOps style delivery | `workflows/` | `screenshots/01-argo.png` |
| Terraform on the cloud | `infra/` | `phase2-cloud/resources.txt` |
| PostgreSQL schema migrations with Flyway | `db/migrations` | `logs/flyway.txt` |
| PL/pgSQL procedures and SQL tests | `db/procs` | `logs/pgsql-test.txt` |
| Object storage (ADLS Gen2, MinIO) | `infra/storage.tf` | `logs/storage-list.txt` |
| CI/CD for database and data code | `.github/workflows` | `screenshots/03-ci.png` |
| Monitoring of data jobs | `observability/` | `screenshots/02-grafana.png` |

Mapped jobs (internal, kept out of the repo): 3, 4, 42, 56. Headline items: Spark, Iceberg, Kafka streaming, Kubernetes, Argo, Terraform, PostgreSQL with Flyway and PL/pgSQL, Python.

## 3. Architecture

```mermaid
flowchart LR
  P[Producer] --> K[Kafka or Event Hubs]
  K --> SP[Spark streaming on K8s]
  SP --> IC[(Iceberg on object storage)]
  AW[Argo Workflows] --> CP[Compaction job]
  CP --> IC
  AW --> LD[Load job]
  IC --> LD
  LD --> PG[(PostgreSQL reporting)]
  FW[Flyway] --> PG
  TR[Trino] --> IC
  SP --> PR[Prometheus] --> GF[Grafana]
```

## 4. Repository layout

```
jobs/           PySpark streaming, compaction, load
workflows/      Argo Workflow templates
db/             Flyway migrations, PL/pgSQL procs, tests
trino/          catalog config and queries
charts/         Helm (Spark operator, Argo, Trino)
observability/  dashboards
infra/          Terraform
scripts/  docs/  tests/  proof/
```

## 5. Features (end-to-end)

### F1: Streaming ingest
- `produce.sh N` publishes N order events; `stream_orders.py` writes Iceberg `orders`.
- **Accept:** 100,000 events produce 100,000 rows.

### F2: Compaction
- An Argo workflow runs Iceberg compaction and snapshot expiry.
- **Accept:** the file count drops after the run.

### F3: Time travel query
- Trino reads the table as of an earlier snapshot.
- **Accept:** the earlier count differs from the current one.

### F4: Reporting schema
- Flyway migrations create `daily_revenue`; `refresh_daily_revenue()` aggregates from a load job.
- **Accept:** the report table has one row per day.

### F5: Job monitoring
- Spark and workflow metrics go to Prometheus; a Grafana dashboard shows rows per minute.
- **Accept:** the dashboard shows the stream rising during F1.

## 6. Data model

- Iceberg `orders(order_id, customer_id, total, ts)` and `order_items(order_id, sku, qty, price)`
- PostgreSQL `daily_revenue(day, orders, revenue)`

## 7. Interfaces

- **Kafka topic:** `orders`
- **Trino:** `SELECT` over `iceberg.shop.orders`, `FOR VERSION AS OF`
- **Argo:** workflow templates `compact`, `load-report`
- **SQL:** `CALL refresh_daily_revenue()`

## 8. Test plan

| Layer | Test |
|---|---|
| Unit | pytest with a local Spark session |
| Migration | Flyway on an empty database, then the SQL test |
| Workflow | Argo lint and one dry run |
| Query | Trino time travel test |
| Chart | `helm lint` |

## 9. Phase 1: Local

Docker Compose runs Kafka, MinIO, PostgreSQL, Trino and Flyway; a kind cluster runs the Spark operator, Argo Workflows and the Helm chart. Local stand-ins: MinIO for ADLS Gen2, Kafka for Event Hubs.

- [ ] `tests/`: pytest, Flyway and SQL test, workflow lint
- [ ] `logs/`: Spark stream, Iceberg time travel, Flyway, Kafka lag
- [ ] `screenshots/01-argo.png`, `02-grafana.png`, `03-ci.png`

## 10. Phase 2: Cloud (Azure)

| Local | Azure |
|---|---|
| Kafka | Event Hubs (Kafka endpoint) |
| MinIO | ADLS Gen2 storage account |
| PostgreSQL | Azure Database for PostgreSQL Flexible Server |
| kind | AKS |
| local registry | ACR |

`scripts/deploy.sh`:
1. `terraform apply` creates the group, AKS, ACR, Event Hubs, storage account, Postgres and Key Vault.
2. Build and push images; install the Spark operator, Argo and Trino with Helm.
3. Run Flyway and create the Iceberg tables.
4. Publish events, run compaction and the load workflow, run the Trino queries.

- [ ] `screenshots/01-cloud-argo.png`, `02-cloud-grafana.png`
- [ ] `logs/cloud-stream.txt`, `resources.txt`

## 11. Phase 3: Destroy

`destroy.sh` deletes Argo workflows and Spark applications, empties ACR and the storage containers, then deletes the resource group. `verify-destroyed.sh` checks for no AKS, Event Hubs, storage accounts, Postgres or ACR.

## 12. Out of scope

No Delta Lake, no Oracle, no data catalog UI, no governance tooling.
