-- =============================================================================
-- 01_customer_lookup.sql
-- =============================================================================
-- Baseline support query: look up a customer by email address.
--
-- Why this matters in support work:
--   Support agents receive "I can't log in / I can't find my orders" tickets
--   with nothing but an email address. This is the first query run on almost
--   every customer-facing ticket.
--
-- Notes:
--   * Uses LOWER(TRIM(...)) on the input, not on the column, so a future index
--     on customers.email (or a functional index on LOWER(TRIM(email))) can
--     still be used by the optimiser.
--   * Returns ALL matches, not just one. On the clean baseline there is at
--     most one row; after 03_dirty_data.sql the duplicates from Scenario 1
--     surface here, which is exactly the symptom the Scenario 1 ticket
--     describes ("John/Adewale appears more than once").
--   * Replace the placeholder email below before running.
-- =============================================================================

USE company_db;

-- -----------------------------------------------------------------------------
-- 1. Primary lookup: find every customer whose email matches (case- and
--    whitespace-insensitive).
-- -----------------------------------------------------------------------------
SELECT
    customer_id,
    first_name,
    last_name,
    email,
    phone,
    city,
    created_at
FROM customers
WHERE LOWER(TRIM(email)) = LOWER(TRIM('adewale.adeyemi@example.com'))
ORDER BY customer_id;

-- -----------------------------------------------------------------------------
-- 2. Companion lookup: same customer's orders, so the agent can answer
--    "where is my order?" in the same conversation.
--    Uses LEFT JOIN so a customer with zero orders still returns one row.
-- -----------------------------------------------------------------------------
SELECT
    c.customer_id,
    CONCAT(c.first_name, ' ', c.last_name) AS customer_name,
    c.email,
    o.order_id,
    o.order_date,
    o.status,
    o.total_amount
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE LOWER(TRIM(c.email)) = LOWER(TRIM('adewale.adeyemi@example.com'))
ORDER BY o.order_date DESC;

-- -----------------------------------------------------------------------------
-- 3. Duplicate detection (support use: "customer says they have two accounts").
--    Lists every email that appears more than once after normalisation, so
--    the agent can see the full duplicate group at a glance.
-- -----------------------------------------------------------------------------
SELECT
    LOWER(TRIM(email))                     AS normalised_email,
    COUNT(*)                               AS occurrences,
    GROUP_CONCAT(customer_id ORDER BY customer_id) AS customer_ids
FROM customers
WHERE email IS NOT NULL
GROUP BY LOWER(TRIM(email))
HAVING COUNT(*) > 1
ORDER BY occurrences DESC, normalised_email;