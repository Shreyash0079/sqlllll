-- =============================================================
-- FILE: sql/03_etl/02_populate_dimensions.sql
-- PURPOSE: Clean staging data and load dim_customer, dim_product,
--          and dim_seller with NULL handling and deduplication
-- =============================================================

-- ============================================================
-- 1. POPULATE dim_customer
-- ============================================================
-- The staging table has one row per ORDER, not per unique customer.
-- customer_unique_id is the true person; customer_id changes per order.
-- We keep one customer_id per unique customer (the most recent one).

TRUNCATE TABLE warehouse.dim_customer RESTART IDENTITY CASCADE;

INSERT INTO warehouse.dim_customer (
    customer_id,
    customer_unique_id,
    city,
    state,
    zip_code_prefix
)
WITH ranked_customers AS (
    SELECT
        customer_id,
        customer_unique_id,
        -- Clean the city: trim whitespace, title-case
        INITCAP(TRIM(customer_city))    AS city,
        UPPER(TRIM(customer_state))     AS state,
        TRIM(customer_zip_code_prefix)  AS zip_code_prefix,
        -- Rank by customer_unique_id to keep only one row per real customer
        ROW_NUMBER() OVER (
            PARTITION BY customer_unique_id
            ORDER BY customer_id    -- deterministic tie-break
        ) AS rn
    FROM staging.stg_customers
    WHERE customer_id        IS NOT NULL
      AND customer_unique_id IS NOT NULL
)
SELECT
    customer_id,
    customer_unique_id,
    city,
    state,
    zip_code_prefix
FROM ranked_customers
WHERE rn = 1;   -- deduplicate: keep one row per real customer

SELECT COUNT(*) AS customers_loaded FROM warehouse.dim_customer;


-- ============================================================
-- 2. POPULATE dim_product
-- ============================================================
-- Join products with the English category translation.
-- Use COALESCE to handle NULL category names gracefully.

TRUNCATE TABLE warehouse.dim_product RESTART IDENTITY CASCADE;

INSERT INTO warehouse.dim_product (
    product_id,
    category_name_pt,
    category_name_en,
    product_weight_g,
    product_length_cm,
    product_height_cm,
    product_width_cm
)
WITH deduplicated_products AS (
    SELECT
        product_id,
        product_category_name,
        -- Cast numeric fields; default to NULL if not a valid number
        NULLIF(TRIM(product_weight_g), '')::NUMERIC     AS product_weight_g,
        NULLIF(TRIM(product_length_cm), '')::NUMERIC    AS product_length_cm,
        NULLIF(TRIM(product_height_cm), '')::NUMERIC    AS product_height_cm,
        NULLIF(TRIM(product_width_cm), '')::NUMERIC     AS product_width_cm,
        ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY product_id) AS rn
    FROM staging.stg_products
    WHERE product_id IS NOT NULL
)
SELECT
    p.product_id,
    -- Default 'unknown' when category is missing
    COALESCE(TRIM(p.product_category_name), 'unknown')      AS category_name_pt,
    COALESCE(TRIM(t.product_category_name_english), 'unknown') AS category_name_en,
    p.product_weight_g,
    p.product_length_cm,
    p.product_height_cm,
    p.product_width_cm
FROM deduplicated_products p
LEFT JOIN staging.stg_product_category_name_translation t
       ON LOWER(TRIM(p.product_category_name)) = LOWER(TRIM(t.product_category_name))
WHERE p.rn = 1;   -- deduplicate

SELECT COUNT(*) AS products_loaded FROM warehouse.dim_product;


-- ============================================================
-- 3. POPULATE dim_seller
-- ============================================================

TRUNCATE TABLE warehouse.dim_seller RESTART IDENTITY CASCADE;

INSERT INTO warehouse.dim_seller (
    seller_id,
    city,
    state,
    zip_code_prefix
)
WITH deduplicated_sellers AS (
    SELECT
        seller_id,
        INITCAP(TRIM(seller_city))   AS city,
        UPPER(TRIM(seller_state))    AS state,
        TRIM(seller_zip_code_prefix) AS zip_code_prefix,
        ROW_NUMBER() OVER (PARTITION BY seller_id ORDER BY seller_id) AS rn
    FROM staging.stg_sellers
    WHERE seller_id IS NOT NULL
)
SELECT
    seller_id,
    city,
    state,
    zip_code_prefix
FROM deduplicated_sellers
WHERE rn = 1;

SELECT COUNT(*) AS sellers_loaded FROM warehouse.dim_seller;
