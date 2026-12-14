-- Родионова К.М., ИНБО-20-23. Практическая работа 9, вариант 1.

-- В работе 9 решали вопрос: что будет, если сведения о возврате, заказе, клиенте, причине и товаре хранить в одной широкой таблице return_flat?

\pset pager off
CREATE SCHEMA IF NOT EXISTS lab;

CREATE TABLE IF NOT EXISTS lab.nf_1_customer (
    customer_id text NOT NULL,
    customer_city text,
    CONSTRAINT pk_nf_1_customer PRIMARY KEY (customer_id),
    CONSTRAINT fk_nf_1_customer_olist FOREIGN KEY (customer_id)
        REFERENCES olist.customers(customer_id)
);

CREATE TABLE IF NOT EXISTS lab.nf_1_order (
    order_id text NOT NULL,
    customer_id text NOT NULL,
    CONSTRAINT pk_nf_1_order PRIMARY KEY (order_id),
    CONSTRAINT fk_nf_1_order_olist FOREIGN KEY (order_id)
        REFERENCES olist.orders(order_id),
    CONSTRAINT fk_nf_1_order_customer FOREIGN KEY (customer_id)
        REFERENCES lab.nf_1_customer(customer_id)
);

CREATE TABLE IF NOT EXISTS lab.nf_1_reason (
    reason_code text NOT NULL,
    reason_name text NOT NULL,
    CONSTRAINT pk_nf_1_reason PRIMARY KEY (reason_code),
    CONSTRAINT uq_nf_1_reason_name UNIQUE (reason_name)
);

CREATE TABLE IF NOT EXISTS lab.nf_1_product (
    product_id text NOT NULL,
    category_name text,
    CONSTRAINT pk_nf_1_product PRIMARY KEY (product_id),
    CONSTRAINT fk_nf_1_product_olist FOREIGN KEY (product_id)
        REFERENCES olist.products(product_id)
);

CREATE TABLE IF NOT EXISTS lab.nf_1_return (
    return_id integer NOT NULL,
    order_id text NOT NULL,
    reason_code text NOT NULL,
    return_date date NOT NULL,
    CONSTRAINT pk_nf_1_return PRIMARY KEY (return_id),
    CONSTRAINT fk_nf_1_return_order FOREIGN KEY (order_id)
        REFERENCES lab.nf_1_order(order_id),
    CONSTRAINT fk_nf_1_return_reason FOREIGN KEY (reason_code)
        REFERENCES lab.nf_1_reason(reason_code)
);

CREATE TABLE IF NOT EXISTS lab.nf_1_return_item (
    return_id integer NOT NULL,
    product_id text NOT NULL,
    CONSTRAINT pk_nf_1_return_item PRIMARY KEY (return_id, product_id),
    CONSTRAINT fk_nf_1_item_return FOREIGN KEY (return_id)
        REFERENCES lab.nf_1_return(return_id),
    CONSTRAINT fk_nf_1_item_product FOREIGN KEY (product_id)
        REFERENCES lab.nf_1_product(product_id)
);

-- Пять учебных возвратов строятся на существующих заказах и товарах Olist.
-- Olist не содержит фактов о возвратах; эти строки не описывают реальные события.
CREATE OR REPLACE TEMP VIEW nf_1_fixture AS
WITH one_item_per_order AS (
    SELECT o.order_id, o.customer_id, c.customer_city,
           o.order_delivered_customer_date::date AS delivered_on,
           oi.product_id, p.product_category_name AS category_name
    FROM olist.orders AS o
    JOIN olist.customers AS c ON c.customer_id = o.customer_id
    JOIN LATERAL (
        SELECT product_id FROM olist.order_items AS oi
        WHERE oi.order_id = o.order_id
        ORDER BY order_item_id LIMIT 1
    ) AS oi ON true
    JOIN olist.products AS p ON p.product_id = oi.product_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
), five_products AS (
    SELECT DISTINCT ON (product_id)
           order_id, customer_id, customer_city, delivered_on,
           product_id, category_name
    FROM one_item_per_order
    ORDER BY product_id, order_id
    LIMIT 5
)
SELECT row_number() OVER (ORDER BY product_id)::integer AS n,
       order_id, customer_id, customer_city, delivered_on,
       product_id, category_name
