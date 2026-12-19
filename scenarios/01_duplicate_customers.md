# Scenario 1: Duplicate Customer Records

**Database:** `company_db` | **Tables:** `customers`, `orders`
**Related query:** `queries/01_customer_lookup.sql`

## Problem

A support ticket reports that **Adewale Adeyemi** appears multiple times in the system. His orders are split across the duplicate accounts, so his order history is incomplete and the dashboard's customer count is inflated. **Chidinma Okeke**, **Emeka Nwosu** and **Amina Yusuf** are affected too (Amina's accounts have no email).

## Investigation

**1. Confirm the symptom.** Compare the row count to distinct normalised emails:

```sql
SELECT COUNT(*) AS total_customers,
       COUNT(DISTINCT LOWER(TRIM(email))) AS distinct_emails
FROM customers;
```

**2. Find duplicate groups by email:**

```sql
SELECT LOWER(TRIM(email)) AS normalised_email,
       COUNT(*) AS occurrences,
       GROUP_CONCAT(customer_id ORDER BY customer_id) AS customer_ids
FROM customers
WHERE email IS NOT NULL
GROUP BY LOWER(TRIM(email))
HAVING COUNT(*) > 1;
```

| normalised_email | occurrences | customer_ids |
|---|---|---|
| adewale.adeyemi@example.com | 4 | 1,21,22,23 |
| chidinma.okeke@example.com | 3 | 2,24,25 |
| emeka.nwosu@example.com | 2 | 3,26 |

The duplicates differ only by letter case, stray whitespace, or a shortened first name ("Ade").

**3. Find duplicates with no email.** `GROUP BY` doesn't group NULLs, so search by phone:

```sql
SELECT phone, COUNT(*) AS occurrences, GROUP_CONCAT(customer_id) AS ids
FROM customers
WHERE phone IS NOT NULL
GROUP BY phone
HAVING COUNT(*) > 1;
```

Customers 27 and 28 (both Amina Yusuf) share `+234 803 111 2222`.

**4. Check the orders.** Some orders point at duplicate IDs (22, 24, 26) instead of the original accounts (1, 2, 3). The app looks orders up by `customer_id`, which explains the missing history.

## Root Cause

1. **No uniqueness enforcement.** `customers.email` is nullable with no `UNIQUE` constraint, so the same person could sign up repeatedly.
2. **No input normalisation.** Emails weren't trimmed or lower-cased, so `Adewale.Adeyemi@EXAMPLE.COM` looked different from `adewale.adeyemi@example.com`.

## Resolution

Run everything in one transaction so a failure can't leave orders pointing at deleted customers. Keep the lowest `customer_id` in each group.

```sql
START TRANSACTION;

-- Back up rows to be removed
CREATE TABLE IF NOT EXISTS customers_dup_archive LIKE customers;
INSERT INTO customers_dup_archive
SELECT * FROM customers WHERE customer_id IN (21,22,23,24,25,26,28);

-- Reassign orders to the surviving customer
UPDATE orders SET customer_id = 1  WHERE customer_id IN (21,22,23);
UPDATE orders SET customer_id = 2  WHERE customer_id IN (24,25);
UPDATE orders SET customer_id = 3  WHERE customer_id = 26;
UPDATE orders SET customer_id = 27 WHERE customer_id = 28;

-- Normalise emails and remove duplicates
UPDATE customers SET email = LOWER(TRIM(email)) WHERE email IS NOT NULL;
DELETE FROM customers WHERE customer_id IN (21,22,23,24,25,26,28);

-- Prevent recurrence
CREATE UNIQUE INDEX uq_customers_email_normalised
    ON customers ((LOWER(TRIM(email))));

COMMIT;
```

> **Note:** A unique index allows multiple NULLs, so it would not have prevented the Amina duplicate. That needs an application-level check or a unique index on `phone`, if the business guarantees phone is mandatory and unique.

## Verification

```sql
-- 1. No duplicate emails remain (expect 0 rows)
SELECT LOWER(TRIM(email)), COUNT(*)
FROM customers
WHERE email IS NOT NULL
GROUP BY LOWER(TRIM(email))
HAVING COUNT(*) > 1;

-- 2. No orphaned orders (expect 0 rows)
SELECT o.order_id
FROM orders o
LEFT JOIN customers c ON c.customer_id = o.customer_id
WHERE c.customer_id IS NULL;

-- 3. The new constraint works (expect ERROR 1062: Duplicate entry)
INSERT INTO customers (first_name, last_name, email)
VALUES ('Adewale', 'Adeyemi', '  ADEWALE.ADEYEMI@example.com');
```

## Lessons Learned

- **Enforce uniqueness in the schema,** not only in the application.
- **UNIQUE and NULL don't mix as expected.** Nullable identifiers need a secondary check (e.g. phone).
- **Merge, don't just delete.** Reassign child rows and archive removed rows first so you can roll back.
- **Wrap multi-step repairs in a transaction.**
