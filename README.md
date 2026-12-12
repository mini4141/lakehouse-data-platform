# Lakehouse Data Platform

[![ci](https://github.com/mini4141/lakehouse-data-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/mini4141/lakehouse-data-platform/actions/workflows/ci.yml)

A small lakehouse: order events stream from Kafka into Apache Iceberg tables with Spark Structured Streaming on Kubernetes, Argo Workflows compact the tables and load a PostgreSQL reporting schema that Flyway migrations and a PL/pgSQL procedure own, Trino queries Iceberg (including time travel) and Grafana shows job health.

The one provable behaviour: **100,000 events stream into Iceberg, a compaction run cuts the file count, a time travel query still returns the earlier snapshot, and a workflow fills the reporting table.** Evidence is in [`proof/README.md`](proof/README.md); the write-up is in [`docs/PORTFOLIO.md`](docs/PORTFOLIO.md).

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

| | Local | Azure |
|---|---|---|
| Stream | Kafka (compose) | Event Hubs (Kafka endpoint) |
| Object storage | MinIO | ADLS Gen2 |
| Database | PostgreSQL (compose) | PostgreSQL Flexible Server (private) |
| Cluster | kind | AKS (images from ACR) |
| Secrets | `.env` | Key Vault |

## Quickstart (local)

Needs Docker Desktop, kind, kubectl, Helm and a Bash shell.

```bash
scripts/dev-up.sh          # compose services, kind cluster, Spark operator, Argo, Prometheus, Grafana, tables
scripts/e2e.sh 100000      # the demo: stream, count, compact, time travel, load the report
scripts/test-all.sh        # every test layer
scripts/dev-down.sh        # remove containers, volumes, cluster and image
```

UIs while it runs: Argo `http://localhost:30746` and Grafana `http://localhost:30030` are NodePorts on the kind node (reach them from a container on the `kind` network, or `kubectl port-forward`), Trino `http://localhost:18080`, MinIO console `http://localhost:19001`.

## Layout

```
jobs/            PySpark: create tables, producer, streaming ingest, compaction, load
db/              Flyway migrations (V1-V3), PL/pgSQL procedure, SQL test
trino/           catalog templates and queries
charts/          Helm chart (SparkApplication, Argo templates, Prometheus, Grafana) and values for upstream charts
infra/           Terraform (azurerm)
scripts/         dev-up, e2e, test-all, deploy, destroy, verify-destroyed, capture-proof
tests/           pytest (transforms, compaction)
proof/           screenshots, logs, test reports
```

## Cloud (Azure)

```bash
az login
scripts/deploy.sh                                  # Terraform, image to ACR, Helm, Flyway
ENV_FILE=.local/cloud.env MODE=cloud IMAGE_REPO=<acr>.azurecr.io/lakehouse-spark IMAGE_TAG=1 scripts/e2e.sh
scripts/destroy.sh && scripts/verify-destroyed.sh  # never leave it running
```

The stack costs roughly 1 to 2 USD for a one to two hour session. Decisions and swaps are logged in [`docs/DECISIONS.md`](docs/DECISIONS.md); how AI tools were used is in [`docs/AI_USAGE.md`](docs/AI_USAGE.md).
