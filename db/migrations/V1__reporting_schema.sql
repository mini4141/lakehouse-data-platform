CREATE SCHEMA IF NOT EXISTS reporting;

-- Written by the Spark load job, emptied by refresh_daily_revenue().
CREATE TABLE reporting.stg_daily_revenue (
    day     date           NOT NULL,
    orders  bigint         NOT NULL,
    revenue numeric(14, 2) NOT NULL
);

CREATE TABLE reporting.daily_revenue (
    day        date PRIMARY KEY,
    orders     bigint         NOT NULL,
    revenue    numeric(14, 2) NOT NULL,
    updated_at timestamptz    NOT NULL DEFAULT now()
);
