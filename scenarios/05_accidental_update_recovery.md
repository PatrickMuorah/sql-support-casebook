# Scenario 5: Accidental Data Modification

**Database:** `company_db` | **Tables:** `products` (and downstream `orders`, `order_items`)
**Related queries:** ad hoc reconciliation against backup / binary log

## Problem

A ticket arrives titled **"All product prices are wrong."** Every product on the catalogue page is 10% higher than yesterday. A junior support agent admits running an `UPDATE` to raise *Electronics* prices and forgetting the `WHERE` clause. Autocommit is on, so the change is live.

What ran:

```sql
UPDATE products SET unit_price = unit_price * 1.10;
```

What was intended:

```sql
UPDATE products SET unit_price = unit_price * 1.10 WHERE category = 'Electronics';
```

## Investigation

**1. Confirm the damage.** Compare rows against the seed data (`database/02_seed_data.sql`):

| product_id | product_name | expected | current |
|---|---|---|---|
| 1 | Wireless Mouse | 24.99 | 27.49 |
| 10 | A4 Notebook | 6.50 | 7.15 |
| 20 | External DVD Drive | 29.99 | 32.99 |

Each current price is `ROUND(expected * 1.10, 2)`, so all 20 rows got a 10% uplift.

**2. Check whether a rollback is possible.**

```sql
SHOW VARIABLES LIKE 'autocommit';   -- ON
```

With autocommit on, the `UPDATE` committed the moment it finished. There is no open transaction, so `ROLLBACK` does nothing.

**3. Find the statement in the binary log.**

```sql
SHOW VARIABLES LIKE 'log_bin';          -- ON
SHOW VARIABLES LIKE 'binlog_format';    -- ROW
```

```bash
mysqlbinlog --verbose --base64-output=DECODE-ROWS \
    /var/lib/mysql/mysql-bin.000001 \
    | grep -A3 -B1 "UPDATE \`company_db\`.\`products\`"
```

The output shows an `UPDATE` block for all 20 product IDs with before and after row images (`@5` is `unit_price`). This confirms the ×1.10 multiplier, the missing `WHERE`, and the log position (`end_log_pos`) needed for recovery.

**4. Check what wasn't affected.** `order_items.unit_price` stores the price at time of sale, so historical order totals are correct:

```sql
SELECT COUNT(*), MIN(unit_price), MAX(unit_price) FROM order_items;  -- unchanged
```

Only `products.unit_price` needs restoring.

## Root Cause

1. **No `WHERE` clause** on an `UPDATE` against a production table, so every row changed.
2. **Autocommit was on and no `START TRANSACTION` was used,** so the change was permanent the instant it ran.

The structural weakness is that a production account could issue a bare `UPDATE` with no safety net: no `sql_safe_updates`, no transaction wrapper, and no review of manual DML.

## Resolution

### 1. Contain

Block writes to `products` while recovering (reads still work):

```sql
LOCK TABLES products WRITE;
```

### 2. Recover the old prices

**Option A: point-in-time replay from the binary log.** Restore the latest backup to a scratch instance, then replay up to just before the bad statement:

```bash
mysqlbinlog --start-position=4 \
    --stop-position=<end_log_pos_of_bad_update> \
    /var/lib/mysql/mysql-bin.000001 \
    | mysql -u root -p company_db
```

Any other changes in the same log window are replayed too, which is fine here because the bad statement is the last event.

**Option B (faster, lower risk): corrective `UPDATE`s from the before-images.**

