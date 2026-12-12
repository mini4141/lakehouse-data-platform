#!/usr/bin/env bash
# Create the Iceberg tables (idempotent). Events are published separately with scripts/produce.sh.
source "$(dirname "$0")/common.sh"
load_env
spark_local create_tables.py
