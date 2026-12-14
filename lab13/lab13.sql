-- Родионова К.М., ИНБО-20-23. Практическая работа 13, вариант 1.
-- Цель: проверить по EXPLAIN ANALYZE, когда B-tree индекс ускоряет поиск
-- заказов по дате, и сравнить составной и частичный индексы.
-- Все созданные здесь индексы удаляются в конце. PK-индексы не затрагиваются.
\pset pager off

-- Блок 0. Убираем только индексы этой лабораторной от прежнего запуска.
-- Прочие индексы перечислены ниже: их нельзя удалять без проверки владельца.
DROP INDEX IF EXISTS olist.idx_lab13_orders_ts_status;
DROP INDEX IF EXISTS olist.idx_lab13_orders_delivered_ts;
\echo '0. Индексы таблицы orders перед опытом'
SELECT indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'olist' AND tablename = 'orders'
ORDER BY indexname;

-- Блок 1. Проверяем, что условие за 31 марта 2018 года даёт
-- небольшой, но ненулевой набор доставленных заказов.
\echo '1. Число подходящих заказов и доля таблицы'
SELECT count(*) AS matching_orders,
       round(100.0 * count(*) / NULLIF((SELECT count(*) FROM olist.orders), 0), 3)
           AS pct_of_orders
FROM olist.orders
WHERE order_purchase_timestamp >= TIMESTAMP '2018-03-31'
  AND order_purchase_timestamp <  TIMESTAMP '2018-04-01'
  AND order_status = 'delivered';

-- Блок 2. Снимаем исходный план. В плане записываем тип Scan,
-- estimated/actual rows, actual time, Execution Time и shared buffers.
\echo '2. План до индекса'
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_purchase_timestamp, order_status
FROM olist.orders
WHERE order_purchase_timestamp >= TIMESTAMP '2018-03-31'
  AND order_purchase_timestamp <  TIMESTAMP '2018-04-01'
  AND order_status = 'delivered';

-- Блок 3. Составной B-tree: сначала селективный диапазон времени,
-- затем статус. Обновляем статистику и сравниваем тот же запрос.
\echo '3. План после составного индекса timestamp, status'
CREATE INDEX idx_lab13_orders_ts_status
    ON olist.orders (order_purchase_timestamp, order_status);
ANALYZE olist.orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_purchase_timestamp, order_status
FROM olist.orders
WHERE order_purchase_timestamp >= TIMESTAMP '2018-03-31'
  AND order_purchase_timestamp <  TIMESTAMP '2018-04-01'
  AND order_status = 'delivered';

-- Блок 4. Широкий интервал возвращает большую часть таблицы.
-- Проверяем, не выберет ли планировщик Seq Scan вместо индекса.
\echo '4. План для низкоселективного условия'
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_purchase_timestamp, order_status
FROM olist.orders
WHERE order_purchase_timestamp >= TIMESTAMP '2017-01-01'
  AND order_purchase_timestamp <  TIMESTAMP '2019-01-01'
  AND order_status = 'delivered';

-- Блок 5. Измеряем место, занимаемое составным индексом.
\echo '5. Размер составного индекса'
SELECT pg_size_pretty(pg_relation_size('olist.idx_lab13_orders_ts_status'::regclass))
           AS composite_index_size,
       pg_relation_size('olist.idx_lab13_orders_ts_status'::regclass)
           AS composite_index_bytes;

-- Блок 6. Частичный индекс хранит только delivered-заказы.
-- Он меньше полного и подходит, когда фильтр содержит тот же предикат.
\echo '6. Частичный индекс и повторный план'
CREATE INDEX idx_lab13_orders_delivered_ts
    ON olist.orders (order_purchase_timestamp)
    WHERE order_status = 'delivered';
ANALYZE olist.orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_purchase_timestamp, order_status
FROM olist.orders
WHERE order_purchase_timestamp >= TIMESTAMP '2018-03-31'
  AND order_purchase_timestamp <  TIMESTAMP '2018-04-01'
  AND order_status = 'delivered';
SELECT pg_size_pretty(pg_relation_size('olist.idx_lab13_orders_delivered_ts'::regclass))
           AS partial_index_size,
       pg_relation_size('olist.idx_lab13_orders_delivered_ts'::regclass)
           AS partial_index_bytes;

-- Блок 7. Удаляем оба тестовых индекса; данные orders не менялись.
\echo '7. Очистка после опыта'
DROP INDEX IF EXISTS olist.idx_lab13_orders_delivered_ts;
DROP INDEX IF EXISTS olist.idx_lab13_orders_ts_status;
SELECT count(*) AS remaining_lab13_indexes
FROM pg_indexes
WHERE schemaname = 'olist' AND tablename = 'orders'
  AND indexname IN ('idx_lab13_orders_ts_status', 'idx_lab13_orders_delivered_ts');
