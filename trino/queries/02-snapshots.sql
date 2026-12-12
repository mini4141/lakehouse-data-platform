SELECT snapshot_id, committed_at, operation,
       summary['total-records'] AS total_records, summary['total-data-files'] AS data_files
FROM iceberg.shop."orders$snapshots" ORDER BY committed_at
