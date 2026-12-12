# AI usage

Claude Code wrote most of the code in this repository from the requirements in `SPECS.md`. Every part was run before it was kept:

- Jobs, migrations and charts were executed against the local stack (Kafka, MinIO, PostgreSQL, Trino, kind) and fixed from real error output (for example the MinIO bucket permissions and the Argo chart's changed values).
- Behaviour is covered by pytest with a local Spark session, a Flyway run on an empty database with a PL/pgSQL test, `helm lint`, a server-side dry run of the Argo workflows and a Trino time travel check. CI runs the cloud-free layers.
- Cloud resources came from Terraform only, were used for one short capture session and were destroyed and verified (`proof/phase3-destroy/`).
- Proof files are produced by scripts (`scripts/capture-proof.sh`), with account identifiers redacted.
