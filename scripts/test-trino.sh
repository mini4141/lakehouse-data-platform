#!/usr/bin/env bash
# One Trino test: the earlier snapshot has fewer rows than the current table. Needs data (run scripts/e2e.sh first).
source "$(dirname "$0")/common.sh"
CUR="$(trino_q 'SELECT count(*) FROM iceberg.shop.orders' | tail -n 1 | tr -d '"')"
FIRST="$(trino_q 'SELECT snapshot_id FROM iceberg.shop."orders$snapshots" ORDER BY committed_at LIMIT 1' | tail -n 1 | tr -d '"')"
OLD="$(trino_q "SELECT count(*) FROM iceberg.shop.orders FOR VERSION AS OF $FIRST" | tail -n 1 | tr -d '"')"
echo "current=$CUR first_snapshot=$FIRST rows_at_first_snapshot=$OLD"
[ "$CUR" -gt 0 ] && [ "$OLD" -lt "$CUR" ] && echo "ok - time travel returns the earlier, smaller table" || { echo "not ok - time travel"; exit 1; }
