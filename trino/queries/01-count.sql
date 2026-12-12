SELECT count(*) AS orders, count(DISTINCT order_id) AS distinct_orders FROM iceberg.shop.orders
