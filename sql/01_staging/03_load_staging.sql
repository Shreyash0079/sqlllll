-- =============================================================
-- FILE: sql/01_staging/03_load_staging.sql
-- PURPOSE: Load all CSV files into staging tables using COPY
--
-- IMPORTANT BEFORE YOU RUN:
--   1. Download the Olist dataset from Kaggle:
--      https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
--   2. Unzip all CSV files into the data/raw/ folder of this project
--   3. Replace every '/absolute/path/to/data/raw/' below with the
--      actual absolute path on your machine.
--      Windows example:  C:/Users/YourName/ecommerce-analytics-warehouse/data/raw/
--      Linux/Mac example: /home/yourname/ecommerce-analytics-warehouse/data/raw/
--   4. Run this script connected to ecommerce_dw
--
-- The COPY command requires the PostgreSQL SERVER to read the file,
-- so the path must be accessible by the postgres process.
-- If you get a permission error, use \copy (psql meta-command) instead:
--   \copy staging.stg_orders FROM 'relative/path/file.csv' CSV HEADER;
-- =============================================================

-- Set a variable for the data directory (works in psql)
-- Replace this path with your own absolute path
\set data_dir '/absolute/path/to/data/raw/'

-- -------------------------
-- Load orders
-- -------------------------
TRUNCATE TABLE staging.stg_orders;
COPY staging.stg_orders
FROM :'data_dir' || 'olist_orders_dataset.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS orders_loaded FROM staging.stg_orders;

-- -------------------------
-- Load order items
-- -------------------------
TRUNCATE TABLE staging.stg_order_items;
COPY staging.stg_order_items
FROM :'data_dir' || 'olist_order_items_dataset.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS order_items_loaded FROM staging.stg_order_items;

-- -------------------------
-- Load customers
-- -------------------------
TRUNCATE TABLE staging.stg_customers;
COPY staging.stg_customers
FROM :'data_dir' || 'olist_customers_dataset.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS customers_loaded FROM staging.stg_customers;

-- -------------------------
-- Load products
-- -------------------------
TRUNCATE TABLE staging.stg_products;
COPY staging.stg_products
FROM :'data_dir' || 'olist_products_dataset.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS products_loaded FROM staging.stg_products;

-- -------------------------
-- Load product category translations
-- -------------------------
TRUNCATE TABLE staging.stg_product_category_name_translation;
COPY staging.stg_product_category_name_translation
FROM :'data_dir' || 'product_category_name_translation.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS translations_loaded FROM staging.stg_product_category_name_translation;

-- -------------------------
-- Load sellers
-- -------------------------
TRUNCATE TABLE staging.stg_sellers;
COPY staging.stg_sellers
FROM :'data_dir' || 'olist_sellers_dataset.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS sellers_loaded FROM staging.stg_sellers;

-- -------------------------
-- Load order payments
-- -------------------------
TRUNCATE TABLE staging.stg_order_payments;
COPY staging.stg_order_payments
FROM :'data_dir' || 'olist_order_payments_dataset.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS payments_loaded FROM staging.stg_order_payments;

-- -------------------------
-- Load order reviews
-- -------------------------
TRUNCATE TABLE staging.stg_order_reviews;
COPY staging.stg_order_reviews
FROM :'data_dir' || 'olist_order_reviews_dataset.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS reviews_loaded FROM staging.stg_order_reviews;

-- -------------------------
-- Load geolocation
-- -------------------------
TRUNCATE TABLE staging.stg_geolocation;
COPY staging.stg_geolocation
FROM :'data_dir' || 'olist_geolocation_dataset.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

SELECT COUNT(*) AS geolocation_loaded FROM staging.stg_geolocation;

-- -------------------------
-- Quick sanity check: row counts for all staging tables
-- -------------------------
SELECT 'stg_orders'            AS table_name, COUNT(*) AS row_count FROM staging.stg_orders
UNION ALL
SELECT 'stg_order_items',                      COUNT(*) FROM staging.stg_order_items
UNION ALL
SELECT 'stg_customers',                        COUNT(*) FROM staging.stg_customers
UNION ALL
SELECT 'stg_products',                         COUNT(*) FROM staging.stg_products
UNION ALL
SELECT 'stg_sellers',                          COUNT(*) FROM staging.stg_sellers
UNION ALL
SELECT 'stg_order_payments',                   COUNT(*) FROM staging.stg_order_payments
UNION ALL
SELECT 'stg_order_reviews',                    COUNT(*) FROM staging.stg_order_reviews
UNION ALL
SELECT 'stg_geolocation',                      COUNT(*) FROM staging.stg_geolocation
ORDER BY table_name;
