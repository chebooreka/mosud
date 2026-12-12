-- СЕАНС A. Открыть psql -d olist в отдельном терминале.
-- НЕ запускать этот файл целиком через -f: выполнять блоки по порядку
-- и чередовать их с одноимёнными блоками session_b.sql по README.

-- A0. Выбор двух товаров и проверка отдельного backend.
SELECT pg_backend_pid() AS session_a_pid;
CREATE TEMP TABLE lab12_picks AS
SELECT row_number() OVER (ORDER BY product_id) AS pick_no, product_id
FROM lab.inventory_lab12_backup;
SELECT pick_no, product_id FROM lab12_picks ORDER BY pick_no;

-- A1. Потерянное обновление. Выполнить до B1.
BEGIN ISOLATION LEVEL READ COMMITTED;
CREATE TEMP TABLE lab12_read ON COMMIT DROP AS
SELECT qty FROM lab.inventory
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
SELECT qty AS a_read_qty FROM lab12_read;
-- СТОП: перейти в другой сеанс или дождаться его чтения до UPDATE.
-- Дождаться чтения B1. Затем A записывает вычисленную константу и COMMIT.
UPDATE lab.inventory SET qty = (SELECT qty - 1 FROM lab12_read), version = version + 1
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
COMMIT;
-- После COMMIT A1 разрешить B закончить B1.

-- A2. Блокировка строки. Выполнить до B2.
BEGIN;
SELECT qty FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1) FOR UPDATE;
-- Пока B2 ждёт на SELECT FOR UPDATE, выполнить:
UPDATE lab.inventory SET qty = qty - 1, version = version + 1
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
COMMIT;
-- B2 должен увидеть обновлённый qty и уменьшить его ещё на 1.

-- A3. Неповторяемое чтение в READ COMMITTED. Сначала первое чтение A3.
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT qty FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
-- После COMMIT B3 выполнить второе чтение:
SELECT qty FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
COMMIT;

-- A4. Повторяемое чтение. Сначала первое чтение A4.
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT qty FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
-- После COMMIT B4 выполнить второе чтение: значение не изменится.
SELECT qty FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
COMMIT;

-- A5. Фантом в READ COMMITTED. Сначала первый COUNT A5.
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT count(*) FROM lab.inventory_movements
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1) AND note = 'lab12_phantom_demo';
-- После COMMIT B5 выполнить второй COUNT: он увеличится на 1.
SELECT count(*) FROM lab.inventory_movements
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1) AND note = 'lab12_phantom_demo';
COMMIT;

-- A6. Deadlock. Заблокировать p1, затем дождаться блокировки p2 в B6.
BEGIN;
SELECT product_id FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1) FOR UPDATE;
-- B6 блокирует p2. После этого A запрашивает p2 и ждёт:
SELECT product_id FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 2) FOR UPDATE;
-- B6 запрашивает p1. PostgreSQL обнаруживает deadlock и прерывает
-- один из сеансов. После завершения/ошибки обоим сеансам нужен ROLLBACK.
ROLLBACK;

-- A7. Восстановление после завершения всех опытов и ROLLBACK в B.
BEGIN;
DELETE FROM lab.inventory_movements
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1) AND note = 'lab12_phantom_demo';
UPDATE lab.inventory AS i
SET qty = b.qty, version = b.version
FROM lab.inventory_lab12_backup AS b
WHERE i.product_id = b.product_id
  AND b.product_id IN ((SELECT product_id FROM lab12_picks WHERE pick_no = 1), (SELECT product_id FROM lab12_picks WHERE pick_no = 2));
DELETE FROM lab.inventory_lab12_backup
WHERE product_id IN ((SELECT product_id FROM lab12_picks WHERE pick_no = 1), (SELECT product_id FROM lab12_picks WHERE pick_no = 2));
COMMIT;
SELECT product_id, qty, version FROM lab.inventory
WHERE product_id IN ((SELECT product_id FROM lab12_picks WHERE pick_no = 1), (SELECT product_id FROM lab12_picks WHERE pick_no = 2)) ORDER BY product_id;
