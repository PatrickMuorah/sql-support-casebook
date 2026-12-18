# Architecture

Design rationale for `company_db`, the database behind the SQL Support Casebook.

![ER diagram](ER_diagram.png)

## Design Goals

- **Realistic.** Mirrors a small sales operation: customers place orders, staff handle them, payments are logged.
- **Normalised (3NF).** Each fact lives in one place; repeating groups (order lines) are split into their own table.
- **Integrity enforced by the database.** Primary keys, foreign keys, `NOT NULL` and `CHECK` constraints catch bad data where possible.
- **Deliberately breakable.** The dirty-data load bypasses or exploits specific weaknesses so each troubleshooting scenario has a real root cause to find.
- **MySQL 8.0.16 or later required.** `CHECK` constraints are only enforced from 8.0.16; earlier 8.0 releases parse them and silently ignore them. Confirm with `SELECT VERSION();`.

## Tables

### customers
Customer master data.

| Column | Type | Notes |
|--------|------|-------|
| `customer_id` | INT, PK, AUTO_INCREMENT | |
| `first_name` | VARCHAR(50), NOT NULL | |
| `last_name` | VARCHAR(50), NOT NULL | |
| `email` | VARCHAR(120), NULL allowed | Intentionally **not** UNIQUE (see Scenario 1). Default collation `utf8mb4_0900_ai_ci` |
| `phone` | VARCHAR(30) | |
| `city` | VARCHAR(60) | |
| `created_at` | DATETIME, DEFAULT CURRENT_TIMESTAMP | |

**Note on `email`:** the column allows `NULL`. If a `UNIQUE` constraint is added later (the Scenario 1 fix), MySQL permits multiple `NULL` values under it, so missing emails will not collide. Existing duplicates must be merged or removed first, and values should be normalised (`TRIM`, `LOWER`) before the constraint is added.

### employees
Staff who process orders.

| Column | Type | Notes |
|--------|------|-------|
| `employee_id` | INT, PK, AUTO_INCREMENT | |
| `first_name` | VARCHAR(50), NOT NULL | |
| `last_name` | VARCHAR(50), NOT NULL | |
| `email` | VARCHAR(120), UNIQUE, `COLLATE utf8mb4_unicode_ci` | Collation deliberately differs from `customers.email` (see Scenario 2) |
| `department` | VARCHAR(50) | |
| `hire_date` | DATE | |
| `is_active` | TINYINT(1), DEFAULT 1 | |

### products
Product catalogue.

| Column | Type | Notes |
|--------|------|-------|
| `product_id` | INT, PK, AUTO_INCREMENT | |
| `sku` | VARCHAR(30), UNIQUE | |
| `product_name` | VARCHAR(120), NOT NULL | |
| `category` | VARCHAR(50) | |
| `unit_price` | DECIMAL(10,2), CHECK (>= 0) | |
| `stock_qty` | INT, DEFAULT 0 | |

### orders
Order header.

| Column | Type | Notes |
|--------|------|-------|
| `order_id` | INT, PK, AUTO_INCREMENT | |
| `customer_id` | INT, NOT NULL, FK → customers | |
| `employee_id` | INT, **NULL allowed**, FK → employees | `NULL` means the order is not yet assigned (see Scenario 3) |
| `order_date` | DATETIME, NOT NULL | Left unindexed on purpose (see Scenario 4) |
| `status` | VARCHAR(20) | `open`, `shipped`, `cancelled`, `closed` |
| `total_amount` | DECIMAL(12,2) | Denormalised: duplicates `SUM(order_items.quantity * order_items.unit_price)` (see note below) |

**Note on `employee_id`:** because it can be `NULL`, `orders INNER JOIN employees` silently drops unassigned orders. Queries that must list every order need a `LEFT JOIN`.

**Note on `total_amount`:** this is an intentional denormalisation, kept so order totals can be read without aggregating line items. The risk is drift: if `order_items` changes and `total_amount` is not updated, the two disagree. The dirty data includes orders where they differ, and Scenario 3 uses a reconciliation query (`total_amount` vs the summed line items) to find them.

### order_items
Order line items; resolves the many-to-many between orders and products.

| Column | Type | Notes |
|--------|------|-------|
| `order_item_id` | INT, PK, AUTO_INCREMENT | |
| `order_id` | INT, FK → orders | |
| `product_id` | INT, FK → products | |
| `quantity` | INT, CHECK (> 0) | |
| `unit_price` | DECIMAL(10,2) | Price at time of sale, not the current catalogue price |

