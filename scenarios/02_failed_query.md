# Scenario 2: Failed Database Query

**Database:** `company_db` | **Tables:** `customers`, `employees`
**Related query:** ad hoc, "which employees are also customers?"

## Problem

A report request asks for **employees who also have a customer account** (for staff-discount auditing). The query fails immediately:

```sql
SELECT e.employee_id,
       CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
       e.email,
       c.customer_id
FROM employees e
JOIN customers c ON c.email = e.email;
```

```text
ERROR 1267 (HY000): Illegal mix of collations
(utf8mb4_0900_ai_ci,IMPLICIT) and (utf8mb4_unicode_ci,IMPLICIT)
for operation '='
```

The same query works in staging, so the ticket reads: "works on test, fails in production."

## Investigation

**1. Isolate the failure.** Each table can be queried on its own (`SELECT COUNT(*)` works on both). Only the join on `c.email = e.email` fails.

**2. Compare the column collations:**

```sql
SELECT TABLE_NAME, COLUMN_NAME, CHARACTER_SET_NAME, COLLATION_NAME
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = 'company_db'
  AND TABLE_NAME IN ('customers', 'employees')
  AND COLUMN_NAME = 'email';
```

| TABLE_NAME | COLUMN_NAME | COLLATION_NAME |
|---|---|---|
| customers | email | utf8mb4_0900_ai_ci |
| employees | email | utf8mb4_unicode_ci |

The collations differ. In MySQL 8, comparing two columns with different collations and equal coercibility raises ERROR 1267.

**3. Find the odd one out.** `SHOW CREATE TABLE employees` shows an explicit `COLLATE utf8mb4_unicode_ci` on `email`. `customers.email` simply inherits the schema default (`utf8mb4_0900_ai_ci`).

**4. Confirm the overlap is real** by forcing a matching collation:

```sql
SELECT e.employee_id,
       CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
       c.customer_id
FROM employees e
JOIN customers c
  ON c.email COLLATE utf8mb4_unicode_ci = e.email;
```

Two rows: employee 3 (Funke Adebayo) is customer 29, and employee 4 (Nnamdi Okafor) is customer 30.

## Root Cause

A column-level collation override was applied when `employees` was created, while `customers` kept the schema default. MySQL won't silently pick a winner, so any query comparing the two columns errors. Staging worked because both tables there were created from the same DDL. The override looks like a copy-paste leftover, since every other character column uses `utf8mb4_0900_ai_ci`.

## Resolution

Pick one option, not both.

**Option A: make the query explicit (quick fix).** Add a `COLLATE` clause to the join, as in step 4 above. This unblocks the report but every future query on these columns must remember to do the same.

**Option B: align the schema (recommended).** Change `employees.email` to the schema default:

```sql
ALTER TABLE employees
    MODIFY email VARCHAR(120) CHARACTER SET utf8mb4
                              COLLATE utf8mb4_0900_ai_ci;
```

MySQL rebuilds the `UNIQUE` index on `employees.email` automatically under the new collation. The original query then runs unchanged, with no `COLLATE` clause. (Changing `customers.email` to `utf8mb4_unicode_ci` would also work, but it's the wrong direction: `utf8mb4_0900_ai_ci` is the schema default and the more modern collation in MySQL 8.)

## Verification

1. **The original query works.** Re-run it verbatim. Expected: 2 rows (employee 3 / customer 29 and employee 4 / customer 30) and no ERROR 1267.
2. **Collations match.** Re-run the `information_schema` query. Both columns should show `utf8mb4_0900_ai_ci`.
3. **Nothing regressed.** Run `./scripts/verify.sh` and confirm row counts match the baseline.
4. **Prevent recurrence.** Add a schema review rule: every `VARCHAR` column uses the database default collation unless an override is documented in `docs/architecture.md`.

## Lessons Learned

- **ERROR 1267 usually means a column-level collation override.** Check `information_schema.COLUMNS` first.
- **Fix the schema, not the query.** A `COLLATE` clause in a join is a tourniquet that every new query must repeat.
- **DDL drift between environments stays hidden** until a query compares the affected columns. Generate DDL from one source of truth so staging and production can't diverge.
