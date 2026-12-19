# Scenario 3: Missing Records

**Database:** `company_db` | **Tables:** `orders`, `order_items`, `employees`
**Related queries:** `queries/04_inactive_employees.sql`, `queries/05_orphan_audit.sql`

## Problem

Three support tickets arrive in the same week:

1. Order #41 shows on a customer's account but not in the order-management report.
2. Last quarter's revenue summary is short by a few hundred pounds, and line items exist for orders that can't be found in `orders`.
3. Finance flagged five orders whose stored total doesn't match the sum of their line items.

They look unrelated, but the common thread is that **rows that should be visible are silently excluded from reports and joins**.

## Investigation

### A. Order exists but is missing from the employee report

The report uses an `INNER JOIN` to `employees`. Check which orders it drops:

```sql
SELECT o.order_id, o.employee_id
FROM orders o
LEFT JOIN employees e ON e.employee_id = o.employee_id
WHERE e.employee_id IS NULL;
```

Orders 41, 42 and 43 have `employee_id = NULL`. They are unassigned (e.g. self-service portal orders), so the join drops them. The data is fine; the report is wrong.

### B. Line items with no parent order

Run the orphan audit from `queries/05_orphan_audit.sql`:

```sql
SELECT oi.order_item_id, oi.order_id, oi.quantity, oi.unit_price
FROM order_items oi
LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL;
```

| order_item_id | order_id | unit_price |
|---|---|---|
| 87 | 9001 | 24.99 |
| 88 | 9002 | 79.99 |
| 89 | 9003 | 229.00 |

These point at orders that don't exist, so any `orders JOIN order_items` revenue report drops them. That accounts for **£333.98** of the shortfall. A foreign key exists, so the rows could only get in with `FOREIGN_KEY_CHECKS = 0` (e.g. a legacy import or restore).

### C. Stored totals that don't match line items

```sql
SELECT o.order_id,
       o.total_amount AS stored_total,
       ROUND(COALESCE(SUM(oi.quantity * oi.unit_price), 0), 2) AS line_item_total
FROM orders o
LEFT JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.total_amount
HAVING ABS(o.total_amount - COALESCE(SUM(oi.quantity * oi.unit_price), 0)) > 0.01;
```

| order_id | stored_total | line_item_total | drift |
|---|---|---|---|
| 30 | 398.99 | 378.99 | 20.00 |
| 10 | 199.00 | 189.00 | 10.00 |
| 40 | 50.00 | 58.74 | -8.74 |
| 15 | 40.00 | 42.50 | -2.50 |
| 34 | 49.99 | 49.00 | 0.99 |

`total_amount` is a denormalised copy of the line-item sum. These five orders were edited directly by a support agent and the total was never refreshed.

## Root Cause

| Defect | Immediate cause | Underlying weakness |
|---|---|---|
| A: orders 41-43 missing from report | Report uses `INNER JOIN employees` | `orders.employee_id` is nullable by design, so reports must use `LEFT JOIN` |
| B: orphan items 87-89 | Inserted with `FOREIGN_KEY_CHECKS = 0` | No periodic orphan audit |
| C: five wrong totals | Direct edits skipped `total_amount` | Denormalised column with no trigger, constraint or reconciliation job |

No automated integrity check exists for any of these. The system relies on every writer doing the right thing.

## Resolution

### Fix A: change the report, not the data

```sql
SELECT e.employee_id,
       CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
       COUNT(o.order_id)   AS orders_handled,
       SUM(o.total_amount) AS total_value
FROM employees e
LEFT JOIN orders o ON o.employee_id = e.employee_id
GROUP BY e.employee_id, e.first_name, e.last_name
ORDER BY orders_handled DESC;
```

Also add an "unassigned orders" tile to the dashboard (see `queries/04_inactive_employees.sql`).

### Fix B: archive, then delete the orphans

```sql
START TRANSACTION;

CREATE TABLE IF NOT EXISTS order_items_orphan_archive LIKE order_items;

INSERT INTO order_items_orphan_archive
SELECT oi.* FROM order_items oi
LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL;

DELETE oi FROM order_items oi
LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL;

COMMIT;
```

If the business can identify the missing parent orders, recreate them and repoint the items instead. The archive table keeps that option open.

### Fix C: recompute the totals

```sql
UPDATE orders o
LEFT JOIN (
    SELECT order_id, SUM(quantity * unit_price) AS total
    FROM order_items
    GROUP BY order_id
) t ON o.order_id = t.order_id
SET o.total_amount = COALESCE(t.total, 0.00);
```

### Prevent recurrence

- **Reports:** use `LEFT JOIN` to `employees` and comment the nullable column in the query.
- **Imports:** any script that disables FK checks must finish by running `queries/05_orphan_audit.sql` and fail if it returns rows.
- **Totals:** schedule a nightly reconcile:

```sql
CREATE EVENT IF NOT EXISTS ev_reconcile_order_totals
ON SCHEDULE EVERY 1 DAY
STARTS CURRENT_TIMESTAMP + INTERVAL 1 HOUR
DO
  UPDATE orders o
  JOIN (
      SELECT order_id, SUM(quantity * unit_price) AS total
      FROM order_items
      GROUP BY order_id
  ) t ON t.order_id = o.order_id
  SET o.total_amount = t.total
  WHERE ABS(o.total_amount - t.total) > 0.01;
```

If events aren't allowed in your environment, run the same query from cron or `scripts/verify.sh`.

## Verification

```sql
-- B: no orphaned items (expect 0 rows)
SELECT oi.order_item_id
FROM order_items oi
LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL;

-- C: no drifted totals (expect 0 rows)
SELECT o.order_id
FROM orders o
LEFT JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.total_amount
HAVING ABS(o.total_amount - COALESCE(SUM(oi.quantity * oi.unit_price), 0)) > 0.01;
```

- **A:** orders 41-43 still have no employee (expected, since the fix was in the report). Re-run the rewritten report: orders across all employees plus unassigned orders should equal `SELECT COUNT(*) FROM orders`.
- **Revenue:** compare `queries/03_revenue_by_category.sql` against `SELECT ROUND(SUM(quantity * unit_price), 2) FROM order_items`. The £333.98 gap should be gone.
- **Event:** `SHOW EVENTS LIKE 'ev_reconcile_order_totals'` should show `ENABLED`.

## Lessons Learned

- **"Missing record" is usually a join or filter, not a vanished row.** Run the opposite `LEFT JOIN ... IS NULL` query before assuming data loss.
- **Nullable foreign keys and `INNER JOIN` don't mix.** Document nullable FKs and use `LEFT JOIN` where the child is optional.
- **`FOREIGN_KEY_CHECKS = 0` is a loaded gun.** Make the orphan audit part of the script, not a manual step.
- **Denormalised columns need a reconcile job.** Either compute on read, or schedule a reconcile and alert on drift.
