# Scenario 4: Slow Database Queries

**Database:** `company_db` | **Tables:** `orders`, `customers`
**Related query:** ad hoc, monthly order summary report

## Problem

Finance reports that the **monthly order summary report** (every order for a given month, with customer name and total) now takes **8-12 seconds** to render. It used to be sub-second, and the query itself hasn't changed. The customer-facing order search page is slow when filtering by date range too.

## Investigation

**1. Reproduce the slow query.** The report runs something like this for January 2025:

```sql
SELECT o.order_id, o.order_date, o.status, o.total_amount,
       CONCAT(c.first_name, ' ', c.last_name) AS customer_name
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_date >= '2025-01-01'
  AND o.order_date <  '2025-02-01'
  AND o.status IN ('shipped', 'closed')
ORDER BY o.order_date DESC;
```

Prefix it with `EXPLAIN ANALYZE` (MySQL 8.0.18+) to see the plan and real timing. Baseline: **~450 ms warm, ~8 s on the first run** after a restart.

**2. Read the plan:**

```text
-> Sort: o.order_date DESC
    -> Nested loop inner join
        -> Filter: (o.status in ('shipped','closed'))
            -> Table scan on o  (rows=50043)
        -> Single-row index lookup on c using PRIMARY
```

Two red flags: a **full table scan** of `orders` (all 50,043 rows) and a **filesort** for `ORDER BY order_date DESC`. Before the bulk load (~43 orders) this query ran in under 1 ms, so the problem is table size.

**3. Check the indexes:**

```sql
SHOW INDEX FROM orders;
```

| Key_name | Column_name |
|---|---|
| PRIMARY | order_id |
| idx_orders_customer | customer_id |
| idx_orders_employee | employee_id |

There is no index on `order_date` or `status`, and the existing ones don't help because the report filters on neither customer nor employee.

## Root Cause

`orders` grew from ~43 to ~50,043 rows in one bulk load, and two missing indexes became expensive:

- **No index on `order_date`.** The month range has nothing to seek with, so MySQL reads every row.
- **No index on `status`.** The `IN ('shipped','closed')` filter runs row by row. It matches about 95% of bulk orders, so `order_date` is the real selector.
- **No index to supply the order,** so rows arrive in primary-key order and need a filesort.

The query text didn't change. The data grew past the point where a scan was cheap.

## Resolution

Add one composite index that matches the query's shape (range on `order_date`, filter on `status`, sort by `order_date DESC`):

```sql
CREATE INDEX idx_orders_date_status
    ON orders (order_date DESC, status);
```

- `order_date` comes first because the date range is the most selective predicate.
- `status` second lets the filter run on the index without visiting the base table.
- `DESC` matches the `ORDER BY`, so no filesort is needed.

InnoDB builds the index online, so the table stays available. Run `ANALYZE TABLE orders;` afterwards to refresh statistics.

Re-run the report query **unchanged**. The fix is in the schema, not the SQL. The pagination `COUNT(*)` benefits too, since it becomes an index-only range scan.

> **Tip:** if the CSV export variant uses `SELECT *`, switch it to an explicit column list so it can use the index efficiently.

## Verification

**Plan, before and after:**

| | type | key | rows | Extra |
|---|---|---|---|---|
| Before | ALL | NULL | 50043 | Using where; Using filesort |
| After | range | idx_orders_date_status | ~2124 | Using index condition |

Confirm that `type` goes from `ALL` to `range`, `rows` drops from ~50k to ~2k, and `Using filesort` disappears.

**Timing:**

| | warm average (5 runs) | first run after restart |
|---|---|---|
| Before | ~450 ms | ~8 s |
| After | ~10 ms | ~40 ms |

**Other checks:**

- Run `./scripts/verify.sh` and re-time `queries/01_customer_lookup.sql` and `queries/03_revenue_by_category.sql` to confirm nothing regressed.
- Confirm the optimiser uses the index: `EXPLAIN FORMAT=JSON` should show `"key": "idx_orders_date_status"`. If not, run `ANALYZE TABLE orders;` and retry.

**Catch the next one early** by enabling the slow query log:

```ini
[mysqld]
slow_query_log = ON
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 1
```

You can also use `SET GLOBAL slow_query_log = 'ON';`, but that needs `SYSTEM_VARIABLES_ADMIN` or `SUPER`.

## Lessons Learned

- **"It got slow" usually means the table outgrew a cheap scan.** `EXPLAIN ANALYZE` against real data volumes makes this visible.
- **Match the index to the query shape:** range column first, filter second, sort direction to match `ORDER BY`.
- **`Using filesort` is a red flag.** Removing it is often the biggest single win.
- **Measure before and after under the same cache conditions.** Warm timings hide buffer-pool cost, and first-run timings hide the index benefit.
- **Turn on the slow query log** so the exact SQL and duration are captured automatically.
