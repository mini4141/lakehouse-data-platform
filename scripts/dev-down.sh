#!/usr/bin/env bash
# Stop everything and remove this project's containers, volumes, kind cluster and images. Add --keep-images to skip images.
source "$(dirname "$0")/common.sh"
kind delete cluster --name "$CLUSTER" 2>/dev/null || true
"${COMPOSE[@]}" down -v --remove-orphans 2>/dev/null || docker compose -p lakehouse down -v --remove-orphans
if [ "${1:-}" != "--keep-images" ]; then
  docker rmi -f "$IMAGE" 2>/dev/null || true
fi
