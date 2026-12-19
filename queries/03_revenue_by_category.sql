-- =============================================================================
-- 03_revenue_by_category.sql
-- =============================================================================
-- Baseline support query: revenue grouped by product category.
--
-- Why this matters in support work:
--   Finance and management ask for category-level revenue to review which
--   product lines are performing. Support is often the first stop when the
--   numbers "don't look right", so this query is also a starting point for
--   reconciling reported revenue against the underlying order data.
--
-- Notes:
--   * Revenue is calculated from order_items (quantity * unit_price) rather
--     than orders.total_amount. That is the source of truth for what was
--     actually sold, and it keeps the query immune to Scenario 3 drift where
--     orders.total_amount no longer matches its line items.
--   * Only fulfilled revenue is counted (orders with status IN ('closed',
--     'shipped')). Cancelled orders are excluded; open orders are excluded
--     because the money has not been collected yet. 
--   * unit_price on order_items is the price at time of sale, so historical
--     revenue is preserved even if products.unit_price later changes
--     (e.g. Scenario 5's +10 % update does not distort this report).
-- =============================================================================

USE company_db;

-- -----------------------------------------------------------------------------
-- 1. Revenue by category (count of orders, units sold, total revenue).
-- -----------------------------------------------------------------------------
SELECT
    p.category,
    COUNT(DISTINCT o.order_id)                 AS orders_with_category,
    SUM(oi.quantity)                           AS units_sold,
    ROUND(SUM(oi.quantity * oi.unit_price), 2) AS total_revenue
FROM order_items oi
JOIN orders   o ON o.order_id   = oi.order_id
JOIN products p ON p.product_id = oi.product_id
WHERE o.status IN ('closed', 'shipped')
GROUP BY p.category
ORDER BY total_revenue DESC;

-- -----------------------------------------------------------------------------
-- 2. Revenue by category with a share-of-total percentage.
--    Uses a window function (MySQL 8.0+) so the total does not need a
--    separate query or subquery.
-- -----------------------------------------------------------------------------
SELECT
    p.category,
    ROUND(SUM(oi.quantity * oi.unit_price), 2) AS total_revenue,
    ROUND(
        100.0 * SUM(oi.quantity * oi.unit_price)
        / SUM(SUM(oi.quantity * oi.unit_price)) OVER (),
        2
    ) AS pct_of_total
FROM order_items oi
JOIN orders   o ON o.order_id   = oi.order_id
JOIN products p ON p.product_id = oi.product_id
WHERE o.status IN ('closed', 'shipped')
GROUP BY p.category
ORDER BY total_revenue DESC;
