-- Родионова К.М., ИНБО-20-23. Практическая работа 8, вариант 1.
\pset pager off
CREATE SCHEMA IF NOT EXISTS lab;

CREATE TABLE IF NOT EXISTS lab.return_reasons (
    reason_code text NOT NULL,
    reason_name text NOT NULL,
    CONSTRAINT pk_return_reasons PRIMARY KEY (reason_code),
    CONSTRAINT uq_return_reasons_name UNIQUE (reason_name),
    CONSTRAINT ck_return_reasons_code CHECK (reason_code ~ '^[A-Z_]+$')
);

CREATE TABLE IF NOT EXISTS lab.returns (
    return_id integer NOT NULL,
    order_id text NOT NULL,
    request_no integer NOT NULL,
    reason_code text NOT NULL,
    requested_at date NOT NULL,
    status text NOT NULL DEFAULT 'requested',
    CONSTRAINT pk_returns PRIMARY KEY (return_id),
    CONSTRAINT uq_returns_order_request UNIQUE (order_id, request_no),
    CONSTRAINT uq_returns_id_order UNIQUE (return_id, order_id),
    CONSTRAINT fk_returns_order FOREIGN KEY (order_id) REFERENCES olist.orders(order_id),
    CONSTRAINT fk_returns_reason FOREIGN KEY (reason_code) REFERENCES lab.return_reasons(reason_code),
    CONSTRAINT ck_returns_request_no CHECK (request_no > 0),
    CONSTRAINT ck_returns_status CHECK (status IN ('requested', 'approved', 'rejected', 'refunded'))
);

CREATE TABLE IF NOT EXISTS lab.return_items (
    return_id integer NOT NULL,
    order_id text NOT NULL,
    order_item_id integer NOT NULL,
    refund_amount numeric(10,2) NOT NULL,
    CONSTRAINT pk_return_items PRIMARY KEY (return_id, order_item_id),
    CONSTRAINT fk_return_items_return_order FOREIGN KEY (return_id, order_id)
        REFERENCES lab.returns(return_id, order_id),
    CONSTRAINT fk_return_items_order_item FOREIGN KEY (order_id, order_item_id)
        REFERENCES olist.order_items(order_id, order_item_id),
    CONSTRAINT ck_return_items_refund CHECK (refund_amount >= 0)
);

-- Межтабличное правило «заказ доставлен» невозможно выразить CHECK.
CREATE OR REPLACE FUNCTION lab.check_return_delivered()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM olist.orders AS o
        WHERE o.order_id = NEW.order_id
          AND o.order_status = 'delivered'
          AND o.order_delivered_customer_date IS NOT NULL
          AND NEW.requested_at >= o.order_delivered_customer_date::date
    ) THEN
        RAISE EXCEPTION 'Возврат допускается только после доставки заказа %', NEW.order_id;
    END IF;
    RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_returns_delivered ON lab.returns;
CREATE TRIGGER trg_returns_delivered
BEFORE INSERT OR UPDATE OF order_id, requested_at ON lab.returns
FOR EACH ROW EXECUTE FUNCTION lab.check_return_delivered();

INSERT INTO lab.return_reasons(reason_code, reason_name) VALUES
    ('DAMAGED', 'Повреждение'),
    ('WRONG_ITEM', 'Неверный товар'),
    ('SIZE', 'Не подошёл размер'),
    ('QUALITY', 'Не устроило качество'),
    ('OTHER', 'Другая причина')
ON CONFLICT (reason_code) DO NOTHING;

-- Пять учебных возвратов для реально доставленных заказов Olist.
-- Сами возвраты вымышлены: Olist не содержит фактов о возвратах.
CREATE OR REPLACE TEMP VIEW lab08_sample_orders AS
WITH picked AS (
    SELECT o.order_id,
           o.order_delivered_customer_date::date AS delivered_on,
           oi.order_item_id, oi.price
    FROM olist.orders AS o
    JOIN LATERAL (
        SELECT order_item_id, price
        FROM olist.order_items AS oi
        WHERE oi.order_id = o.order_id
        ORDER BY order_item_id LIMIT 1
    ) AS oi ON true
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
    ORDER BY o.order_id LIMIT 5
)
SELECT row_number() OVER (ORDER BY order_id)::integer AS n,
       order_id, delivered_on, order_item_id, price
FROM picked;

INSERT INTO lab.returns(return_id, order_id, request_no, reason_code, requested_at, status)
SELECT 800000 + n, order_id, 1,
       (ARRAY['DAMAGED', 'WRONG_ITEM', 'SIZE', 'QUALITY', 'OTHER'])[n],
       delivered_on + 1, 'requested'
FROM lab08_sample_orders
ON CONFLICT (return_id) DO NOTHING;

INSERT INTO lab.return_items(return_id, order_id, order_item_id, refund_amount)
SELECT r.return_id, s.order_id, s.order_item_id,
       LEAST(COALESCE(s.price, 0), 50.00)::numeric(10,2)
FROM lab08_sample_orders AS s
JOIN lab.returns AS r ON r.return_id = 800000 + s.n AND r.order_id = s.order_id
ON CONFLICT (return_id, order_item_id) DO NOTHING;

\echo '1. Контроль числа тестовых строк (каждое значение не меньше 5)'
SELECT (SELECT count(*) FROM lab.return_reasons) AS reasons,
       (SELECT count(*) FROM lab.returns WHERE return_id BETWEEN 800001 AND 800005) AS sample_returns,
       (SELECT count(*) FROM lab.return_items WHERE return_id BETWEEN 800001 AND 800005) AS sample_items;

\echo '2. Тестовые возвраты и связь с заказами и позициями'
SELECT r.return_id, r.order_id, r.reason_code, r.requested_at,
       oi.order_item_id, oi.product_id, ri.refund_amount
FROM lab.returns AS r
JOIN lab.return_items AS ri ON ri.return_id = r.return_id AND ri.order_id = r.order_id
JOIN olist.order_items AS oi ON oi.order_id = ri.order_id AND oi.order_item_id = ri.order_item_id
WHERE r.return_id BETWEEN 800001 AND 800005
ORDER BY r.return_id, oi.order_item_id;

\echo '3. Ограничения новых таблиц из pg_catalog'
SELECT c.relname AS table_name, con.conname AS constraint_name,
       con.contype AS type
FROM pg_constraint AS con
JOIN pg_class AS c ON c.oid = con.conrelid
JOIN pg_namespace AS ns ON ns.oid = c.relnamespace
WHERE ns.nspname = 'lab'
  AND c.relname IN ('return_reasons', 'returns', 'return_items')
ORDER BY c.relname, con.conname;

-- Ошибочные операции для демонстрации; не выполняются:
-- 1) INSERT INTO lab.returns VALUES (899001, 'missing_order', 1, 'OTHER', CURRENT_DATE, 'requested');
--    fk_returns_order и/или trg_returns_delivered отклонит неизвестный/недоставленный заказ.
-- 2) INSERT INTO lab.return_items VALUES (800001, 'wrong_order', 1, 10.00);
--    fk_return_items_return_order и fk_return_items_order_item отклонят чужую позицию.
-- 3) UPDATE lab.return_items SET refund_amount = -1 WHERE return_id = 800001;
--    ck_return_items_refund запрещает отрицательную сумму.
-- 4) UPDATE lab.returns SET status = 'lost' WHERE return_id = 800001;
--    ck_returns_status запрещает неизвестный статус.