FROM five_products;

INSERT INTO lab.nf_1_reason(reason_code, reason_name) VALUES
    ('DAMAGED', 'Повреждение'),
    ('WRONG_ITEM', 'Неверный товар'),
    ('SIZE', 'Не подошёл размер'),
    ('QUALITY', 'Не устроило качество'),
    ('OTHER', 'Другая причина')
ON CONFLICT (reason_code) DO NOTHING;

INSERT INTO lab.nf_1_customer(customer_id, customer_city)
SELECT DISTINCT customer_id, customer_city FROM nf_1_fixture
ON CONFLICT (customer_id) DO NOTHING;

INSERT INTO lab.nf_1_order(order_id, customer_id)
SELECT DISTINCT order_id, customer_id FROM nf_1_fixture
ON CONFLICT (order_id) DO NOTHING;

INSERT INTO lab.nf_1_product(product_id, category_name)
SELECT DISTINCT product_id, category_name FROM nf_1_fixture
ON CONFLICT (product_id) DO NOTHING;

INSERT INTO lab.nf_1_return(return_id, order_id, reason_code, return_date)
SELECT 900000 + n, order_id,
       (ARRAY['DAMAGED', 'WRONG_ITEM', 'SIZE', 'QUALITY', 'OTHER'])[n],
       delivered_on + 1
FROM nf_1_fixture
ON CONFLICT (return_id) DO NOTHING;

INSERT INTO lab.nf_1_return_item(return_id, product_id)
SELECT r.return_id, f.product_id
FROM nf_1_fixture AS f
JOIN lab.nf_1_return AS r ON r.return_id = 900000 + f.n AND r.order_id = f.order_id
ON CONFLICT (return_id, product_id) DO NOTHING;

\echo '1. Контроль учебных строк нормализованных таблиц'
SELECT (SELECT count(*) FROM lab.nf_1_customer) AS customers,
       (SELECT count(*) FROM lab.nf_1_order) AS orders,
       (SELECT count(*) FROM lab.nf_1_reason) AS reasons,
       (SELECT count(*) FROM lab.nf_1_product) AS products,
       (SELECT count(*) FROM lab.nf_1_return) AS returns,
       (SELECT count(*) FROM lab.nf_1_return_item) AS return_items;

\echo '2. Восстановление исходного return_flat для пяти учебных возвратов'
SELECT r.return_id, o.order_id, c.customer_id, c.customer_city,
       reason.reason_code, reason.reason_name,
       p.product_id, p.category_name, r.return_date
FROM lab.nf_1_return AS r
JOIN lab.nf_1_order AS o ON o.order_id = r.order_id
JOIN lab.nf_1_customer AS c ON c.customer_id = o.customer_id
JOIN lab.nf_1_reason AS reason ON reason.reason_code = r.reason_code
JOIN lab.nf_1_return_item AS ri ON ri.return_id = r.return_id
JOIN lab.nf_1_product AS p ON p.product_id = ri.product_id
WHERE r.return_id BETWEEN 900001 AND 900005
ORDER BY r.return_id, p.product_id;

\echo '3. Справочные значения хранятся по одному разу'
SELECT (SELECT count(*) FROM lab.nf_1_reason) AS reason_rows,
       (SELECT count(DISTINCT reason_code) FROM lab.nf_1_reason) AS distinct_reason_codes,
       (SELECT count(*) FROM lab.nf_1_product) AS product_rows,
       (SELECT count(DISTINCT product_id) FROM lab.nf_1_product) AS distinct_products,
       (SELECT count(*) FROM lab.nf_1_customer) AS customer_rows,
       (SELECT count(DISTINCT customer_id) FROM lab.nf_1_customer) AS distinct_customers;

\echo '4. Ключи и внешние ключи из pg_catalog'
SELECT c.relname AS table_name, con.conname AS constraint_name,
       con.contype AS type
FROM pg_constraint AS con
JOIN pg_class AS c ON c.oid = con.conrelid
JOIN pg_namespace AS ns ON ns.oid = c.relnamespace
WHERE ns.nspname = 'lab' AND c.relname LIKE 'nf_1_%'
ORDER BY c.relname, con.conname;
