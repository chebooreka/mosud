-- Родионова К.М., ИНБО-20-23. Практическая работа 3, вариант 1.
-- Исходное отношение: olist.orders.
-- Предикат: доставлен и приобретён в I квартале 2018 года.
-- Полуоткрытый интервал включает любое время суток 31 марта.

-- Полные результаты трёх выражений хранятся во временных представлениях.
-- Ниже выводятся только их размеры и короткие образцы.

-- Задача: найти заказы, которые были доставлены и оформлены в I квартале 2018 года. В результате оставить только три поля: ID заказа, ID клиента и время покупки.
CREATE OR REPLACE TEMP VIEW lab03_original AS
SELECT DISTINCT order_id, customer_id, order_purchase_timestamp
FROM olist.orders
WHERE order_status = 'delivered'
  AND order_purchase_timestamp >= TIMESTAMP '2018-01-01'
  AND order_purchase_timestamp <  TIMESTAMP '2018-04-01';

CREATE OR REPLACE TEMP VIEW lab03_split_filter AS
SELECT DISTINCT q.order_id, q.customer_id, q.order_purchase_timestamp
FROM (
    SELECT order_id, customer_id, order_purchase_timestamp
    FROM olist.orders
    WHERE order_status = 'delivered'
) AS q
WHERE q.order_purchase_timestamp >= TIMESTAMP '2018-01-01'
  AND q.order_purchase_timestamp <  TIMESTAMP '2018-04-01';

CREATE OR REPLACE TEMP VIEW lab03_early_projection AS
-- Во внутренней проекции оставлен order_status, нужный для второго фильтра.
SELECT DISTINCT q.order_id, q.customer_id, q.order_purchase_timestamp
FROM (
    SELECT order_id, customer_id, order_purchase_timestamp, order_status
    FROM olist.orders
    WHERE order_purchase_timestamp >= TIMESTAMP '2018-01-01'
      AND order_purchase_timestamp <  TIMESTAMP '2018-04-01'
) AS q
WHERE q.order_status = 'delivered';

\echo '1. Исходное выражение: число строк и первые 10 заказов'
SELECT count(*) AS original_rows FROM lab03_original;
SELECT * FROM lab03_original ORDER BY order_id LIMIT 10;

\echo '2. Две последовательные выборки: число строк и первые 10 заказов'
SELECT count(*) AS split_rows FROM lab03_split_filter;
SELECT * FROM lab03_split_filter ORDER BY order_id LIMIT 10;

\echo '3. Ранняя проекция: число строк и первые 10 заказов'
SELECT count(*) AS early_projection_rows FROM lab03_early_projection;
SELECT * FROM lab03_early_projection ORDER BY order_id LIMIT 10;

\echo '4. Проверка эквивалентности полных множеств (ожидается 0, 0)'
SELECT
  (SELECT count(*) FROM (SELECT * FROM lab03_original EXCEPT SELECT * FROM lab03_split_filter) AS d)
    + (SELECT count(*) FROM (SELECT * FROM lab03_split_filter EXCEPT SELECT * FROM lab03_original) AS d)
      AS split_symmetric_difference,
  (SELECT count(*) FROM (SELECT * FROM lab03_original EXCEPT SELECT * FROM lab03_early_projection) AS d)
    + (SELECT count(*) FROM (SELECT * FROM lab03_early_projection EXCEPT SELECT * FROM lab03_original) AS d)
      AS projection_symmetric_difference;

\echo '5. SELECT против SELECT DISTINCT: проверка дубликатов'
WITH selected AS (
    SELECT order_id, customer_id, order_purchase_timestamp
    FROM olist.orders
    WHERE order_status = 'delivered'
      AND order_purchase_timestamp >= TIMESTAMP '2018-01-01'
      AND order_purchase_timestamp <  TIMESTAMP '2018-04-01'
)
SELECT count(*) AS select_rows,
       (SELECT count(*) FROM (SELECT DISTINCT * FROM selected) AS d) AS distinct_rows,
       count(*) - (SELECT count(*) FROM (SELECT DISTINCT * FROM selected) AS d) AS duplicates
FROM selected;
