-- =============================================================================
-- company_db — Seed Data (clean baseline, Nigerian company context)
-- =============================================================================
-- Fictional company: NaijaTrade Ltd (Lagos-based online electronics and
-- office supplies retailer). Names, cities, and phone numbers are Nigerian.
--
-- Loaded by scripts/setup.sh after 01_schema.sql.
-- All records are intentionally "clean": valid foreign keys, unique emails,
-- no duplicates, and orders.total_amount matching the sum of their line items.
-- The deliberate problems for the five scenarios are injected later by
-- 03_dirty_data.sql.
--
-- Row counts: 20 customers, 8 employees, 20 products, 40 orders,
--             80 order_items, 44 transactions.
-- =============================================================================

USE company_db;
SET NAMES utf8mb4;

START TRANSACTION;

-- -----------------------------------------------------------------------------
-- customers (20)
-- -----------------------------------------------------------------------------
INSERT INTO customers (customer_id, first_name, last_name, email, phone, city, created_at) VALUES
(1,  'Adewale',    'Adeyemi',   'adewale.adeyemi@example.com',    '+234 803 123 4501', 'Lagos',        '2023-01-10 08:00:00'),
(2,  'Chidinma',   'Okeke',     'chidinma.okeke@example.com',     '+234 806 234 5602', 'Abuja',        '2023-01-12 09:15:00'),
(3,  'Emeka',      'Nwosu',     'emeka.nwosu@example.com',        '+234 809 345 6703', 'Port Harcourt','2023-02-03 10:30:00'),
(4,  'Fatima',     'Bello',     'fatima.bello@example.com',       '+234 802 456 7804', 'Kano',         '2023-02-18 11:00:00'),
(5,  'Babatunde',  'Adebayo',   'babatunde.adebayo@example.com',  '+234 805 567 8905', 'Ibadan',       '2023-03-05 09:45:00'),
(6,  'Ngozi',      'Eze',       'ngozi.eze@example.com',          '+234 807 678 9006', 'Enugu',        '2023-03-22 14:20:00'),
(7,  'Ibrahim',    'Musa',      'ibrahim.musa@example.com',       '+234 803 789 0107', 'Kaduna',       '2023-04-09 08:50:00'),
(8,  'Funmilayo',  'Ajayi',     'funmilayo.ajayi@example.com',    '+234 808 890 1208', 'Akure',        '2023-04-25 13:10:00'),
(9,  'Chinedu',    'Obi',       'chinedu.obi@example.com',        '+234 806 901 2309', 'Onitsha',      '2023-05-14 10:05:00'),
(10, 'Aisha',      'Abdullahi', 'aisha.abdullahi@example.com',    '+234 809 012 3410', 'Sokoto',       '2023-06-01 15:40:00'),
(11, 'Olumide',    'Adeyinka',  'olumide.adeyinka@example.com',   '+234 802 123 4511', 'Abeokuta',     '2023-06-19 09:30:00'),
(12, 'Yetunde',    'Bakare',    'yetunde.bakare@example.com',     '+234 805 234 5612', 'Ilorin',       '2023-07-07 12:00:00'),
(13, 'Musa',       'Danjuma',   'musa.danjuma@example.com',       '+234 807 345 6713', 'Jos',          '2023-07-23 16:15:00'),
(14, 'Chioma',     'Uche',      'chioma.uche@example.com',        '+234 803 456 7814', 'Owerri',       '2023-08-11 08:25:00'),
(15, 'Segun',      'Ojo',       'segun.ojo@example.com',          '+234 808 567 8915', 'Warri',        '2023-08-30 11:50:00'),
(16, 'Halima',     'Sani',      'halima.sani@example.com',        '+234 806 678 9016', 'Uyo',          '2023-09-15 14:05:00'),
(17, 'Kelechi',    'Nnamdi',    'kelechi.nnamdi@example.com',     '+234 809 789 0117', 'Aba',          '2023-10-02 10:40:00'),
(18, 'Bisi',       'Adekunle',  'bisi.adekunle@example.com',      '+234 802 890 1218', 'Benin City',   '2023-10-20 13:55:00'),
(19, 'Tunde',      'Oladipo',   'tunde.oladipo@example.com',      '+234 805 901 2319', 'Calabar',      '2023-11-08 09:10:00'),
(20, 'Amaka',      'Chukwu',    'amaka.chukwu@example.com',       '+234 807 012 3420', 'Makurdi',      '2023-11-27 15:25:00');

