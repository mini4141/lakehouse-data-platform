-- pgTAP-style test in plain SQL (no extension needed): prints TAP lines, raises on the first failure.
\set ON_ERROR_STOP on
\pset tuples_only on
BEGIN;

CREATE TEMP TABLE tap (n int, ok boolean, descr text) ON COMMIT DROP;
TRUNCATE reporting.stg_daily_revenue, reporting.daily_revenue;

INSERT INTO reporting.stg_daily_revenue VALUES ('2026-01-01', 10, 100.00), ('2026-01-02', 5, 40.50);
CALL reporting.refresh_daily_revenue();
INSERT INTO tap SELECT 1, count(*) = 2, 'one row per staged day' FROM reporting.daily_revenue;
INSERT INTO tap SELECT 2, count(*) = 0, 'staging emptied' FROM reporting.stg_daily_revenue;

INSERT INTO reporting.stg_daily_revenue VALUES ('2026-01-02', 6, 55.00);
CALL reporting.refresh_daily_revenue();
INSERT INTO tap SELECT 3, orders = 6 AND revenue = 55.00, 're-run updates the existing day'
  FROM reporting.daily_revenue WHERE day = '2026-01-02';
INSERT INTO tap SELECT 4, count(*) = 2, 'still one row per day' FROM reporting.daily_revenue;

SELECT CASE WHEN ok THEN 'ok ' ELSE 'not ok ' END || n || ' - ' || descr FROM tap ORDER BY n;
SELECT '1..' || count(*) FROM tap;
DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM tap WHERE NOT ok) THEN RAISE EXCEPTION 'pgsql test failed'; END IF;
END $$;
ROLLBACK;
