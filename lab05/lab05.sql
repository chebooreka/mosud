-- Родионова К.М., ИНБО-20-23. Практическая работа 5, вариант 1.

-- Задача: найти категории товаров, которые продавались покупателям во всех трёх штатах: SP, RJ и MG. Учитывали только доставленные заказы и исключали товары без категории.

\pset pager off
-- S = {SP, RJ, MG}. Категория считается проданной в штате,
-- если есть хотя бы один доставленный заказ покупателя из этого штата.
-- Кандидаты: все ненулевые категории справочника products.
-- Это определение сохраняет корректность универсального условия и при S = {}.

CREATE OR REPLACE TEMP VIEW target_states AS
SELECT state FROM (VALUES ('SP'), ('RJ'), ('MG')) AS s(state);

CREATE OR REPLACE TEMP VIEW candidate_categories AS
SELECT DISTINCT product_category_name AS category
FROM olist.products
WHERE product_category_name IS NOT NULL;

CREATE OR REPLACE TEMP VIEW category_sales AS
SELECT DISTINCT p.product_category_name AS category,
       c.customer_state AS state, o.order_id
FROM olist.products AS p
JOIN olist.order_items AS oi ON oi.product_id = p.product_id
JOIN olist.orders AS o ON o.order_id = oi.order_id
JOIN olist.customers AS c ON c.customer_id = o.customer_id
WHERE p.product_category_name IS NOT NULL
  AND o.order_status = 'delivered';

-- ∀ state ∈ S ∃ sale: ¬∃ state ∈ S : ¬∃ sale.
-- 1. Двойной NOT EXISTS: нет такого обязательного штата, в котором у категории нет продажи.
CREATE OR REPLACE TEMP VIEW division_not_exists AS
SELECT cc.category
FROM candidate_categories AS cc
WHERE NOT EXISTS (
    SELECT 1 FROM target_states AS ts
    WHERE NOT EXISTS (
        SELECT 1 FROM category_sales AS cs
        WHERE cs.category = cc.category AND cs.state = ts.state
    )
);

-- LEFT JOIN от полного множества кандидатов обеспечивает правильный
-- результат даже для пустого S: 0 = 0 для каждой категории.
--2. GROUP BY и HAVING: число разных штатов, где продавалась категория, равно трём.
CREATE OR REPLACE TEMP VIEW division_having AS
SELECT cc.category
FROM candidate_categories AS cc
LEFT JOIN category_sales AS cs
  ON cs.category = cc.category
 AND cs.state IN (SELECT state FROM target_states)
GROUP BY cc.category
HAVING count(DISTINCT cs.state) = (SELECT count(DISTINCT state) FROM target_states);

-- Разность S \ штаты_продаж_категории должна быть пустой.
-- 3. EXCEPT: из списка обязательных штатов вычли штаты продаж категории. Категория подходит, если ничего не осталось.
CREATE OR REPLACE TEMP VIEW division_except AS
SELECT cc.category
FROM candidate_categories AS cc
WHERE NOT EXISTS (
    SELECT state FROM target_states
    EXCEPT
    SELECT state FROM category_sales AS cs WHERE cs.category = cc.category
);

\echo '1. Двойной NOT EXISTS: число категорий и первые 10'
SELECT count(*) AS categories FROM division_not_exists;
SELECT category FROM division_not_exists ORDER BY category LIMIT 10;

\echo '2. GROUP BY / HAVING COUNT(DISTINCT state): число и первые 10'
SELECT count(*) AS categories FROM division_having;
SELECT category FROM division_having ORDER BY category LIMIT 10;

\echo '3. EXCEPT + NOT EXISTS: число и первые 10'
SELECT count(*) AS categories FROM division_except;
SELECT category FROM division_except ORDER BY category LIMIT 10;

\echo '4. Проверка эквивалентности: все шесть разностей должны иметь размер 0'
SELECT 'not_exists - having' AS difference,
       count(*) AS rows FROM (SELECT * FROM division_not_exists EXCEPT SELECT * FROM division_having) AS d