### transactions
Payment and audit log.

| Column | Type | Notes |
|--------|------|-------|
| `transaction_id` | INT, PK, AUTO_INCREMENT | |
| `order_id` | INT, FK → orders | |
| `amount` | DECIMAL(12,2) | |
| `payment_method` | VARCHAR(30) | `card`, `transfer`, `cash` |
| `status` | VARCHAR(20) | `paid`, `pending`, `failed`, `refunded` |
| `created_at` | DATETIME, DEFAULT CURRENT_TIMESTAMP | |

## Relationships

| Parent | Child | Cardinality | Meaning |
|--------|-------|-------------|---------|
| `customers` | `orders` | 1 : N | A customer places many orders |
| `employees` | `orders` | 1 : N | An employee handles many orders |
| `orders` | `order_items` | 1 : N | An order has many line items |
| `products` | `order_items` | 1 : N | A product appears on many lines |
| `orders` | `transactions` | 1 : N | An order can have several payment attempts |

`orders` and `products` are linked many-to-many through `order_items`.

## Design Decisions

- **Price stored on `order_items`.** Historical orders keep the price paid even if `products.unit_price` changes.
- **`transactions` as a log.** Rows are never overwritten; a refund or retry is a new row. This also makes it useful for audit and recovery work.
- **Soft status flags.** Employees use `is_active` rather than being deleted, so historical orders keep a valid `employee_id`.
- **Indexes kept minimal at first.** Only primary keys, foreign keys, and unique constraints exist initially, so Scenario 4 can demonstrate the effect of adding targeted indexes.
- **`total_amount` kept despite being derivable.** It is a flagged, intentional denormalisation (see the note under `orders`), retained so the drift problem can be demonstrated and audited.
- **Nullable where the business allows it.** `orders.employee_id` and `customers.email` accept `NULL`; every other foreign key is `NOT NULL`.

## Deliberate Weaknesses (for the scenarios)

| Scenario | Weakness in the schema or data |
|----------|--------------------------------|
| 1. Duplicate customers | `customers.email` is nullable and has no UNIQUE constraint. Duplicates differ by case (a later UNIQUE would catch these under the case-insensitive default collation) and by stray whitespace (it would not, so trim first) |
| 2. Failed query | `customers.email` uses `utf8mb4_0900_ai_ci` while `employees.email` uses `utf8mb4_unicode_ci`. The query "which employees are also customers" (`JOIN ... ON c.email = e.email`) fails with `ERROR 1267 (HY000): Illegal mix of collations`. Fix: add an explicit `COLLATE` in the join, or align the column collations |
| 3. Missing records | `orders.employee_id` is nullable, so `INNER JOIN employees` drops unassigned orders. The dirty load also runs with `SET FOREIGN_KEY_CHECKS=0`, leaving `order_items` rows that point to deleted orders, and some `total_amount` values no longer match their line items |
| 4. Slow queries | No index on `orders.order_date` or `orders.status`; large seeded row counts |
| 5. Accidental update | An `UPDATE` with no `WHERE` clause, run under InnoDB's default autocommit, so it is committed immediately and cannot be rolled back. Recovery is from the binary log or a prior dump (see below) |

## Recovery Path (Scenario 5)

In MySQL, `ROLLBACK` only undoes work inside an explicit transaction (`START TRANSACTION`). A statement run under autocommit is permanent as soon as it executes, so recovery has to come from elsewhere:

- **Binary log:** requires `log_bin` enabled (the default in MySQL 8.0; check with `SHOW VARIABLES LIKE 'log_bin';`) and `binlog_format = ROW`. Locate the bad statement with `SHOW BINARY LOGS` and `mysqlbinlog --verbose --base64-output=DECODE-ROWS`, then either replay the log up to `--stop-position` just before it, or extract the pre-update row images to build corrective `UPDATE`s.
- **Prior dump:** restore the last `mysqldump` into a scratch database, then copy the affected rows back with a join `UPDATE`. This loses any legitimate changes made since the dump, which is why the binary log is preferred.
- **Prevention:** wrap manual changes in `START TRANSACTION`, check the row count, then `COMMIT` or `ROLLBACK`; consider `SET sql_safe_updates = 1;` to reject `UPDATE`/`DELETE` without a key-based `WHERE`.
