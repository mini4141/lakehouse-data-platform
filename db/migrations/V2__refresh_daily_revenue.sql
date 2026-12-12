-- Upserts the staged aggregates into the report table, then clears the staging table.
CREATE OR REPLACE PROCEDURE reporting.refresh_daily_revenue()
LANGUAGE plpgsql
AS $$
DECLARE
    staged integer;
BEGIN
    SELECT count(*) INTO staged FROM reporting.stg_daily_revenue;
    IF staged = 0 THEN
        RAISE NOTICE 'nothing staged, report left unchanged';
        RETURN;
    END IF;

    INSERT INTO reporting.daily_revenue AS d (day, orders, revenue)
    SELECT day, orders, revenue FROM reporting.stg_daily_revenue
    ON CONFLICT (day) DO UPDATE
        SET orders = EXCLUDED.orders, revenue = EXCLUDED.revenue, updated_at = now();

    TRUNCATE reporting.stg_daily_revenue;
    RAISE NOTICE 'refreshed % day(s)', staged;
END;
$$;
