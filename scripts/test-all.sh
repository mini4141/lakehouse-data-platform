#!/usr/bin/env bash
# Every local test layer. Exits non-zero on the first failure. Reports go to proof/phase1-local/tests/.
source "$(dirname "$0")/common.sh"
load_env
OUT="${TEST_OUT:-proof/phase1-local/tests}"
mkdir -p "$OUT"

echo "== pytest (local Spark session) =="
docker run --rm -v "$ROOT_MOUNT/jobs:/opt/jobs:ro" -v "$ROOT_MOUNT/tests:/opt/tests:ro" -v "$ROOT_MOUNT/${OUT}:/out" \
  "$IMAGE" python3 -m pytest /opt/tests -q -p no:cacheprovider --junitxml=/out/pytest.xml | tee "$OUT/pytest.txt"

echo "== Flyway migrate on an empty database + PL/pgSQL test =="
scripts/test-db.sh 2>&1 | tee "$OUT/flyway.txt" | tail -12

echo "== helm lint =="
{ helm lint charts/lakehouse --set stream.enabled=true; } 2>&1 | tee "$OUT/helm-lint.txt"

echo "== Argo workflow templates: server-side dry run =="
if kubectl config current-context 2>/dev/null | grep -q "kind-$CLUSTER"; then
  {
    helm template lakehouse charts/lakehouse -n lakehouse --show-only templates/workflows.yaml | kubectl apply --dry-run=server -f -
    kubectl -n lakehouse create --dry-run=server -f - <<'YAML'
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: compact-
spec:
  workflowTemplateRef:
    name: compact
YAML
  } 2>&1 | tee "$OUT/argo-dryrun.txt"
else
  echo "no kind cluster, skipped (CI lints the templates with the argo CLI)"
fi

echo "== Trino time travel =="
scripts/test-trino.sh 2>&1 | tee "$OUT/trino-timetravel.txt"

echo "all test layers passed"
