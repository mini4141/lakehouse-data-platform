# Progress

## Phase 0: scaffold
- [ ] Repo layout from SPECS section 4, README, PROGRESS, DECISIONS, .gitignore, .gitattributes, .env.example, CI workflow

## Stack coverage (SPECS section 2)
- [ ] Python data pipelines (`jobs/`) -> proof `logs/pytest.txt`
- [ ] Apache Spark batch and structured streaming (`jobs/stream_orders.py`) -> proof `logs/spark-stream.txt`
- [ ] Apache Iceberg tables and time travel (`jobs/`, `trino/`) -> proof `logs/iceberg-timetravel.txt`
- [ ] Kafka streaming ingest (`scripts/produce.sh`) -> proof `logs/kafka-lag.txt`
- [ ] Kubernetes and Helm (`charts/`) -> proof `logs/helm-lint.txt`
- [ ] Argo Workflows and GitOps style delivery (`charts/lakehouse/templates/workflows.yaml`) -> proof `screenshots/01-argo.png`
- [ ] Terraform on the cloud (`infra/`) -> proof `phase2-cloud/resources.txt`
- [ ] PostgreSQL schema migrations with Flyway (`db/migrations`) -> proof `logs/flyway.txt`
- [ ] PL/pgSQL procedures and SQL tests (`db/migrations/V2__refresh_daily_revenue.sql`, `db/tests/`) -> proof `logs/pgsql-test.txt`
- [ ] Object storage (ADLS Gen2, MinIO) (`infra/storage.tf`) -> proof `logs/storage-list.txt`
- [ ] CI/CD for database and data code (`.github/workflows`) -> proof `screenshots/03-ci.png`
- [ ] Monitoring of data jobs (`charts/lakehouse/files/`) -> proof `screenshots/02-grafana.png`

## Phase 1: local (SPECS section 9)
- [ ] `tests/`: pytest, Flyway and SQL test, workflow lint
- [ ] `logs/`: Spark stream, Iceberg time travel, Flyway, Kafka lag
- [ ] `screenshots/01-argo.png`, `02-grafana.png`, `03-ci.png`
- [ ] `scripts/test-all.sh` green, CI green on main, proof index complete

## Phase 2: cloud (SPECS section 10)
- [ ] `scripts/deploy.sh` ran: Terraform, images, Helm, Flyway, tables, events, compaction, load, Trino queries
- [ ] `screenshots/01-cloud-argo.png`, `02-cloud-grafana.png`
- [ ] `logs/cloud-stream.txt`, `resources.txt`

## Phase 3: destroy (SPECS section 11)
- [ ] `scripts/destroy.sh` ran
- [ ] `scripts/verify-destroyed.sh` exit 0, output in `proof/phase3-destroy/`

## Phase 4: write-up
- [ ] `docs/PORTFOLIO.md`, `README.md`, everything pushed
- [ ] Disk check passed (OPS-LOG)
