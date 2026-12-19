-- =============================================================================
-- tests/verification_queries.sql
-- =============================================================================
-- Baseline verification for company_db.
--
-- Run via:  ./scripts/verify.sh
-- Prereq:   ./scripts/setup.sh has loaded schema + clean seed + dirty data.
--
-- How to read the output:
--   Every row should show "PASS".
--   A "FAIL" means the database is NOT in the expected baseline state:
--     - scripts/setup.sh did not complete cleanly, OR
--     - you have applied one of the scenario fixes and not yet re-run
--       reset_db.sh to restore the baseline.
--
-- For post-fix verification of a specific scenario, use the "Verification"
-- section of that scenario's case file:
--   scenarios/01_duplicate_customers.md
--   scenarios/02_failed_query.md
--   scenarios/03_missing_records.md
--   scenarios/04_slow_query_optimization.md
--   scenarios/05_accidental_update_recovery.md
--
-- Restore the baseline at any time:  ./scripts/reset_db.sh
-- =============================================================================

USE company_db;

-- -----------------------------------------------------------------------------
-- A. Row counts (expected baseline after 03_dirty_data.sql)
-- -----------------------------------------------------------------------------
SELECT '=== A. Row counts ===' AS section;

SELECT 'customers'   AS table_name, COUNT(*) AS actual,    30 AS expected,
       CASE WHEN COUNT(*) =    30 THEN 'PASS' ELSE 'FAIL' END AS status FROM customers
UNION ALL SELECT 'employees',    COUNT(*),     8, CASE WHEN COUNT(*) =     8 THEN 'PASS' ELSE 'FAIL' END FROM employees
UNION ALL SELECT 'products',     COUNT(*),    20, CASE WHEN COUNT(*) =    20 THEN 'PASS' ELSE 'FAIL' END FROM products
UNION ALL SELECT 'orders',       COUNT(*), 50043, CASE WHEN COUNT(*) = 50043 THEN 'PASS' ELSE 'FAIL' END FROM orders
UNION ALL SELECT 'order_items',  COUNT(*), 50089, CASE WHEN COUNT(*) = 50089 THEN 'PASS' ELSE 'FAIL' END FROM order_items
UNION ALL SELECT 'transactions', COUNT(*),    44, CASE WHEN COUNT(*) =    44 THEN 'PASS' ELSE 'FAIL' END FROM transactions;

-- -----------------------------------------------------------------------------
-- B. Scenario 1 — duplicate customers present
-- -----------------------------------------------------------------------------
SELECT '=== B. Scenario 1 (duplicates) ===' AS section;

-- Duplicate email groups after normalisation (expect 3 groups)
SELECT LOWER(TRIM(email)) AS normalised_email,
       COUNT(*) AS occurrences,
       CASE WHEN COUNT(*) >= 2 THEN 'PASS' ELSE 'FAIL' END AS status
FROM customers
WHERE email IS NOT NULL
GROUP BY LOWER(TRIM(email))
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;

-- NULL-email duplicate pair (Amina) — one phone with 2 accounts
SELECT phone, COUNT(*) AS occurrences,
       CASE WHEN COUNT(*) >= 2 THEN 'PASS' ELSE 'FAIL' END AS status
FROM customers
WHERE email IS NULL AND phone IS NOT NULL
GROUP BY phone
HAVING COUNT(*) > 1;

-- Orders split across duplicate customers (expect 3)
SELECT COUNT(*) AS split_orders,
       CASE WHEN COUNT(*) = 3 THEN 'PASS' ELSE 'FAIL' END AS status
FROM orders
WHERE order_id IN (21, 22, 23)
  AND customer_id IN (22, 24, 26);

-- -----------------------------------------------------------------------------
-- C. Scenario 2 — collation mismatch present
-- -----------------------------------------------------------------------------
SELECT '=== C. Scenario 2 (collation) ===' AS section;

-- customers.email and employees.email must have different collations
SELECT TABLE_NAME, COLUMN_NAME, COLLATION_NAME,
       CASE
           WHEN TABLE_NAME = 'customers' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'  THEN 'PASS'
           WHEN TABLE_NAME = 'employees' AND COLLATION_NAME = 'utf8mb4_unicode_ci' THEN 'PASS'
           ELSE 'FAIL'
       END AS status
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'company_db'
  AND COLUMN_NAME  = 'email'
  AND TABLE_NAME IN ('customers', 'employees')
ORDER BY TABLE_NAME;

-- Two overlapping customer/employee emails (funke + nnamdi)
SELECT COUNT(*) AS overlap_rows,
       CASE WHEN COUNT(*) = 2 THEN 'PASS' ELSE 'FAIL' END AS status
FROM employees e
JOIN customers c ON c.email COLLATE utf8mb4_unicode_ci = e.email;

-- -----------------------------------------------------------------------------
-- D. Scenario 3 — missing-record symptoms present
-- -----------------------------------------------------------------------------
SELECT '=== D. Scenario 3 (missing records) ===' AS section;

-- 3a. 3 unassigned orders (41-43)
SELECT COUNT(*) AS unassigned_orders,
       CASE WHEN COUNT(*) = 3 THEN 'PASS' ELSE 'FAIL' END AS status
