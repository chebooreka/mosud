-- Родионова К.М., ИНБО-20-23. Практическая работа 6, вариант 1.
\pset pager off
-- Выручка = SUM(price) по всем позициям order_items продавца.
-- Продавцы без позиций имеют нулевую выручку и входят в среднее.

-- найти продавцов, чья выручка выше средней выручки продавца. Выручку каждого продавца мы определили как сумму price всех его позиций в order_items. Стоимость доставки в неё не включали.

CREATE OR REPLACE TEMP VIEW lab06_seller_totals AS
SELECT s.seller_id, COALESCE(sum(oi.price), 0)::numeric(14,2) AS revenue
FROM olist.sellers AS s
LEFT JOIN olist.order_items AS oi ON oi.seller_id = s.seller_id
GROUP BY s.seller_id;

CREATE OR REPLACE TEMP VIEW lab06_subquery AS
SELECT st.seller_id, st.revenue
FROM lab06_seller_totals AS st
WHERE EXISTS (
    SELECT 1 FROM olist.order_items AS oi
    WHERE oi.seller_id = st.seller_id
)
AND st.revenue > (SELECT avg(revenue) FROM lab06_seller_totals);

CREATE OR REPLACE TEMP VIEW lab06_join AS
WITH seller_totals AS (
    SELECT s.seller_id, COALESCE(sum(oi.price), 0)::numeric(14,2) AS revenue
    FROM olist.sellers AS s
    LEFT JOIN olist.order_items AS oi ON oi.seller_id = s.seller_id
    GROUP BY s.seller_id
), overall_mean AS (
    SELECT avg(revenue) AS mean_revenue FROM seller_totals
)
SELECT st.seller_id, st.revenue
FROM seller_totals AS st
JOIN (SELECT DISTINCT seller_id FROM olist.order_items) AS sold
  ON sold.seller_id = st.seller_id
CROSS JOIN overall_mean AS m
WHERE st.revenue > m.mean_revenue;

\echo '1. Скалярный подзапрос и коррелированный EXISTS: число и первые 10'
SELECT count(*) AS sellers_above_mean FROM lab06_subquery;
SELECT seller_id, revenue FROM lab06_subquery ORDER BY revenue DESC, seller_id LIMIT 10;

\echo '2. Альтернатива через CTE и JOIN: число продавцов и первые 10'
SELECT count(*) AS sellers_above_mean FROM lab06_join;
SELECT seller_id, revenue FROM lab06_join ORDER BY revenue DESC, seller_id LIMIT 10;

\echo '3. EXCEPT в обе стороны: ожидаются нули'
SELECT
  (SELECT count(*) FROM (SELECT * FROM lab06_subquery EXCEPT SELECT * FROM lab06_join) AS d)
    AS subquery_minus_join,
  (SELECT count(*) FROM (SELECT * FROM lab06_join EXCEPT SELECT * FROM lab06_subquery) AS d)
    AS join_minus_subquery;

\echo '4. Средняя выручка по всем продавцам'
SELECT round(avg(revenue), 2) AS mean_seller_revenue
FROM (
    SELECT s.seller_id, COALESCE(sum(oi.price), 0) AS revenue
    FROM olist.sellers AS s
    LEFT JOIN olist.order_items AS oi ON oi.seller_id = s.seller_id
    GROUP BY s.seller_id
) AS totals;

\echo '5. ANY: продавцы с выручкой выше хотя бы одного среднего по штату'
WITH seller_totals AS (
    SELECT s.seller_id, s.seller_state,
           COALESCE(sum(oi.price), 0) AS revenue
    FROM olist.sellers AS s
    LEFT JOIN olist.order_items AS oi ON oi.seller_id = s.seller_id
    GROUP BY s.seller_id, s.seller_state
), state_means AS (
    SELECT seller_state, avg(revenue) AS mean_revenue
    FROM seller_totals GROUP BY seller_state
)
SELECT count(*) AS sellers_above_any_state_mean
FROM seller_totals AS st
WHERE st.revenue > ANY (SELECT mean_revenue FROM state_means);
