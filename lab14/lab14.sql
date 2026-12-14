-- Родионова К.М., ИНБО-20-23. Практическая работа 14, вариант 1.
-- Цель: заменить фильтр DATE(timestamp) на равный ему полуинтервал,
-- сравнить планы и доказать, что результат не изменился.
-- EXPLAIN ANALYZE здесь выполняет только SELECT. Данные не изменяются.
\pset pager off

-- Блок 0. Создаём один временный для опыта индекс по исходному timestamp.
-- Оба сравниваемых запроса работают при одном и том же индексе.
-- После анализа индекс будет удалён.
DROP INDEX IF EXISTS olist.idx_lab14_orders_purchase_ts;
CREATE INDEX idx_lab14_orders_purchase_ts
    ON olist.orders (order_purchase_timestamp);
ANALYZE olist.orders;

-- Блок 1. Неудачная форма: функция DATE применена к столбцу.
-- Обычный B-tree индекс по самому timestamp хуже применим к такому условию.
CREATE OR REPLACE TEMP VIEW lab14_bad AS
SELECT order_id, customer_id, order_purchase_timestamp
FROM olist.orders
WHERE order_purchase_timestamp::date = DATE '2018-03-31';
\echo '1. Исходный запрос DATE(timestamp): число строк и план'
SELECT count(*) AS bad_rows FROM lab14_bad;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM lab14_bad;

-- Блок 2. Эквивалентный полуинтервал не преобразует столбец.
-- Планировщик может ограничить поиск диапазоном B-tree индекса.
CREATE OR REPLACE TEMP VIEW lab14_good AS
SELECT order_id, customer_id, order_purchase_timestamp
FROM olist.orders
WHERE order_purchase_timestamp >= TIMESTAMP '2018-03-31'
  AND order_purchase_timestamp <  TIMESTAMP '2018-04-01';
\echo '2. Переписанный запрос с диапазоном: число строк и план'
SELECT count(*) AS good_rows FROM lab14_good;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM lab14_good;

-- Блок 3. Сравниваем полные строки в обе стороны, а не только COUNT.
-- Две разности по нулю доказывают равенство на текущих данных.
\echo '3. EXCEPT-проверка эквивалентности (ожидаются 0 и 0)'
SELECT
  (SELECT count(*) FROM (SELECT * FROM lab14_bad EXCEPT SELECT * FROM lab14_good) AS d)
      AS bad_minus_good,
  (SELECT count(*) FROM (SELECT * FROM lab14_good EXCEPT SELECT * FROM lab14_bad) AS d)
      AS good_minus_bad;

-- Блок 4. Показываем только несколько строк, чтобы не перегружать терминал.
\echo '4. Первые 5 заказов найденного дня'
SELECT * FROM lab14_good ORDER BY order_id LIMIT 5;

-- Блок 5. Удаляем индекс опыта; исходная схема и данные сохранены.
\echo '5. Очистка после опыта'
DROP INDEX IF EXISTS olist.idx_lab14_orders_purchase_ts;
SELECT count(*) AS remaining_lab14_indexes
FROM pg_indexes
WHERE schemaname = 'olist' AND tablename = 'orders'
  AND indexname = 'idx_lab14_orders_purchase_ts';
