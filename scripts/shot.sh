#!/usr/bin/env bash
# shot.sh <url> <out.png> [wait_ms] [width] [height]  - screenshot a URL from a Playwright container on the kind network.
source "$(dirname "$0")/common.sh"
OUT="$2"; mkdir -p "$(dirname "$OUT")"
docker run --rm --network "${SHOT_NETWORK:-kind}" ${SHOT_ARGS:-} -v "$ROOT_MOUNT/scripts:/scripts:ro" -v "$ROOT_MOUNT/$(dirname "$OUT"):/out" \
  mcr.microsoft.com/playwright/python:v1.49.1-noble bash -c \
  'pip install -q --disable-pip-version-check playwright==1.49.1 >/dev/null 2>&1 && python /scripts/screenshot.py "$@"' _ "$1" "/out/$(basename "$OUT")" "${@:3}"
