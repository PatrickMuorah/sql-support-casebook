-- =============================================================================
-- 05_orphan_audit.sql
-- =============================================================================
-- Baseline support query: detect orphaned and inconsistent records across
-- company_db.
--
-- Why this matters in support work:
--   Orphans are rows whose parent record no longer exists (or was never
--   created). They are invisible to INNER JOINs and silently corrupt reports.
--   This audit is the go-to query whenever a ticket says "record X is missing
--   from the report / from my account" (Scenario 3).
--
-- Notes:
--   * Each check uses a LEFT JOIN / anti-join pattern: keep every child row,
--     then filter for those whose parent is NULL. This works even when
--     FOREIGN_KEY_CHECKS was temporarily disabled and the FK constraint was
--     bypassed on insert.
--   * A NULL result set for a check means "no orphans of this kind".
--   * The final check audits orders.total_amount drift, which is a logical
--     inconsistency rather than a true FK orphan but is caught by the same
--     "record is missing from the report" symptom.
-- =============================================================================

USE company_db;

-- -----------------------------------------------------------------------------
-- 1. Orphan order_items: line items whose order_id no longer exists in orders.
-- -----------------------------------------------------------------------------
SELECT
    oi.order_item_id,
    oi.order_id,
    oi.product_id,
    oi.quantity,
    oi.unit_price
FROM order_items oi
LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL
ORDER BY oi.order_item_id;

-- -----------------------------------------------------------------------------
-- 2. Orphan order_items: line items whose product_id no longer exists.
-- -----------------------------------------------------------------------------
SELECT
    oi.order_item_id,
    oi.order_id,
    oi.product_id,
    oi.quantity,
    oi.unit_price
FROM order_items oi
LEFT JOIN products p ON p.product_id = oi.product_id
WHERE p.product_id IS NULL
ORDER BY oi.order_item_id;

-- -----------------------------------------------------------------------------
-- 3. Orphan transactions: payment rows whose order_id no longer exists.
-- -----------------------------------------------------------------------------
SELECT
    t.transaction_id,
    t.order_id,
    t.amount,
    t.payment_method,
    t.status,
    t.created_at
FROM transactions t
LEFT JOIN orders o ON o.order_id = t.order_id
WHERE o.order_id IS NULL
ORDER BY t.transaction_id;

-- -----------------------------------------------------------------------------
-- 4. Unassigned orders: employee_id is NULL, so `orders INNER JOIN employees`
--    silently drops them.
-- -----------------------------------------------------------------------------
SELECT
    o.order_id,
    o.customer_id,
    o.order_date,
    o.status,
    o.total_amount
FROM orders o
WHERE o.employee_id IS NULL
ORDER BY o.order_date;

-- -----------------------------------------------------------------------------
-- 5. Orders whose stored total_amount drifts from the sum of their line items.
-- -----------------------------------------------------------------------------
SELECT
    o.order_id,
    o.total_amount                                AS stored_total,
    ROUND(COALESCE(SUM(oi.quantity * oi.unit_price), 0), 2) AS line_item_total,
    ROUND(o.total_amount - COALESCE(SUM(oi.quantity * oi.unit_price), 0), 2) AS drift
FROM orders o
LEFT JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.total_amount
HAVING ABS(o.total_amount - COALESCE(SUM(oi.quantity * oi.unit_price), 0)) > 0.01
ORDER BY ABS(drift) DESC;

-- -----------------------------------------------------------------------------
-- 6. Empty orders: orders with zero line items (also suspicious — an order
--    that was never completed or whose children were deleted).
-- -----------------------------------------------------------------------------
SELECT
    o.order_id,
    o.customer_id,
    o.employee_id,
    o.order_date,
    o.status,
    o.total_amount
FROM orders o
LEFT JOIN order_items oi ON oi.order_id = o.order_id
WHERE oi.order_item_id IS NULL
ORDER BY o.order_id;