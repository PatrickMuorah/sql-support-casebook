-- =============================================================================
-- company_db — Schema
-- =============================================================================
-- Companion to docs/architecture.md and docs/ER_diagram.png.
-- Requires MySQL 8.0.16 or later (CHECK constraints enforced from that release).
--
-- Design notes:
--   * Engine: InnoDB (needed for FOREIGN KEY enforcement).
--   * Charset: utf8mb4, default collation utf8mb4_0900_ai_ci.
--   * Deliberate weaknesses for the casebook scenarios are marked with
--     "WEAKNESS:" comments; see docs/architecture.md for the full list.
-- =============================================================================

CREATE DATABASE IF NOT EXISTS company_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE company_db;

-- Drop in reverse dependency order so this file is safe to re-run standalone.
DROP TABLE IF EXISTS transactions;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS employees;
DROP TABLE IF EXISTS customers;

-- -----------------------------------------------------------------------------
-- customers
-- -----------------------------------------------------------------------------
CREATE TABLE customers (
    customer_id  INT          NOT NULL AUTO_INCREMENT,
    first_name   VARCHAR(50)  NOT NULL,
    last_name    VARCHAR(50)  NOT NULL,
    -- WEAKNESS (Scenario 1): no UNIQUE on email; duplicates differ by case
    -- and whitespace. Inherits table collation utf8mb4_0900_ai_ci.
    email        VARCHAR(120) NULL,
    phone        VARCHAR(30)  NULL,
    city         VARCHAR(60)  NULL,
    created_at   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (customer_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- -----------------------------------------------------------------------------
-- employees
-- -----------------------------------------------------------------------------
CREATE TABLE employees (
    employee_id  INT          NOT NULL AUTO_INCREMENT,
    first_name   VARCHAR(50)  NOT NULL,
    last_name    VARCHAR(50)  NOT NULL,
    -- WEAKNESS (Scenario 2): collation deliberately differs from
    -- customers.email (utf8mb4_unicode_ci vs utf8mb4_0900_ai_ci).
    -- Joining customers.email = employees.email raises ERROR 1267.
    email        VARCHAR(120) NULL COLLATE utf8mb4_unicode_ci,
    department   VARCHAR(50)  NULL,
    hire_date    DATE         NULL,
    is_active    TINYINT(1)   NOT NULL DEFAULT 1,
    PRIMARY KEY (employee_id),
    UNIQUE KEY uq_employees_email (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- -----------------------------------------------------------------------------
-- products
-- -----------------------------------------------------------------------------
CREATE TABLE products (
    product_id   INT           NOT NULL AUTO_INCREMENT,
    sku          VARCHAR(30)   NOT NULL,
    product_name VARCHAR(120)  NOT NULL,
    category     VARCHAR(50)   NULL,
    unit_price   DECIMAL(10,2) NOT NULL,
    stock_qty    INT           NOT NULL DEFAULT 0,
    PRIMARY KEY (product_id),
    UNIQUE KEY uq_products_sku (sku),
    CONSTRAINT chk_products_unit_price CHECK (unit_price >= 0),
    CONSTRAINT chk_products_stock_qty  CHECK (stock_qty  >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- -----------------------------------------------------------------------------
-- orders
-- -----------------------------------------------------------------------------
CREATE TABLE orders (
    order_id     INT           NOT NULL AUTO_INCREMENT,
    customer_id  INT           NOT NULL,
    -- WEAKNESS (Scenario 3): NULL allowed; INNER JOIN employees drops
    -- unassigned orders. LEFT JOIN is needed to list every order.
    employee_id  INT           NULL,
    -- WEAKNESS (Scenario 4): order_date is intentionally unindexed.
    order_date   DATETIME      NOT NULL,
    -- WEAKNESS (Scenario 4): status is intentionally unindexed.
    status       VARCHAR(20)   NOT NULL DEFAULT 'open',
    -- Denormalised copy of SUM(order_items.quantity * order_items.unit_price).
    -- Kept deliberately so drift can be detected (Scenario 3).
    total_amount DECIMAL(12,2) NOT NULL DEFAULT 0.00,
    PRIMARY KEY (order_id),
    KEY idx_orders_customer (customer_id),
    KEY idx_orders_employee (employee_id),
    CONSTRAINT fk_orders_customer
        FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    CONSTRAINT fk_orders_employee
        FOREIGN KEY (employee_id) REFERENCES employees(employee_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- -----------------------------------------------------------------------------
-- order_items
-- -----------------------------------------------------------------------------
CREATE TABLE order_items (
    order_item_id INT           NOT NULL AUTO_INCREMENT,
    order_id      INT           NOT NULL,
    product_id    INT           NOT NULL,
    quantity      INT           NOT NULL,
    unit_price    DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (order_item_id),
    KEY idx_order_items_order   (order_id),
    KEY idx_order_items_product (product_id),
    CONSTRAINT fk_order_items_order
        FOREIGN KEY (order_id)   REFERENCES orders(order_id),
    CONSTRAINT fk_order_items_product
        FOREIGN KEY (product_id) REFERENCES products(product_id),
    CONSTRAINT chk_order_items_quantity   CHECK (quantity   >  0),
    CONSTRAINT chk_order_items_unit_price CHECK (unit_price >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- -----------------------------------------------------------------------------
-- transactions
-- -----------------------------------------------------------------------------
CREATE TABLE transactions (
    transaction_id INT           NOT NULL AUTO_INCREMENT,
    order_id       INT           NOT NULL,
    amount         DECIMAL(12,2) NOT NULL,
    payment_method VARCHAR(30)   NULL,
    status         VARCHAR(20)   NOT NULL DEFAULT 'pending',
    created_at     DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (transaction_id),
    KEY idx_transactions_order (order_id),
    CONSTRAINT fk_transactions_order
        FOREIGN KEY (order_id) REFERENCES orders(order_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;