```sql
START TRANSACTION;

UPDATE products SET unit_price = 24.99  WHERE product_id = 1;
UPDATE products SET unit_price = 79.99  WHERE product_id = 2;
UPDATE products SET unit_price = 229.00 WHERE product_id = 3;
UPDATE products SET unit_price = 39.50  WHERE product_id = 4;
UPDATE products SET unit_price = 149.99 WHERE product_id = 5;
UPDATE products SET unit_price = 19.99  WHERE product_id = 6;
UPDATE products SET unit_price = 12.50  WHERE product_id = 7;
UPDATE products SET unit_price = 8.75   WHERE product_id = 8;
UPDATE products SET unit_price = 4.99   WHERE product_id = 9;
UPDATE products SET unit_price = 6.50   WHERE product_id = 10;
UPDATE products SET unit_price = 4.25   WHERE product_id = 11;
UPDATE products SET unit_price = 32.00  WHERE product_id = 12;
UPDATE products SET unit_price = 14.75  WHERE product_id = 13;
UPDATE products SET unit_price = 9.90   WHERE product_id = 14;
UPDATE products SET unit_price = 109.00 WHERE product_id = 15;
UPDATE products SET unit_price = 11.99  WHERE product_id = 16;
UPDATE products SET unit_price = 74.50  WHERE product_id = 17;
UPDATE products SET unit_price = 21.99  WHERE product_id = 18;
UPDATE products SET unit_price = 189.00 WHERE product_id = 19;
UPDATE products SET unit_price = 29.99  WHERE product_id = 20;

-- Verify (see below), then:
COMMIT;
```

In practice, generate these statements from the `mysqlbinlog` output. Use Option A if `binlog_format = STATEMENT`, since before-images aren't available.

### 3. (Optional) Apply the intended change correctly

```sql
START TRANSACTION;

UPDATE products
SET unit_price = ROUND(unit_price * 1.10, 2)
WHERE category = 'Electronics';

SELECT ROW_COUNT();   -- expect 5; if not, ROLLBACK and recheck the predicate

COMMIT;
```

### 4. Release the lock

```sql
UNLOCK TABLES;
```

### 5. Prevent recurrence

1. **Enable `sql_safe_updates`** so `UPDATE`/`DELETE` without a key-column `WHERE` is rejected (ERROR 1175):

   ```sql
   SET GLOBAL sql_safe_updates = 1;   -- or persist in my.cnf under [mysqld]
   ```

2. **Transaction-first policy.** Wrap every manual change in `START TRANSACTION ... COMMIT` so it can be rolled back.
3. **Separate read and write roles.** Support staff should have `SELECT` only; grant write access per incident through a change-managed role.

## Verification

1. **Prices match the baseline.** Compare `products` to the expected values in `database/02_seed_data.sql`. Expect **0 rows** with a difference over 0.01:

   ```sql
   SELECT p.product_id, p.unit_price, s.expected_price
   FROM products p
   JOIN (
       SELECT 1 AS product_id, 24.99 AS expected_price UNION ALL
       SELECT 2, 79.99 UNION ALL SELECT 3, 229.00 UNION ALL
       SELECT 4, 39.50 UNION ALL SELECT 5, 149.99
       -- ... continue for product IDs 6-20 ...
   ) s ON s.product_id = p.product_id
   WHERE ABS(p.unit_price - s.expected_price) > 0.01;
   ```

2. **If the Electronics change was applied,** products 1-5 should be 27.49, 87.99, 251.90, 43.45 and 164.99, and all other rows should match the seed data.
3. **Downstream data is intact.** `order_items` values are unchanged from before the incident.
4. **The catalogue page** shows the correct prices.
5. **Controls are in place:**

   ```sql
   SHOW VARIABLES LIKE 'sql_safe_updates';   -- expect ON
   SHOW GRANTS FOR 'support'@'%';            -- expect SELECT only
   ```

   The original bad statement should now fail with ERROR 1175.

## Lessons Learned

- **Autocommit is on by default.** `ROLLBACK` only works if `START TRANSACTION` came first. Afterwards the only options are the binary log or a backup.
- **The binary log is the recovery mechanism.** `mysqlbinlog --verbose --base64-output=DECODE-ROWS` shows the before and after image of every row.
- **A `WHERE` clause isn't optional on production DML.** Pair `sql_safe_updates` with a transaction and a row-count check.
- **Separate read and write roles.** Granting write access for ten minutes is far cheaper than recovering a full-table update.
- **`order_items.unit_price` is a snapshot, `products.unit_price` is live.** Storing the sale price on the line item limited the blast radius to the catalogue.