UNION ALL
SELECT 'having - not_exists',
       count(*) FROM (SELECT * FROM division_having EXCEPT SELECT * FROM division_not_exists) AS d
UNION ALL
SELECT 'not_exists - except',
       count(*) FROM (SELECT * FROM division_not_exists EXCEPT SELECT * FROM division_except) AS d
UNION ALL
SELECT 'except - not_exists',
       count(*) FROM (SELECT * FROM division_except EXCEPT SELECT * FROM division_not_exists) AS d
UNION ALL
SELECT 'having - except',
       count(*) FROM (SELECT * FROM division_having EXCEPT SELECT * FROM division_except) AS d
UNION ALL
SELECT 'except - having',
       count(*) FROM (SELECT * FROM division_except EXCEPT SELECT * FROM division_having) AS d;

\echo '5. Диагностика одной найденной категории по всем целевым штатам'
WITH one_category AS (
    SELECT category FROM division_not_exists ORDER BY category LIMIT 1
)
SELECT oc.category, ts.state AS customer_state,
       count(DISTINCT cs.order_id) AS delivered_orders
FROM one_category AS oc
CROSS JOIN target_states AS ts
LEFT JOIN category_sales AS cs
  ON cs.category = oc.category AND cs.state = ts.state
GROUP BY oc.category, ts.state
ORDER BY ts.state;

\echo '6. Пустое множество S: все три решения возвращают всех кандидатов'
WITH empty_states AS (
    SELECT state FROM target_states WHERE false
), empty_not_exists AS (
    SELECT cc.category FROM candidate_categories AS cc
    WHERE NOT EXISTS (
        SELECT 1 FROM empty_states AS es
        WHERE NOT EXISTS (
            SELECT 1 FROM category_sales AS cs
            WHERE cs.category = cc.category AND cs.state = es.state
        )
    )
), empty_having AS (
    SELECT cc.category FROM candidate_categories AS cc
    LEFT JOIN category_sales AS cs
      ON cs.category = cc.category
     AND cs.state IN (SELECT state FROM empty_states)
    GROUP BY cc.category
    HAVING count(DISTINCT cs.state) = (SELECT count(*) FROM empty_states)
), empty_except AS (
    SELECT cc.category FROM candidate_categories AS cc
    WHERE NOT EXISTS (
        SELECT state FROM empty_states
        EXCEPT
        SELECT state FROM category_sales AS cs WHERE cs.category = cc.category
    )
)
SELECT (SELECT count(*) FROM candidate_categories) AS all_nonnull_categories,
       (SELECT count(*) FROM empty_not_exists) AS not_exists_count,
       (SELECT count(*) FROM empty_having) AS having_count,
       (SELECT count(*) FROM empty_except) AS except_count,
       (SELECT count(*) FROM (SELECT * FROM candidate_categories EXCEPT SELECT * FROM empty_not_exists) AS d)
         AS missing_from_not_exists,
       (SELECT count(*) FROM (SELECT * FROM candidate_categories EXCEPT SELECT * FROM empty_having) AS d)
         AS missing_from_having,
       (SELECT count(*) FROM (SELECT * FROM candidate_categories EXCEPT SELECT * FROM empty_except) AS d)
         AS missing_from_except;

\echo '7. Дополнительно: число продавцов и первые 10'
CREATE OR REPLACE TEMP VIEW seller_states AS
SELECT DISTINCT oi.seller_id, c.customer_state AS state
FROM olist.order_items AS oi
JOIN olist.orders AS o ON o.order_id = oi.order_id
JOIN olist.customers AS c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered';

CREATE OR REPLACE TEMP VIEW division_sellers AS
SELECT s.seller_id
FROM olist.sellers AS s
WHERE NOT EXISTS (
    SELECT 1 FROM target_states AS ts
    WHERE NOT EXISTS (
        SELECT 1 FROM seller_states AS ss
        WHERE ss.seller_id = s.seller_id AND ss.state = ts.state
    )
);
SELECT count(*) AS sellers FROM division_sellers;
SELECT seller_id FROM division_sellers ORDER BY seller_id LIMIT 10;
