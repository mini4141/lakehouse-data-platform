CREATE VIEW reporting.v_daily_revenue AS
SELECT day, orders, revenue, round(revenue / NULLIF(orders, 0), 2) AS avg_order_value
FROM reporting.daily_revenue
ORDER BY day;
