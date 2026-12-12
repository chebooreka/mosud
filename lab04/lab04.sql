-- Родионова К.М., ИНБО-20-23. Практическая работа 4, вариант 1.
\pset pager off
-- Доставка по штатам: фактическая и плановая даты, среднее опоздание.
-- customer_id: customers 1:N orders; order_id: orders 1:N order_items.

\echo '1. Основной запрос: одна строка на штат'
WITH item_per_order AS (
    SELECT order_id, count(*) AS item_count,
           sum(COALESCE(freight_value, 0)) AS freight_total
    FROM olist.order_items
    GROUP BY order_id
), order_delivery AS (
    SELECT c.customer_state, o.order_id, i.item_count, i.freight_total,
           o.order_delivered_customer_date AS actual_date,
           o.order_estimated_delivery_date AS planned_date,
           EXTRACT(EPOCH FROM (o.order_delivered_customer_date - o.order_estimated_delivery_date)) / 86400.0 AS delay_days
    FROM olist.customers AS c
    JOIN olist.orders AS o ON o.customer_id = c.customer_id
    LEFT JOIN item_per_order AS i ON i.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
)
SELECT customer_state,
       count(*) AS delivered_orders,
       count(*) FILTER (WHERE actual_date > planned_date) AS late_orders,
       round(avg(delay_days)::numeric, 2) AS mean_delay_days,
       sum(COALESCE(item_count, 0)) AS items,
       round(sum(COALESCE(freight_total, 0)), 2) AS freight_total
FROM order_delivery
GROUP BY customer_state
ORDER BY customer_state;

\echo '2. LEFT JOIN: все заказы, включая заказы без отзывов'
WITH review_per_order AS (
    SELECT order_id, count(*) AS review_count
    FROM olist.order_reviews GROUP BY order_id
)
SELECT o.order_id, c.customer_state,
       COALESCE(r.review_count, 0) AS review_count
FROM olist.customers AS c
JOIN olist.orders AS o ON o.customer_id = c.customer_id
LEFT JOIN review_per_order AS r ON r.order_id = o.order_id
ORDER BY review_count, o.order_id
LIMIT 30;

\echo '3. Антисоединение: число заказов без отзывов'
SELECT count(*) AS orders_without_reviews
FROM olist.orders AS o
WHERE NOT EXISTS (
    SELECT 1 FROM olist.order_reviews AS r WHERE r.order_id = o.order_id
);

\echo '4. Ошибочный JOIN: позиции x платежи внутри каждого заказа'
-- Обе дочерние таблицы имеют кратность 1:N относительно orders.
-- Для заказа с m позициями и n платежами получается m*n строк.
SELECT count(*) AS joined_rows,
       round(sum(oi.freight_value), 2) AS wrong_freight_sum,
       round(sum(op.payment_value), 2) AS wrong_payment_sum
FROM olist.orders AS o
JOIN olist.order_items AS oi ON oi.order_id = o.order_id
JOIN olist.order_payments AS op ON op.order_id = o.order_id
WHERE o.order_status = 'delivered';

\echo '5. Исправление: предварительная агрегация до одной строки на заказ'
WITH items AS (
    SELECT order_id, count(*) AS item_count,
           sum(freight_value) AS freight_sum
    FROM olist.order_items GROUP BY order_id
), payments AS (
    SELECT order_id, count(*) AS payment_count,
           sum(payment_value) AS payment_sum
    FROM olist.order_payments GROUP BY order_id
)
SELECT count(*) AS orders_with_items_and_payments,
       sum(i.item_count) AS item_rows,
       sum(p.payment_count) AS payment_rows,
       round(sum(i.freight_sum), 2) AS correct_freight_sum,
       round(sum(p.payment_sum), 2) AS correct_payment_sum
FROM olist.orders AS o
JOIN items AS i ON i.order_id = o.order_id
JOIN payments AS p ON p.order_id = o.order_id
WHERE o.order_status = 'delivered';

\echo '6. По заказам: величина размножения и завышения сумм'
SELECT o.order_id, i.item_count, p.payment_count,
       i.item_count * p.payment_count AS erroneous_join_rows,
       i.freight_sum AS correct_freight,
       i.freight_sum * p.payment_count AS wrong_freight,
       p.payment_sum AS correct_payment,
       p.payment_sum * i.item_count AS wrong_payment
FROM olist.orders AS o
JOIN (
    SELECT order_id, count(*) AS item_count, sum(freight_value) AS freight_sum
    FROM olist.order_items
    GROUP BY order_id
) AS i ON i.order_id = o.order_id
JOIN (
    SELECT order_id, count(*) AS payment_count, sum(payment_value) AS payment_sum
    FROM olist.order_payments
    GROUP BY order_id
) AS p ON p.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND i.item_count > 1
  AND p.payment_count > 1
ORDER BY erroneous_join_rows DESC, o.order_id
LIMIT 10;
