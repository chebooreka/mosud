-- Родионова К.М., ИНБО-20-23. Практическая работа 12.
-- Подготовка выполняется один раз перед опытами в двух отдельных сеансах.

-- Здесь мы проверяли, что происходит, когда два человека или процесса меняют базу одновременно. Для этого открыли два независимых сеанса PostgreSQL — A и B.

-- 1. Потерянное обновление. A и B оба прочитали остаток 10. Каждый заранее вычислил новое значение 9 и записал его. После двух попыток уменьшения в базе осталось 9, а не 8: запись B затёрла результат первого уменьшения.
-- 2. Блокировка FOR UPDATE. A заблокировал строку товара. B попытался заблокировать ту же строку и ждал. A уменьшил остаток с 9 до 8 и завершил транзакцию; B увидел уже 8 и уменьшил до 7. Оба изменения сохранились.
-- 3. Уровни изоляции. В READ COMMITTED A сначала прочитал 7, затем B изменил значение, и второе чтение A показало 8. В REPEATABLE READ A дважды увидел 8, хотя B между чтениями изменил строку: A продолжал видеть снимок данных на момент начала своей транзакции.
-- 4. Фантомная строка. A посчитал подходящие записи о движении товара и получил 0. B вставил новую запись и зафиксировал её. Повторный подсчёт A в READ COMMITTED дал 1.
-- 5. Взаимная блокировка. A заблокировал товар 1, B — товар 2. Затем каждый попытался заблокировать товар другого. Оба стали ждать друг друга, и PostgreSQL прервал один сеанс с ошибкой deadlock detected.

\pset pager off
CREATE SCHEMA IF NOT EXISTS lab;

CREATE TABLE IF NOT EXISTS lab.inventory (
    product_id text NOT NULL,
    qty integer NOT NULL,
    version integer NOT NULL DEFAULT 0,
    CONSTRAINT pk_inventory PRIMARY KEY (product_id),
    CONSTRAINT fk_inventory_product FOREIGN KEY (product_id)
        REFERENCES olist.products(product_id),
    CONSTRAINT ck_inventory_qty CHECK (qty >= 0),
    CONSTRAINT ck_inventory_version CHECK (version >= 0)
);

INSERT INTO lab.inventory(product_id, qty, version)
SELECT product_id, 10, 0
FROM olist.order_items
GROUP BY product_id
ORDER BY count(*) DESC, product_id
LIMIT 100
ON CONFLICT (product_id) DO NOTHING;

CREATE TABLE IF NOT EXISTS lab.inventory_movements (
    movement_id bigint GENERATED ALWAYS AS IDENTITY,
    product_id text NOT NULL,
    delta integer NOT NULL,
    note text NOT NULL,
    occurred_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_inventory_movements PRIMARY KEY (movement_id),
    CONSTRAINT fk_inventory_movements_product FOREIGN KEY (product_id)
        REFERENCES lab.inventory(product_id),
    CONSTRAINT ck_inventory_movements_delta CHECK (delta <> 0)
);

-- Сохраняем исходные остатки двух товаров до опытов. Повторный запуск
-- подготовки не перезаписывает резервную копию до явной очистки.
CREATE TABLE IF NOT EXISTS lab.inventory_lab12_backup (
    product_id text NOT NULL,
    qty integer NOT NULL,
    version integer NOT NULL,
    captured_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_inventory_lab12_backup PRIMARY KEY (product_id),
    CONSTRAINT fk_inventory_lab12_backup_product FOREIGN KEY (product_id)
        REFERENCES lab.inventory(product_id)
);
INSERT INTO lab.inventory_lab12_backup(product_id, qty, version)
SELECT product_id, qty, version
FROM lab.inventory
ORDER BY product_id LIMIT 2
ON CONFLICT (product_id) DO NOTHING;

\echo '1. Два товара для сеансов A и B; исходные значения сохранены'
SELECT b.product_id, b.qty AS original_qty, i.qty AS current_qty,
       b.version AS original_version, i.version AS current_version
FROM lab.inventory_lab12_backup AS b
JOIN lab.inventory AS i ON i.product_id = b.product_id
ORDER BY b.product_id LIMIT 2;

\echo '2. Безопасное атомарное резервирование; опыт отменяется ROLLBACK'
BEGIN;
WITH chosen AS (
    SELECT product_id FROM lab.inventory_lab12_backup
    ORDER BY product_id LIMIT 1
)
UPDATE lab.inventory AS i
SET qty = i.qty - 1, version = i.version + 1
FROM chosen AS c
WHERE i.product_id = c.product_id AND i.qty > 0
RETURNING i.product_id, i.qty AS qty_after_reservation, i.version;
ROLLBACK;

\echo '3. После ROLLBACK остаток совпадает с сохранённым'
SELECT b.product_id, b.qty AS original_qty, i.qty AS current_qty,
       (b.qty = i.qty AND b.version = i.version) AS unchanged
FROM lab.inventory_lab12_backup AS b
JOIN lab.inventory AS i ON i.product_id = b.product_id
ORDER BY b.product_id LIMIT 2;
