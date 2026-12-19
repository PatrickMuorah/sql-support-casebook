-- =============================================================================
-- 04_inactive_employees.sql
-- =============================================================================
-- Baseline support query: employees with no recent orders (and inactive staff).
--
-- Why this matters in support work:
--   Support and management periodically review staff activity: who has gone
--   quiet, who is inactive on the payroll, and whether any orders were left
--   unassigned because no one picked them up (Scenario 3).
--
-- Notes:
--   * "Recent" is defined as the last 30 days. The interval is parameterised
--     at the top of each query as `INTERVAL 30 DAY`; change it if needed.
--   * Uses LEFT JOIN so employees with zero orders in the window still appear.
--   * Rows where orders.employee_id IS NULL are excluded from employee stats
--     by definition (there is no employee to attribute them to). A separate
--     query lists those unassigned orders for Scenario 3 follow-up.
--   * is_active is included so an already-deactivated employee (employee 8)
--     can be distinguished from an active employee who simply has no recent
--     orders (employees 5 and 6, Warehouse).
-- =============================================================================

USE company_db;

-- -----------------------------------------------------------------------------
-- 1. Employees with no orders in the last 30 days (includes inactive staff).
-- -----------------------------------------------------------------------------
SELECT
    e.employee_id,
    CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
    e.department,
    e.is_active,
    e.hire_date,
    MAX(o.order_date)                      AS last_order_date,
    DATEDIFF('2025-03-10', MAX(o.order_date)) AS days_since_last_order
FROM employees e
LEFT JOIN orders o
       ON o.employee_id = e.employee_id
      AND o.order_date >= DATE_SUB('2025-03-10', INTERVAL 30 DAY)
GROUP BY e.employee_id, e.first_name, e.last_name, e.department, e.is_active, e.hire_date
HAVING MAX(o.order_date) IS NULL
ORDER BY e.is_active DESC, e.department, e.employee_id;

-- -----------------------------------------------------------------------------
-- 2. Inactive employees (is_active = 0), regardless of order history.
-- -----------------------------------------------------------------------------
SELECT
    e.employee_id,
    CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
    e.email,
    e.department,
    e.hire_date,
    COUNT(o.order_id)   AS lifetime_orders,
    MAX(o.order_date)   AS last_order_date
FROM employees e
LEFT JOIN orders o ON o.employee_id = e.employee_id
WHERE e.is_active = 0
GROUP BY e.employee_id, e.first_name, e.last_name, e.email, e.department, e.hire_date
ORDER BY e.employee_id;
