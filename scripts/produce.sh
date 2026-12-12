#!/usr/bin/env bash
# Publish N order events (default 100000) to the orders topic. Usage: produce.sh [N] [first_order_id]
source "$(dirname "$0")/common.sh"
N="${1:-100000}"; START="${2:-1}"
docker run --rm --network kind --env-file "${ENV_FILE:-.env}" -v "$ROOT_MOUNT/jobs:/opt/jobs:ro" -e PYTHONPATH=/opt/jobs \
  "$IMAGE" python3 /opt/jobs/produce_orders.py "$N" "$START"
