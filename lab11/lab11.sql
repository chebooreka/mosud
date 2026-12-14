-- Родионова К.М., ИНБО-20-23. Практическая работа 11, вариант 1 (SP).

-- В этой работе мы научились собирать удобные производные данные из исходных таблиц и обходить данные, устроенные как дерево.

\pset pager off
CREATE SCHEMA IF NOT EXISTS lab;

-- Обычное представление: ровно одна строка на заказ, включая заказы без позиций.
CREATE OR REPLACE VIEW lab.v_order_summary AS
SELECT o.order_id, o.order_purchase_timestamp, o.order_status,
       c.customer_state,
       count(oi.order_item_id) AS item_count,
       COALESCE(sum(COALESCE(oi.price, 0) + COALESCE(oi.freight_value, 0)), 0)::numeric(14,2)
           AS order_total
FROM olist.orders AS o
JOIN olist.customers AS c ON c.customer_id = o.customer_id
LEFT JOIN olist.order_items AS oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.order_purchase_timestamp, o.order_status, c.customer_state;

-- Материализованное представление содержит доставленные заказы по месяцам и штатам.
CREATE MATERIALIZED VIEW IF NOT EXISTS lab.mv_monthly_state_sales AS
SELECT date_trunc('month', order_purchase_timestamp)::date AS month,
       customer_state,
       count(*) AS order_count,
       sum(order_total)::numeric(16,2) AS sales_amount
FROM lab.v_order_summary
WHERE order_status = 'delivered'
  AND order_purchase_timestamp IS NOT NULL
GROUP BY 1, 2
WITH DATA;

-- Обычный REFRESH обновляет физически сохранённые результаты.
REFRESH MATERIALIZED VIEW lab.mv_monthly_state_sales;

\echo '1. Контроль одной строки на заказ'
SELECT (SELECT count(*) FROM olist.orders) AS source_orders,
       (SELECT count(*) FROM lab.v_order_summary) AS view_rows,
       (SELECT count(DISTINCT order_id) FROM lab.v_order_summary) AS unique_orders;
SELECT order_id, customer_state, item_count, order_total
FROM lab.v_order_summary ORDER BY order_id LIMIT 5;

\echo '2. Материализованное представление: число строк и первые 10'
SELECT count(*) AS month_state_rows FROM lab.mv_monthly_state_sales;
SELECT * FROM lab.mv_monthly_state_sales
ORDER BY month DESC, customer_state LIMIT 10;

\echo '3. Аналитический запрос с тремя именованными CTE'
WITH delivered_orders AS (
    SELECT order_id, order_purchase_timestamp, customer_state, order_total
    FROM lab.v_order_summary
    WHERE order_status = 'delivered' AND order_purchase_timestamp IS NOT NULL
), monthly AS (
    SELECT date_trunc('month', order_purchase_timestamp)::date AS month,
           customer_state, count(*) AS order_count,
           sum(order_total) AS sales_amount
    FROM delivered_orders
    GROUP BY 1, 2
), state_totals AS (
    SELECT customer_state, sum(sales_amount) AS total_sales
    FROM monthly GROUP BY customer_state
)
SELECT m.month, m.customer_state, m.order_count,
       round(m.sales_amount, 2) AS sales_amount,
       round(100.0 * m.sales_amount / NULLIF(st.total_sales, 0), 2) AS pct_of_state_sales
FROM monthly AS m
JOIN state_totals AS st ON st.customer_state = m.customer_state
ORDER BY m.month DESC, m.sales_amount DESC LIMIT 10;

CREATE TABLE IF NOT EXISTS lab.geo_tree (
    node_id text NOT NULL,
    parent_id text,
    node_type text NOT NULL,
    node_name text NOT NULL,
    CONSTRAINT pk_geo_tree PRIMARY KEY (node_id),
    CONSTRAINT fk_geo_tree_parent FOREIGN KEY (parent_id) REFERENCES lab.geo_tree(node_id),
    CONSTRAINT ck_geo_tree_type CHECK (node_type IN ('country', 'state', 'city'))
);

INSERT INTO lab.geo_tree(node_id, parent_id, node_type, node_name)
VALUES ('BR', NULL, 'country', 'Brazil')
ON CONFLICT (node_id) DO NOTHING;

INSERT INTO lab.geo_tree(node_id, parent_id, node_type, node_name)
SELECT 'ST:' || customer_state, 'BR', 'state', customer_state
FROM olist.customers
WHERE customer_state IS NOT NULL
GROUP BY customer_state
ON CONFLICT (node_id) DO NOTHING;

