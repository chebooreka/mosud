-- СЕАНС B. Открыть второй psql -d olist в другом терминале.
-- НЕ запускать этот файл целиком через -f: выполнять блоки по порядку
-- и чередовать их с одноимёнными блоками session_a.sql по README.

-- B0. Выбор двух товаров и проверка отдельного backend.
SELECT pg_backend_pid() AS session_b_pid;
CREATE TEMP TABLE lab12_picks AS
SELECT row_number() OVER (ORDER BY product_id) AS pick_no, product_id
FROM lab.inventory_lab12_backup;
SELECT pick_no, product_id FROM lab12_picks ORDER BY pick_no;

-- B1. Потерянное обновление. Прочитать qty после чтения A1, до COMMIT A1.
BEGIN ISOLATION LEVEL READ COMMITTED;
CREATE TEMP TABLE lab12_read ON COMMIT DROP AS
SELECT qty FROM lab.inventory
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
SELECT qty AS b_read_qty FROM lab12_read;
-- СТОП: перейти в другой сеанс или дождаться его чтения до UPDATE.
-- Дождаться COMMIT A1 и записать ту же вычисленную константу.
UPDATE lab.inventory SET qty = (SELECT qty - 1 FROM lab12_read), version = version + 1
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
COMMIT;
-- Итог: два уменьшения по намерению, одно уменьшение фактически.

-- B2. После SELECT FOR UPDATE в A2 выполнить этот запрос: он будет ждать.
BEGIN;
SELECT qty FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1) FOR UPDATE;
-- Когда A2 сделает COMMIT, запрос вернёт новое значение.
UPDATE lab.inventory SET qty = qty - 1, version = version + 1
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
COMMIT;

-- B3. После первого чтения A3 изменить строку и зафиксировать.
BEGIN;
UPDATE lab.inventory SET qty = qty + 1, version = version + 1
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
COMMIT;

-- B4. После первого чтения A4 изменить строку и зафиксировать.
BEGIN;
UPDATE lab.inventory SET qty = qty + 1, version = version + 1
WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1);
COMMIT;

-- B5. После первого COUNT в A5 вставить подходящую строку и COMMIT.
BEGIN;
INSERT INTO lab.inventory_movements(product_id, delta, note)
VALUES ((SELECT product_id FROM lab12_picks WHERE pick_no = 1), 1, 'lab12_phantom_demo');
COMMIT;

-- B6. Deadlock: A6 уже заблокировал p1. B блокирует p2.
BEGIN;
SELECT product_id FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 2) FOR UPDATE;
-- A6 теперь запрашивает p2 и ждёт. B запрашивает p1:
SELECT product_id FROM lab.inventory WHERE product_id = (SELECT product_id FROM lab12_picks WHERE pick_no = 1) FOR UPDATE;
-- Один сеанс получит ERROR: deadlock detected. В любом случае:
ROLLBACK;
