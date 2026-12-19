-- =============================================================================
-- company_db — Dirty Data (injects the five scenario symptoms)
-- =============================================================================
-- Loaded by scripts/setup.sh after 02_seed_data.sql.
-- After this file runs, all five casebook scenarios are reproducible:
--
--   Scenario 1 — Duplicate customer records (customers 21-30, orders split)
--   Scenario 2 — Collation mismatch between customers.email and employees.email
--                (schema-level) with two real overlap records (customers 29-30)
--   Scenario 3 — Unassigned orders (NULL employee_id), orphan order_items,
--                and orders whose total_amount drifts from their line items
--   Scenario 4 — 50,000 bulk orders + line items (no index on order_date/status)
--   Scenario 5 — Every product unit_price was bumped by 10 % with no WHERE
--                clause. Applied OUTSIDE the transaction below so it commits
--                under autocommit, exactly as described in the case file.
--
-- Run ./scripts/reset_db.sh to reload from a clean state and re-inject all five.
-- =============================================================================

USE company_db;
SET NAMES utf8mb4;

START TRANSACTION;

-- -----------------------------------------------------------------------------
-- Scenario 1 — Duplicate customers
-- -----------------------------------------------------------------------------
-- Deliberately near-duplicates of customers 1, 2 and 3, plus a NULL-email pair.
-- Some orders are repointed below so the duplicates really matter during merge.
--
--   1 / 21 / 22 / 23  -> Adewale Adeyemi   (exact / case / whitespace / name diff)
--   2 / 24 / 25       -> Chidinma Okeke    (exact / case / whitespace)
--   3 / 26            -> Emeka Nwosu       (exact duplicate, no UNIQUE on email)
--   27 / 28           -> Amina Yusuf       (NULL email, same phone — not caught by UNIQUE)
--   29                -> Funke Adebayo     (matches employee 3, see Scenario 2)
--   30                -> Nnamdi Okafor     (matches employee 4, see Scenario 2)
INSERT INTO customers (customer_id, first_name, last_name, email, phone, city, created_at) VALUES
(21, 'Adewale',    'Adeyemi',  'Adewale.Adeyemi@EXAMPLE.COM',    '+234 803 123 4501', 'Lagos',         '2023-06-14 11:20:00'),
(22, 'Adewale ',   ' Adeyemi', '  adewale.adeyemi@example.com  ', '+234 803 123 4501', 'Lagos',         '2023-09-02 15:45:00'),
(23, 'Ade',        'Adeyemi',  'adewale.adeyemi@example.com',    NULL,                'Lagos',         '2024-01-15 08:30:00'),
(24, 'Chidinma',   'Okeke',    'CHIDINMA.OKEKE@example.com',     '+234 806 234 5602', 'Abuja',         '2023-08-19 12:05:00'),
(25, 'Chidinma',   'Okeke',    'chidinma.okeke@example.com ',    '+234 806 234 5602', 'Abuja',         '2024-02-03 09:40:00'),
(26, 'Emeka',      'Nwosu',    'emeka.nwosu@example.com',        '+234 809 345 6703', 'Port Harcourt', '2024-03-20 14:10:00'),
(27, 'Amina',      'Yusuf',    NULL,                              '+234 803 111 2222', 'Lagos',         '2024-04-11 10:00:00'),
(28, 'Amina',      'Yusuf',    NULL,                              '+234 803 111 2222', 'Lagos',         '2024-08-22 16:25:00'),
(29, 'Funke',      'Adebayo',  'funke.adebayo@company.ng',       '+234 802 333 4444', 'Lagos',         '2024-05-07 09:15:00'),
(30, 'Nnamdi',     'Okafor',   'nnamdi.okafor@company.ng',       '+234 802 555 6666', 'Enugu',         '2024-06-14 13:50:00');

-- Split existing orders across the duplicates so the merge is meaningful.
UPDATE orders SET customer_id = 22 WHERE order_id = 21;  -- Adewale's order -> whitespace dup
UPDATE orders SET customer_id = 24 WHERE order_id = 22;  -- Chidinma's order -> case dup
UPDATE orders SET customer_id = 26 WHERE order_id = 23;  -- Emeka's order -> exact dup