WITH city_counts AS (
    SELECT customer_state, customer_city, count(*) AS customer_count
    FROM olist.customers
    WHERE customer_state IS NOT NULL AND customer_city IS NOT NULL
    GROUP BY customer_state, customer_city
), ranked AS (
    SELECT customer_state, customer_city, customer_count,
           row_number() OVER (
               PARTITION BY customer_state
               ORDER BY customer_count DESC, customer_city
           ) AS rn
    FROM city_counts
)
INSERT INTO lab.geo_tree(node_id, parent_id, node_type, node_name)
SELECT 'CT:' || customer_state || ':' || customer_city,
       'ST:' || customer_state, 'city', customer_city
FROM ranked
WHERE rn <= 20
ON CONFLICT (node_id) DO NOTHING;

\echo '4. Размер иерархии BR → штат → город'
SELECT node_type, count(*) AS nodes
FROM lab.geo_tree GROUP BY node_type ORDER BY node_type;

\echo '5. Поддерево SP: базовая часть SP, рекурсивная часть добавляет детей'
WITH RECURSIVE subtree AS (
    SELECT node_id, parent_id, node_name, 0 AS depth,
           ARRAY[node_id] AS visited,
           node_name::text AS path
    FROM lab.geo_tree WHERE node_id = 'ST:SP'
    UNION ALL
    SELECT child.node_id, child.parent_id, child.node_name,
           parent.depth + 1, parent.visited || child.node_id,
           parent.path || ' / ' || child.node_name
    FROM lab.geo_tree AS child
    JOIN subtree AS parent ON child.parent_id = parent.node_id
    WHERE NOT child.node_id = ANY(parent.visited)
)
SELECT depth, node_id, path, node_name
FROM subtree ORDER BY path;

\echo '6. Цепочка предков первого city-node штата SP до BR'
WITH RECURSIVE ancestors AS (
    SELECT node_id, parent_id, node_name, 0 AS depth,
           ARRAY[node_id] AS visited,
           node_name::text AS path
    FROM lab.geo_tree
    WHERE node_id = (
        SELECT node_id FROM lab.geo_tree
        WHERE parent_id = 'ST:SP' AND node_type = 'city'
        ORDER BY node_id LIMIT 1
    )
    UNION ALL
    SELECT parent.node_id, parent.parent_id, parent.node_name,
           child.depth + 1, child.visited || parent.node_id,
           child.path || ' / ' || parent.node_name
    FROM lab.geo_tree AS parent
    JOIN ancestors AS child ON parent.node_id = child.parent_id
    WHERE NOT parent.node_id = ANY(child.visited)
)
SELECT depth, node_id, path, node_name
FROM ancestors ORDER BY depth;

\echo '7. Число потомков каждого state-node'
WITH RECURSIVE descendants AS (
    SELECT node_id AS root_id, node_id, 0 AS depth, ARRAY[node_id] AS visited
    FROM lab.geo_tree WHERE node_type = 'state'
    UNION ALL
    SELECT d.root_id, child.node_id, d.depth + 1,
           d.visited || child.node_id
    FROM descendants AS d
    JOIN lab.geo_tree AS child ON child.parent_id = d.node_id
    WHERE NOT child.node_id = ANY(d.visited)
)
SELECT root_id, count(*) FILTER (WHERE depth > 0) AS descendant_count
FROM descendants GROUP BY root_id ORDER BY root_id;

\echo '8. Дополнительно: цикл в копии и защита массивом visited'
CREATE TEMP TABLE geo_cycle AS
SELECT node_id, parent_id, node_type, node_name
FROM lab.geo_tree
WHERE node_id IN ('BR', 'ST:SP')
   OR node_id = (
       SELECT node_id FROM lab.geo_tree
       WHERE parent_id = 'ST:SP' AND node_type = 'city'
       ORDER BY node_id LIMIT 1
   );
UPDATE geo_cycle SET parent_id = (
    SELECT node_id FROM geo_cycle WHERE node_type = 'city' LIMIT 1
) WHERE node_id = 'BR';
WITH RECURSIVE cycle_walk AS (
    SELECT node_id, parent_id, 0 AS depth, ARRAY[node_id] AS visited
    FROM geo_cycle WHERE node_id = 'ST:SP'
    UNION ALL
    SELECT child.node_id, child.parent_id, w.depth + 1,
           w.visited || child.node_id
    FROM geo_cycle AS child
    JOIN cycle_walk AS w ON child.parent_id = w.node_id
    WHERE NOT child.node_id = ANY(w.visited)
)
SELECT node_id, depth, array_to_string(visited, ' → ') AS path
FROM cycle_walk ORDER BY depth;