-- -----------------------------------------------------------------------------
-- employees (8)
-- employee 8 is inactive; employees 5 and 6 (Warehouse) never handle orders.
-- -----------------------------------------------------------------------------
INSERT INTO employees (employee_id, first_name, last_name, email, department, hire_date, is_active) VALUES
(1, 'Chiamaka', 'Obi',      'chiamaka.obi@company.ng',     'Sales',      '2021-03-15', 1),
(2, 'Ibrahim',  'Lawal',    'ibrahim.lawal@company.ng',    'Sales',      '2021-09-01', 1),
(3, 'Funke',    'Adebayo',  'funke.adebayo@company.ng',    'Support',    '2022-01-10', 1),
(4, 'Nnamdi',   'Okafor',   'nnamdi.okafor@company.ng',    'Support',    '2022-06-20', 1),
(5, 'Aisha',    'Mohammed', 'aisha.mohammed@company.ng',   'Warehouse',  '2022-11-05', 1),
(6, 'Emeka',    'Eze',      'emeka.eze@company.ng',        'Warehouse',  '2023-02-14', 1),
(7, 'Tolu',     'Adeyemi',  'tolu.adeyemi@company.ng',     'Sales',      '2023-07-01', 1),
(8, 'Bello',    'Usman',    'bello.usman@company.ng',      'Management', '2020-05-01', 0);

-- -----------------------------------------------------------------------------
-- products (20)
-- -----------------------------------------------------------------------------
INSERT INTO products (product_id, sku, product_name, category, unit_price, stock_qty) VALUES
(1,  'SKU-1001', 'Wireless Mouse',               'Electronics', 24.99,  150),
(2,  'SKU-1002', 'Mechanical Keyboard',          'Electronics', 79.99,   80),
(3,  'SKU-1003', '27-inch Monitor',              'Electronics', 229.00,  40),
(4,  'SKU-1004', 'USB-C Hub',                    'Electronics', 39.50,  120),
(5,  'SKU-1005', 'Noise-Cancelling Headphones',  'Electronics', 149.99,  60),
(6,  'SKU-2001', 'Ankara Laptop Sleeve',         'Accessories', 19.99,  200),
(7,  'SKU-2002', 'Phone Stand',                  'Accessories', 12.50,  300),
(8,  'SKU-2003', 'Cable Organiser',              'Accessories',  8.75,  500),
(9,  'SKU-2004', 'Webcam Cover',                 'Accessories',  4.99,  600),
(10, 'SKU-3001', 'A4 Notebook',                  'Office',       6.50,  400),
(11, 'SKU-3002', 'Gel Pen Pack',                 'Office',       4.25,  800),
(12, 'SKU-3003', 'Rechargeable Desk Lamp',       'Office',      32.00,   90),
(13, 'SKU-3004', 'Document Tray',                'Office',      14.75,  110),
(14, 'SKU-3005', 'Whiteboard Marker Set',        'Office',       9.90,  250),
(15, 'SKU-4001', '1TB External SSD',             'Storage',    109.00,   70),
(16, 'SKU-4002', '64GB USB Flash Drive',         'Storage',     11.99,  350),
(17, 'SKU-4003', '2TB Portable HDD',             'Storage',     74.50,   55),
(18, 'SKU-4004', 'microSD Card 128GB',           'Storage',     21.99,  180),
(19, 'SKU-4005', 'NAS Enclosure',                'Storage',    189.00,   25),
(20, 'SKU-4006', 'External DVD Drive',           'Storage',     29.99,   45);