-- -----------------------------------------------------------------------------
-- Scenario 3 — Missing records (three failure modes)
-- -----------------------------------------------------------------------------

-- 3a. Unassigned orders: employee_id is NULL, so INNER JOIN employees drops them.
INSERT INTO orders (order_id, customer_id, employee_id, order_date, status, total_amount) VALUES
(41,  5,  NULL, '2025-03-12 09:00:00', 'open',  83.99),
(42,  8,  NULL, '2025-03-13 10:30:00', 'open', 132.98),
(43, 11,  NULL, '2025-03-14 14:15:00', 'open',  56.99);

INSERT INTO order_items (order_item_id, order_id, product_id, quantity, unit_price) VALUES
(81, 41,  4, 2,  39.50),
(82, 41,  9, 1,   4.99),
(83, 42, 15, 1, 109.00),
(84, 42, 16, 2,  11.99),
(85, 43,  1, 1,  24.99),
(86, 43, 12, 1,  32.00);

-- 3b. Orphan order_items: rows inserted with FK checks off so order_id 9001-9003
--     no longer resolves to a row in orders (simulates a legacy import / a
--     deleted order whose children were left behind).
SET FOREIGN_KEY_CHECKS = 0;
INSERT INTO order_items (order_item_id, order_id, product_id, quantity, unit_price) VALUES
(87, 9001, 1, 1,  24.99),
(88, 9002, 2, 1,  79.99),
(89, 9003, 3, 1, 229.00);
SET FOREIGN_KEY_CHECKS = 1;

-- 3c. total_amount drift: stored value no longer matches SUM(order_items).
UPDATE orders SET total_amount = 199.00 WHERE order_id = 10;  -- expected 189.00
UPDATE orders SET total_amount =  40.00 WHERE order_id = 15;  -- expected  42.50
UPDATE orders SET total_amount = 398.99 WHERE order_id = 30;  -- expected 378.99
UPDATE orders SET total_amount =  49.99 WHERE order_id = 34;  -- expected  49.00
UPDATE orders SET total_amount =  50.00 WHERE order_id = 40;  -- expected  58.74

-- -----------------------------------------------------------------------------
-- Scenario 4 — 50,000 bulk orders + matching line items (no date/status index)
-- -----------------------------------------------------------------------------
-- Starts at order_id 45. Dates are spread across 2024-2025 so date-range
-- queries return realistic subsets. Every bulk order has exactly one line item
-- and a total_amount that matches it, so the bulk rows do NOT introduce
-- Scenario 3 drift.
SET SESSION cte_max_recursion_depth = 60000;

INSERT INTO orders (order_id, customer_id, employee_id, order_date, status, total_amount)
WITH RECURSIVE seq(n) AS (
    SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 50000
)
SELECT
    44 + n,
    1 + (n % 20),
    1 + (n % 7),
    DATE_ADD('2024-01-01 00:00:00', INTERVAL (n % 730) DAY),
    CASE WHEN n % 20 = 0 THEN 'cancelled'
         WHEN n % 10 = 0 THEN 'shipped'
         ELSE 'closed' END,
    0.00
FROM seq;

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
WITH RECURSIVE seq(n) AS (
    SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 50000
)
SELECT
    44 + n,
    1 + (n % 20),
    1,
    p.unit_price
FROM seq
JOIN products p ON p.product_id = 1 + (n % 20);

UPDATE orders o
JOIN order_items oi ON oi.order_id = o.order_id
SET o.total_amount = oi.quantity * oi.unit_price
WHERE o.order_id > 44;

COMMIT;

-- -----------------------------------------------------------------------------
-- Scenario 5 — Accidental full-table UPDATE (autocommit, no WHERE clause)
-- -----------------------------------------------------------------------------
-- This is the incident itself. It sits outside the transaction above so it
-- commits on its own under MySQL's default autocommit, matching the story in
-- scenarios/05_accidental_update_recovery.md. The pre-image values from this
-- statement are recoverable from the binary log (see docs/architecture.md →
-- "Recovery Path (Scenario 5)").
UPDATE products SET unit_price = unit_price * 1.10;