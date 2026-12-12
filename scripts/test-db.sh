#!/usr/bin/env bash
# Flyway migrate against an empty database, then the PL/pgSQL test. Uses a throwaway database on the compose PostgreSQL.
source "$(dirname "$0")/common.sh"
load_env
DB=reporting_test
mkdir -p "$ROOT/proof/_tmp"
"${COMPOSE[@]}" exec -T postgres psql -U postgres -c "DROP DATABASE IF EXISTS $DB" -c "CREATE DATABASE $DB"
docker run --rm --network kind -v "$ROOT_MOUNT/db/migrations:/flyway/sql:ro" flyway/flyway:11.1 \
  -url="jdbc:postgresql://postgres:5432/$DB" -user=postgres -password="$PG_PASSWORD" -schemas=reporting migrate
"${COMPOSE[@]}" exec -T postgres psql -U postgres -d "$DB" -f - < db/tests/test_refresh_daily_revenue.sql
"${COMPOSE[@]}" exec -T postgres psql -U postgres -c "DROP DATABASE $DB"
rmdir "$ROOT/proof/_tmp" 2>/dev/null || true