FROM orders
WHERE employee_id IS NULL;

-- 3b. 3 orphan order_items (87-89)
SELECT COUNT(*) AS orphan_order_items,
       CASE WHEN COUNT(*) = 3 THEN 'PASS' ELSE 'FAIL' END AS status
FROM order_items oi
LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL;

-- 3c. 5 orders with total_amount drift
SELECT COUNT(*) AS drifted_orders,
       CASE WHEN COUNT(*) = 5 THEN 'PASS' ELSE 'FAIL' END AS status
FROM (
    SELECT o.order_id
    FROM orders o
    LEFT JOIN order_items oi ON oi.order_id = o.order_id
    GROUP BY o.order_id, o.total_amount
    HAVING ABS(o.total_amount - COALESCE(SUM(oi.quantity * oi.unit_price), 0)) > 0.01
) d;

-- Detail of the drifted orders
SELECT o.order_id,
       o.total_amount AS stored_total,
       ROUND(COALESCE(SUM(oi.quantity * oi.unit_price), 0), 2) AS line_item_total,
       ROUND(o.total_amount - COALESCE(SUM(oi.quantity * oi.unit_price), 0), 2) AS drift
FROM orders o
LEFT JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.total_amount
HAVING ABS(o.total_amount - COALESCE(SUM(oi.quantity * oi.unit_price), 0)) > 0.01
ORDER BY o.order_id;

-- -----------------------------------------------------------------------------
-- E. Scenario 4 — slow-query symptoms present
-- -----------------------------------------------------------------------------
SELECT '=== E. Scenario 4 (slow query) ===' AS section;

-- 50,000 bulk orders added by dirty-data load
SELECT COUNT(*) AS bulk_orders,
       CASE WHEN COUNT(*) = 50000 THEN 'PASS' ELSE 'FAIL' END AS status
FROM orders
WHERE order_id > 43;

-- No index on order_date or status (they are added by the Scenario 4 fix)
SELECT 'order_date' AS column_name,
       CASE WHEN COUNT(*) = 0 THEN 'PASS (unindexed)' ELSE 'FAIL (already indexed)' END AS status
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = 'company_db' AND TABLE_NAME = 'orders' AND COLUMN_NAME = 'order_date'
UNION ALL
SELECT 'status',
       CASE WHEN COUNT(*) = 0 THEN 'PASS (unindexed)' ELSE 'FAIL (already indexed)' END
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = 'company_db' AND TABLE_NAME = 'orders' AND COLUMN_NAME = 'status';

-- -----------------------------------------------------------------------------
-- F. Scenario 5 — all products at ×1.10 vs clean seed
-- -----------------------------------------------------------------------------
SELECT '=== F. Scenario 5 (all prices ×1.10) ===' AS section;

-- All 20 products should match seed_price * 1.10 (rounded to 2 dp)
SELECT COUNT(*) AS products_at_bumped_price,
       CASE WHEN COUNT(*) = 20 THEN 'PASS' ELSE 'FAIL' END AS status
FROM products p
JOIN (
    SELECT 1 AS product_id, 24.99 AS seed_price UNION ALL
    SELECT 2, 79.99 UNION ALL SELECT 3, 229.00 UNION ALL
    SELECT 4, 39.50 UNION ALL SELECT 5, 149.99 UNION ALL
    SELECT 6, 19.99 UNION ALL SELECT 7, 12.50 UNION ALL
    SELECT 8, 8.75  UNION ALL SELECT 9, 4.99  UNION ALL
    SELECT 10, 6.50 UNION ALL SELECT 11, 4.25 UNION ALL
    SELECT 12, 32.00 UNION ALL SELECT 13, 14.75 UNION ALL
    SELECT 14, 9.90 UNION ALL SELECT 15, 109.00 UNION ALL
    SELECT 16, 11.99 UNION ALL SELECT 17, 74.50 UNION ALL
    SELECT 18, 21.99 UNION ALL SELECT 19, 189.00 UNION ALL
    SELECT 20, 29.99
) s ON s.product_id = p.product_id
WHERE ABS(p.unit_price - ROUND(s.seed_price * 1.10, 2)) < 0.01;

-- -----------------------------------------------------------------------------
-- G. Cross-cutting integrity (all should be 0)
-- -----------------------------------------------------------------------------
SELECT '=== G. Integrity invariants ===' AS section;

SELECT 'orphan order_items -> products' AS check_name, COUNT(*) AS rows,
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM order_items oi
LEFT JOIN products p ON p.product_id = oi.product_id
WHERE p.product_id IS NULL
UNION ALL
SELECT 'orphan transactions -> orders', COUNT(*),
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM transactions t
LEFT JOIN orders o ON o.order_id = t.order_id
WHERE o.order_id IS NULL
UNION ALL
SELECT 'orphan orders -> customers', COUNT(*),
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
FROM orders o
LEFT JOIN customers c ON c.customer_id = o.customer_id
WHERE c.customer_id IS NULL;

-- -----------------------------------------------------------------------------
-- Done
-- -----------------------------------------------------------------------------
SELECT '=== Verification complete. Review PASS/FAIL above. ===' AS summary;