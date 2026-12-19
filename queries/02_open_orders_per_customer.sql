-- =============================================================================
-- 02_open_orders_per_customer.sql
-- =============================================================================
-- Baseline support query: count open orders per customer.
--
-- Why this matters in support work:
--   Operations and account managers regularly ask "which customers have
--   outstanding orders right now?" This drives follow-up calls, shipping
--   escalations, and SLA reporting.
--
-- Notes:
--   * "Open" is defined here as status IN ('open', 'shipped') — orders that
--     have not yet reached a terminal state (closed or cancelled).
--   * Uses LEFT JOIN so customers with zero open orders still appear with
--     a count of 0. This is the correct shape for a report; use INNER JOIN
--     only when you explicitly want to hide zero-count customers.
--   * Aggregation is done on orders only; joining order_items here would
--     multiply rows and inflate counts. If a per-order total is needed later,
--     aggregate order_items in a separate query or subquery.
-- =============================================================================

USE company_db;

-- -----------------------------------------------------------------------------
-- 1. Open order count per customer (all customers, including zero).
-- -----------------------------------------------------------------------------
SELECT
    c.customer_id,
    CONCAT(c.first_name, ' ', c.last_name) AS customer_name,
    c.email,
    c.city,
    COUNT(o.order_id)                      AS open_order_count
FROM customers c
LEFT JOIN orders o
       ON o.customer_id = c.customer_id
      AND o.status IN ('open', 'shipped')
GROUP BY c.customer_id, c.first_name, c.last_name, c.email, c.city
ORDER BY open_order_count DESC, c.customer_id;

-- -----------------------------------------------------------------------------
-- 2. Customers who actually have at least one open order (filtered report).
-- -----------------------------------------------------------------------------
SELECT
    c.customer_id,
    CONCAT(c.first_name, ' ', c.last_name) AS customer_name,
    COUNT(o.order_id)                      AS open_order_count,
    SUM(o.total_amount)                    AS open_order_value
FROM customers c
JOIN orders o
  ON o.customer_id = c.customer_id
 AND o.status IN ('open', 'shipped')
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY open_order_value DESC;