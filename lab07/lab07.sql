-- Родионова К.М., ИНБО-20-23. Практическая работа 7.
\pset pager off

-- понять, как SQL работает с отсутствующими значениями.

\echo '1a. NULL по потенциально необязательным столбцам orders'
SELECT count(*) AS total_rows,
       count(*) FILTER (WHERE order_status IS NULL) AS null_status,
       count(*) FILTER (WHERE order_purchase_timestamp IS NULL) AS null_purchase,
       count(*) FILTER (WHERE order_approved_at IS NULL) AS null_approved,
       count(*) FILTER (WHERE order_delivered_carrier_date IS NULL) AS null_carrier,
       count(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS null_customer_delivery,
       count(*) FILTER (WHERE order_estimated_delivery_date IS NULL) AS null_estimated
FROM olist.orders;

\echo '1b. NULL по потенциально необязательным столбцам products'
SELECT count(*) AS total_rows,
       count(*) FILTER (WHERE product_category_name IS NULL) AS null_category,
       count(*) FILTER (WHERE product_name_lenght IS NULL) AS null_name_length,
       count(*) FILTER (WHERE product_description_lenght IS NULL) AS null_description_length,
       count(*) FILTER (WHERE product_photos_qty IS NULL) AS null_photos,
       count(*) FILTER (WHERE product_weight_g IS NULL) AS null_weight,
       count(*) FILTER (WHERE product_length_cm IS NULL) AS null_length,
       count(*) FILTER (WHERE product_height_cm IS NULL) AS null_height,
       count(*) FILTER (WHERE product_width_cm IS NULL) AS null_width
FROM olist.products;

\echo '1c. NULL по потенциально необязательным столбцам order_reviews'
SELECT count(*) AS total_rows,
       count(*) FILTER (WHERE review_score IS NULL) AS null_score,
       count(*) FILTER (WHERE review_comment_title IS NULL) AS null_title,
       count(*) FILTER (WHERE review_comment_message IS NULL) AS null_message,
       count(*) FILTER (WHERE review_creation_date IS NULL) AS null_created,
       count(*) FILTER (WHERE review_answer_timestamp IS NULL) AS null_answered
FROM olist.order_reviews;

\echo '2. COUNT(*) включает строки без даты, COUNT(date) их исключает'
SELECT count(*) AS all_orders,
       count(order_delivered_customer_date) AS with_delivery_date,
       count(*) - count(order_delivered_customer_date) AS without_delivery_date
FROM olist.orders;

\echo '3. = NULL и <> NULL дают UNKNOWN; IS NULL и IS NOT NULL работают'
SELECT count(*) FILTER (WHERE order_delivered_customer_date = NULL) AS wrong_equal_null,
       count(*) FILTER (WHERE order_delivered_customer_date <> NULL) AS wrong_not_equal_null,
       count(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS correct_is_null,
       count(*) FILTER (WHERE order_delivered_customer_date IS NOT NULL) AS correct_is_not_null
FROM olist.orders;

\echo '4. IS DISTINCT FROM возвращает TRUE/FALSE даже при NULL'
SELECT left_value, right_value,
       left_value = right_value AS ordinary_equal,
       left_value IS DISTINCT FROM right_value AS is_distinct
FROM (VALUES
    (NULL::text, NULL::text),
    (NULL::text, 'x'::text),
    ('x'::text, 'x'::text),
    ('x'::text, 'y'::text)
) AS v(left_value, right_value);

\echo '5. NOT IN с NULL против NOT EXISTS'
CREATE TEMP TABLE IF NOT EXISTS temp_ids (id text);
TRUNCATE temp_ids;
INSERT INTO temp_ids(id)
SELECT order_id FROM olist.orders ORDER BY order_id LIMIT 1;
INSERT INTO temp_ids(id) VALUES (NULL);
SELECT (SELECT count(*) FROM temp_ids) AS temp_rows,
       (SELECT count(*) FROM olist.orders WHERE order_id NOT IN (SELECT id FROM temp_ids)) AS not_in_rows,
       (SELECT count(*) FROM olist.orders AS o
        WHERE NOT EXISTS (SELECT 1 FROM temp_ids AS t WHERE t.id = o.order_id)) AS not_exists_rows,
       (SELECT count(*) FROM olist.orders
        WHERE order_id NOT IN (SELECT id FROM temp_ids WHERE id IS NOT NULL)) AS not_in_filtered_rows;

\echo '6. Предикат review_score >= 4 в ON и в WHERE'
SELECT 'filter_in_on' AS variant,
       count(DISTINCT o.order_id) AS distinct_orders,
       count(*) AS joined_rows
FROM olist.orders AS o
LEFT JOIN olist.order_reviews AS r
  ON r.order_id = o.order_id AND r.review_score >= 4
UNION ALL
SELECT 'filter_in_where',
       count(DISTINCT o.order_id), count(*)
FROM olist.orders AS o
LEFT JOIN olist.order_reviews AS r ON r.order_id = o.order_id
WHERE r.review_score >= 4;

\echo '7a. COALESCE: заменяем отсутствующий текст комментария'
SELECT review_id,
       COALESCE(review_comment_message, '[нет комментария]') AS comment_text
FROM olist.order_reviews
ORDER BY review_id LIMIT 10;

\echo '7b. NULLIF: безопасное деление на нулевой знаменатель'
SELECT count(*) FILTER (WHERE customer_state = 'ZZ') AS nonexistent_state_rows,
       count(*) FILTER (WHERE customer_state = 'ZZ' AND customer_city IS NOT NULL)::numeric
       / NULLIF(count(*) FILTER (WHERE customer_state = 'ZZ'), 0) AS city_share_or_null
FROM olist.customers;

\echo '8. Мини-профиль качества данных, проценты'
SELECT 'orders_without_actual_delivery' AS metric,
       count(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS missing_rows,
       count(*) AS total_rows,
       round(100.0 * count(*) FILTER (WHERE order_delivered_customer_date IS NULL)
             / NULLIF(count(*), 0), 2) AS missing_pct
FROM olist.orders
UNION ALL
SELECT 'products_without_category',
       count(*) FILTER (WHERE product_category_name IS NULL), count(*),
       round(100.0 * count(*) FILTER (WHERE product_category_name IS NULL)
             / NULLIF(count(*), 0), 2)
FROM olist.products
UNION ALL
SELECT 'reviews_without_message',
       count(*) FILTER (WHERE review_comment_message IS NULL), count(*),
       round(100.0 * count(*) FILTER (WHERE review_comment_message IS NULL)
             / NULLIF(count(*), 0), 2)
FROM olist.order_reviews;