-- -----------------------------------------------------------------------------
-- orders (40)
-- total_amount is left at its default (0.00) here and populated below
-- from order_items so the clean baseline is guaranteed consistent.
-- -----------------------------------------------------------------------------
INSERT INTO orders (order_id, customer_id, employee_id, order_date, status) VALUES
(1,  1,  1, '2024-01-08 10:15:00', 'closed'),
(2,  2,  2, '2024-01-12 09:30:00', 'shipped'),
(3,  3,  1, '2024-01-20 14:05:00', 'closed'),
(4,  4,  7, '2024-02-02 11:40:00', 'closed'),
(5,  5,  2, '2024-02-14 16:20:00', 'shipped'),
(6,  6,  3, '2024-02-25 10:00:00', 'closed'),
(7,  7,  1, '2024-03-03 12:10:00', 'cancelled'),
(8,  8,  7, '2024-03-18 09:55:00', 'shipped'),
(9,  9,  2, '2024-03-27 15:30:00', 'closed'),
(10, 10, 4, '2024-04-06 13:45:00', 'closed'),
(11, 11, 1, '2024-04-19 10:25:00', 'shipped'),
(12, 12, 7, '2024-05-02 11:15:00', 'closed'),
(13, 13, 2, '2024-05-16 14:40:00', 'open'),
(14, 14, 3, '2024-05-29 09:20:00', 'shipped'),
(15, 15, 4, '2024-06-10 16:05:00', 'closed'),
(16, 16, 1, '2024-06-24 10:50:00', 'closed'),
(17, 17, 7, '2024-07-05 12:35:00', 'cancelled'),
(18, 18, 2, '2024-07-19 15:10:00', 'shipped'),
(19, 19, 1, '2024-08-01 09:45:00', 'closed'),
(20, 20, 3, '2024-08-15 13:25:00', 'closed'),
(21, 1,  4, '2024-08-29 11:05:00', 'shipped'),
(22, 2,  1, '2024-09-12 14:50:00', 'closed'),
(23, 3,  7, '2024-09-26 10:35:00', 'closed'),
(24, 4,  2, '2024-10-08 16:15:00', 'shipped'),
(25, 5,  3, '2024-10-22 09:05:00', 'closed'),
(26, 6,  1, '2024-11-04 12:45:00', 'closed'),
(27, 7,  4, '2024-11-18 15:55:00', 'shipped'),
(28, 8,  2, '2024-12-02 10:20:00', 'closed'),
(29, 9,  7, '2024-12-16 13:35:00', 'closed'),
(30, 10, 1, '2024-12-30 11:50:00', 'shipped'),
(31, 11, 3, '2025-01-10 09:40:00', 'open'),
(32, 12, 2, '2025-01-21 14:15:00', 'open'),
(33, 13, 4, '2025-01-30 10:55:00', 'shipped'),
(34, 14, 1, '2025-02-07 16:25:00', 'closed'),
(35, 15, 7, '2025-02-14 09:35:00', 'open'),
(36, 16, 2, '2025-02-21 13:05:00', 'shipped'),
(37, 17, 3, '2025-02-27 11:30:00', 'closed'),
(38, 18, 1, '2025-03-03 15:20:00', 'open'),
(39, 19, 4, '2025-03-07 10:10:00', 'shipped'),
(40, 20, 2, '2025-03-10 14:45:00', 'open');

