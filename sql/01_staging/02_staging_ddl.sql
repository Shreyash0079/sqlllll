-- =============================================================
-- FILE: sql/01_staging/02_staging_ddl.sql
-- PURPOSE: Create all staging tables that mirror the raw CSV files
-- Every column is TEXT so the COPY command never fails on bad data.
-- We clean and cast types in the ETL step later.
-- =============================================================

-- -------------------------
-- Raw orders
-- -------------------------
DROP TABLE IF EXISTS staging.stg_orders CASCADE;
CREATE TABLE staging.stg_orders (
    order_id                        TEXT,
    customer_id                     TEXT,
    order_status                    TEXT,
    order_purchase_timestamp        TEXT,
    order_approved_at               TEXT,
    order_delivered_carrier_date    TEXT,
    order_delivered_customer_date   TEXT,
    order_estimated_delivery_date   TEXT
);

-- -------------------------
-- Raw order items
-- -------------------------
DROP TABLE IF EXISTS staging.stg_order_items CASCADE;
CREATE TABLE staging.stg_order_items (
    order_id            TEXT,
    order_item_id       TEXT,   -- line number within the order (1, 2, 3 …)
    product_id          TEXT,
    seller_id           TEXT,
    shipping_limit_date TEXT,
    price               TEXT,
    freight_value       TEXT
);

-- -------------------------
-- Raw customers
-- -------------------------
DROP TABLE IF EXISTS staging.stg_customers CASCADE;
CREATE TABLE staging.stg_customers (
    customer_id               TEXT,
    customer_unique_id        TEXT,  -- the real de-duped customer ID
    customer_zip_code_prefix  TEXT,
    customer_city             TEXT,
    customer_state            TEXT
);

-- -------------------------
-- Raw products
-- -------------------------
DROP TABLE IF EXISTS staging.stg_products CASCADE;
CREATE TABLE staging.stg_products (
    product_id                  TEXT,
    product_category_name       TEXT,
    product_name_length         TEXT,
    product_description_length  TEXT,
    product_photos_qty          TEXT,
    product_weight_g            TEXT,
    product_length_cm           TEXT,
    product_height_cm           TEXT,
    product_width_cm            TEXT
);

-- -------------------------
-- Raw product category translation (Portuguese -> English)
-- -------------------------
DROP TABLE IF EXISTS staging.stg_product_category_name_translation CASCADE;
CREATE TABLE staging.stg_product_category_name_translation (
    product_category_name           TEXT,
    product_category_name_english   TEXT
);

-- -------------------------
-- Raw sellers
-- -------------------------
DROP TABLE IF EXISTS staging.stg_sellers CASCADE;
CREATE TABLE staging.stg_sellers (
    seller_id               TEXT,
    seller_zip_code_prefix  TEXT,
    seller_city             TEXT,
    seller_state            TEXT
);

-- -------------------------
-- Raw order payments
-- -------------------------
DROP TABLE IF EXISTS staging.stg_order_payments CASCADE;
CREATE TABLE staging.stg_order_payments (
    order_id              TEXT,
    payment_sequential    TEXT,
    payment_type          TEXT,
    payment_installments  TEXT,
    payment_value         TEXT
);

-- -------------------------
-- Raw order reviews
-- -------------------------
DROP TABLE IF EXISTS staging.stg_order_reviews CASCADE;
CREATE TABLE staging.stg_order_reviews (
    review_id               TEXT,
    order_id                TEXT,
    review_score            TEXT,
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TEXT,
    review_answer_timestamp TEXT
);

-- -------------------------
-- Raw geolocation
-- -------------------------
DROP TABLE IF EXISTS staging.stg_geolocation CASCADE;
CREATE TABLE staging.stg_geolocation (
    geolocation_zip_code_prefix TEXT,
    geolocation_lat             TEXT,
    geolocation_lng             TEXT,
    geolocation_city            TEXT,
    geolocation_state           TEXT
);

-- Confirm all tables were created
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'staging'
ORDER BY table_name;