-- -----------------------------------------------------------------------------
-- order_items (80)
-- unit_price is the price at time of sale, taken from the catalogue.
-- -----------------------------------------------------------------------------
INSERT INTO order_items (order_item_id, order_id, product_id, quantity, unit_price) VALUES
(1,  1,  1,  2,  24.99),
(2,  1,  6,  1,  19.99),
(3,  2,  2,  1,  79.99),
(4,  2,  7,  2,  12.50),
(5,  2,  8,  3,   8.75),
(6,  3,  3,  1, 229.00),
(7,  3,  4,  1,  39.50),
(8,  4,  10, 4,   6.50),
(9,  4,  11, 5,   4.25),
(10, 5,  5,  1, 149.99),
(11, 5,  15, 1, 109.00),
(12, 6,  12, 1,  32.00),
(13, 6,  13, 2,  14.75),
(14, 7,  16, 2,  11.99),
(15, 8,  17, 1,  74.50),
(16, 8,  18, 2,  21.99),
(17, 9,  9,  3,   4.99),
(18, 9,  1,  1,  24.99),
(19, 10, 19, 1, 189.00),
(20, 11, 20, 1,  29.99),
(21, 11, 2,  1,  79.99),
(22, 12, 14, 3,   9.90),
(23, 12, 10, 2,   6.50),
(24, 13, 4,  1,  39.50),
(25, 13, 8,  2,   8.75),
(26, 14, 5,  1, 149.99),
(27, 14, 3,  1, 229.00),
(28, 15, 11, 10,  4.25),
(29, 16, 15, 1, 109.00),
(30, 16, 17, 1,  74.50),
(31, 16, 18, 1,  21.99),
(32, 17, 6,  2,  19.99),
(33, 18, 7,  1,  12.50),
(34, 18, 9,  2,   4.99),
(35, 19, 12, 2,  32.00),
(36, 19, 13, 1,  14.75),
(37, 19, 14, 2,   9.90),
(38, 20, 1,  1,  24.99),
(39, 20, 2,  1,  79.99),
(40, 20, 4,  1,  39.50),
(41, 21, 3,  2, 229.00),
(42, 22, 16, 4,  11.99),
(43, 22, 18, 1,  21.99),
(44, 23, 5,  2, 149.99),
(45, 23, 15, 1, 109.00),
(46, 24, 19, 1, 189.00),
(47, 24, 20, 1,  29.99),
(48, 25, 10, 5,   6.50),
(49, 25, 11, 5,   4.25),
(50, 26, 8,  4,   8.75),
(51, 26, 9,  2,   4.99),
(52, 27, 17, 2,  74.50),
(53, 28, 1,  3,  24.99),
(54, 28, 2,  1,  79.99),
(55, 29, 12, 1,  32.00),
(56, 29, 14, 1,   9.90),
(57, 30, 3,  1, 229.00),
(58, 30, 5,  1, 149.99),
(59, 31, 6,  1,  19.99),
(60, 31, 7,  1,  12.50),
(61, 32, 15, 2, 109.00),
(62, 32, 16, 2,  11.99),
(63, 33, 4,  2,  39.50),
(64, 33, 8,  1,   8.75),
(65, 34, 13, 2,  14.75),
(66, 34, 10, 3,   6.50),
(67, 35, 18, 3,  21.99),
(68, 36, 1,  1,  24.99),
(69, 36, 2,  1,  79.99),
(70, 36, 20, 1,  29.99),
(71, 37, 5,  1, 149.99),
(72, 37, 3,  1, 229.00),
(73, 38, 7,  2,  12.50),
(74, 38, 9,  1,   4.99),
(75, 38, 6,  1,  19.99),
(76, 39, 11, 6,   4.25),
(77, 39, 14, 4,   9.90),
(78, 40, 12, 1,  32.00),
(79, 40, 13, 1,  14.75),
(80, 40, 16, 1,  11.99);

-- -----------------------------------------------------------------------------
-- Derive orders.total_amount from the line items (clean baseline)
-- -----------------------------------------------------------------------------
UPDATE orders o
LEFT JOIN (
    SELECT order_id, SUM(quantity * unit_price) AS total
    FROM order_items
    GROUP BY order_id
) t ON o.order_id = t.order_id
SET o.total_amount = COALESCE(t.total, 0.00);

-- -----------------------------------------------------------------------------
-- transactions (44)
--   2 failed attempts  (orders 9 and 24, same day as the order)
--   40 primary entries (paid for shipped/closed/cancelled, pending for open)
--   2 refunds          (cancelled orders 7 and 17, three days after the order)
-- Payment methods reflect common Nigerian channels: card, bank transfer, cash.
-- -----------------------------------------------------------------------------
INSERT INTO transactions (order_id, amount, payment_method, status, created_at)
SELECT order_id, total_amount,
       CASE order_id % 3 WHEN 0 THEN 'card' WHEN 1 THEN 'transfer' ELSE 'cash' END,
       'failed',
       order_date
FROM orders
WHERE order_id IN (9, 24);

INSERT INTO transactions (order_id, amount, payment_method, status, created_at)
SELECT order_id, total_amount,
       CASE order_id % 3 WHEN 0 THEN 'card' WHEN 1 THEN 'transfer' ELSE 'cash' END,
       CASE WHEN status = 'open' THEN 'pending' ELSE 'paid' END,
       DATE_ADD(order_date, INTERVAL 1 DAY)
FROM orders;

INSERT INTO transactions (order_id, amount, payment_method, status, created_at)
SELECT order_id, total_amount,
       CASE order_id % 3 WHEN 0 THEN 'card' WHEN 1 THEN 'transfer' ELSE 'cash' END,
       'refunded',
       DATE_ADD(order_date, INTERVAL 3 DAY)
FROM orders
WHERE status = 'cancelled';

COMMIT;