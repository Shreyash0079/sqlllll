-- =============================================================
-- FILE: sql/06_procedures/01_refresh_warehouse.sql
-- PURPOSE: A stored procedure that refreshes the entire warehouse
--          in the correct dependency order, with error handling
--          and a run-log table to track execution history.
--
-- Call it with:  CALL warehouse.refresh_warehouse();
-- =============================================================


-- ============================================================
-- Step 1: Create a log table to track each refresh run
-- This is useful for monitoring and debugging in production.
-- ============================================================
CREATE TABLE IF NOT EXISTS warehouse.etl_run_log (
    run_id          BIGSERIAL    PRIMARY KEY,
    run_started_at  TIMESTAMP    NOT NULL DEFAULT NOW(),
    run_finished_at TIMESTAMP,
    status          VARCHAR(20)  NOT NULL DEFAULT 'RUNNING',  -- RUNNING / SUCCESS / FAILED
    rows_dim_customer   INT,
    rows_dim_product    INT,
    rows_dim_seller     INT,
    rows_fact_orders    INT,
    error_message   TEXT
);


-- ============================================================
-- Step 2: Create the stored procedure
-- ============================================================
CREATE OR REPLACE PROCEDURE warehouse.refresh_warehouse()
LANGUAGE plpgsql
AS $$
DECLARE
    -- Variables to hold row counts
    v_run_id            BIGINT;
    v_customer_count    INT;
    v_product_count     INT;
    v_seller_count      INT;
    v_fact_count        INT;
    v_start_time        TIMESTAMP := NOW();
BEGIN
    -- --------------------------------------------------------
    -- Start a log entry
    -- --------------------------------------------------------
    INSERT INTO warehouse.etl_run_log (status)
    VALUES ('RUNNING')
    RETURNING run_id INTO v_run_id;

    RAISE NOTICE 'ETL refresh started at % (run_id = %)', v_start_time, v_run_id;

    -- --------------------------------------------------------
    -- 1. Populate dim_customer
    -- --------------------------------------------------------
    RAISE NOTICE 'Loading dim_customer...';
    TRUNCATE TABLE warehouse.dim_customer RESTART IDENTITY CASCADE;

    INSERT INTO warehouse.dim_customer (
        customer_id, customer_unique_id, city, state, zip_code_prefix
    )
    WITH ranked AS (
        SELECT
            customer_id,
            customer_unique_id,
            INITCAP(TRIM(customer_city))    AS city,
            UPPER(TRIM(customer_state))     AS state,
            TRIM(customer_zip_code_prefix)  AS zip_code_prefix,
            ROW_NUMBER() OVER (PARTITION BY customer_unique_id ORDER BY customer_id) AS rn
        FROM staging.stg_customers
        WHERE customer_id IS NOT NULL AND customer_unique_id IS NOT NULL
    )
    SELECT customer_id, customer_unique_id, city, state, zip_code_prefix
    FROM ranked WHERE rn = 1;

    GET DIAGNOSTICS v_customer_count = ROW_COUNT;
    RAISE NOTICE 'dim_customer: % rows loaded', v_customer_count;

    -- --------------------------------------------------------
    -- 2. Populate dim_product
    -- --------------------------------------------------------
    RAISE NOTICE 'Loading dim_product...';
    TRUNCATE TABLE warehouse.dim_product RESTART IDENTITY CASCADE;

    INSERT INTO warehouse.dim_product (
        product_id, category_name_pt, category_name_en,
        product_weight_g, product_length_cm, product_height_cm, product_width_cm
    )
    WITH dedup AS (
        SELECT
            product_id,
            product_category_name,
            NULLIF(TRIM(product_weight_g), '')::NUMERIC  AS w,
            NULLIF(TRIM(product_length_cm),'')::NUMERIC  AS l,
            NULLIF(TRIM(product_height_cm),'')::NUMERIC  AS h,
            NULLIF(TRIM(product_width_cm), '')::NUMERIC  AS wd,
            ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY product_id) AS rn
        FROM staging.stg_products WHERE product_id IS NOT NULL
    )
    SELECT
        p.product_id,
        COALESCE(TRIM(p.product_category_name), 'unknown'),
        COALESCE(TRIM(t.product_category_name_english), 'unknown'),
        p.w, p.l, p.h, p.wd
    FROM dedup p
    LEFT JOIN staging.stg_product_category_name_translation t
           ON LOWER(TRIM(p.product_category_name)) = LOWER(TRIM(t.product_category_name))
    WHERE p.rn = 1;

    GET DIAGNOSTICS v_product_count = ROW_COUNT;
    RAISE NOTICE 'dim_product: % rows loaded', v_product_count;

    -- --------------------------------------------------------
    -- 3. Populate dim_seller
    -- --------------------------------------------------------
    RAISE NOTICE 'Loading dim_seller...';
    TRUNCATE TABLE warehouse.dim_seller RESTART IDENTITY CASCADE;

    INSERT INTO warehouse.dim_seller (seller_id, city, state, zip_code_prefix)
    WITH dedup AS (
        SELECT
            seller_id,
            INITCAP(TRIM(seller_city))   AS city,
            UPPER(TRIM(seller_state))    AS state,
            TRIM(seller_zip_code_prefix) AS zip_code_prefix,
            ROW_NUMBER() OVER (PARTITION BY seller_id ORDER BY seller_id) AS rn
        FROM staging.stg_sellers WHERE seller_id IS NOT NULL
    )
    SELECT seller_id, city, state, zip_code_prefix FROM dedup WHERE rn = 1;

    GET DIAGNOSTICS v_seller_count = ROW_COUNT;
    RAISE NOTICE 'dim_seller: % rows loaded', v_seller_count;

    -- --------------------------------------------------------
    -- 4. Populate fact_orders (abbreviated — calls same logic as ETL file)
    -- In production you would call the full ETL CTE from 03_populate_fact_orders.sql
    -- --------------------------------------------------------
    RAISE NOTICE 'Loading fact_orders...';
    TRUNCATE TABLE warehouse.fact_orders RESTART IDENTITY CASCADE;

    INSERT INTO warehouse.fact_orders (
        order_id, order_item_id,
        customer_key, product_key, seller_key,
        order_purchase_date_key, order_delivered_date_key, order_estimated_date_key,
        price, freight_value, payment_value, payment_type,
        review_score, order_status,
        days_to_delivery, days_delivery_vs_estimate
    )
    WITH
    clean_orders AS (
        SELECT order_id, customer_id, order_status,
            NULLIF(TRIM(order_purchase_timestamp),'')::TIMESTAMP      AS purchase_ts,
            NULLIF(TRIM(order_delivered_customer_date),'')::TIMESTAMP AS delivered_ts,
            NULLIF(TRIM(order_estimated_delivery_date),'')::TIMESTAMP AS estimated_ts
        FROM staging.stg_orders
        WHERE order_id IS NOT NULL
          AND NULLIF(TRIM(order_purchase_timestamp),'') IS NOT NULL
          AND NULLIF(TRIM(order_estimated_delivery_date),'') IS NOT NULL
    ),
    agg_pay AS (
        SELECT order_id,
            SUM(NULLIF(TRIM(payment_value),'')::NUMERIC) AS payment_value,
            MAX(CASE WHEN payment_sequential='1' THEN payment_type END) AS payment_type
        FROM staging.stg_order_payments WHERE order_id IS NOT NULL GROUP BY order_id
    ),
    best_rev AS (
        SELECT DISTINCT ON (order_id)
            order_id,
            NULLIF(TRIM(review_score),'')::SMALLINT AS review_score
        FROM staging.stg_order_reviews WHERE order_id IS NOT NULL
        ORDER BY order_id,
                 NULLIF(TRIM(review_creation_date),'')::TIMESTAMP DESC NULLS LAST
    )
    SELECT
        oi.order_id,
        NULLIF(TRIM(oi.order_item_id),'')::SMALLINT,
        dc.customer_key, dp.product_key, ds.seller_key,
        TO_CHAR(co.purchase_ts,'YYYYMMDD')::INT,
        CASE WHEN co.delivered_ts IS NOT NULL
             THEN TO_CHAR(co.delivered_ts,'YYYYMMDD')::INT END,
        TO_CHAR(co.estimated_ts,'YYYYMMDD')::INT,
        COALESCE(NULLIF(TRIM(oi.price),'')::NUMERIC, 0),
        COALESCE(NULLIF(TRIM(oi.freight_value),'')::NUMERIC, 0),
        ap.payment_value,
        COALESCE(ap.payment_type,'unknown'),
        br.review_score,
        co.order_status,
        CASE WHEN co.delivered_ts IS NOT NULL
             THEN (co.delivered_ts::DATE - co.purchase_ts::DATE) END,
        CASE WHEN co.delivered_ts IS NOT NULL AND co.estimated_ts IS NOT NULL
             THEN (co.delivered_ts::DATE - co.estimated_ts::DATE) END
    FROM staging.stg_order_items oi
    JOIN clean_orders co ON oi.order_id = co.order_id
    JOIN warehouse.dim_customer dc ON co.customer_id = dc.customer_id
    JOIN warehouse.dim_product dp  ON TRIM(oi.product_id) = dp.product_id
    JOIN warehouse.dim_seller ds   ON TRIM(oi.seller_id) = ds.seller_id
    LEFT JOIN agg_pay ap           ON oi.order_id = ap.order_id
    LEFT JOIN best_rev br          ON oi.order_id = br.order_id
    JOIN warehouse.dim_date dd     ON TO_CHAR(co.purchase_ts,'YYYYMMDD')::INT = dd.date_key
    JOIN warehouse.dim_date dd2    ON TO_CHAR(co.estimated_ts,'YYYYMMDD')::INT = dd2.date_key
    WHERE oi.order_id IS NOT NULL AND oi.product_id IS NOT NULL AND oi.seller_id IS NOT NULL;

    GET DIAGNOSTICS v_fact_count = ROW_COUNT;
    RAISE NOTICE 'fact_orders: % rows loaded', v_fact_count;

    -- --------------------------------------------------------
    -- Update run log with success
    -- --------------------------------------------------------
    UPDATE warehouse.etl_run_log
    SET
        run_finished_at   = NOW(),
        status            = 'SUCCESS',
        rows_dim_customer = v_customer_count,
        rows_dim_product  = v_product_count,
        rows_dim_seller   = v_seller_count,
        rows_fact_orders  = v_fact_count
    WHERE run_id = v_run_id;

    RAISE NOTICE 'ETL refresh completed successfully in % seconds.',
        EXTRACT(EPOCH FROM (NOW() - v_start_time))::INT;

EXCEPTION
    -- --------------------------------------------------------
    -- If anything fails, log the error and re-raise
    -- --------------------------------------------------------
    WHEN OTHERS THEN
        UPDATE warehouse.etl_run_log
        SET
            run_finished_at = NOW(),
            status          = 'FAILED',
            error_message   = SQLERRM
        WHERE run_id = v_run_id;

        RAISE EXCEPTION 'ETL failed: %', SQLERRM;
END;
$$;


-- ============================================================
-- HOW TO USE:
--   CALL warehouse.refresh_warehouse();
--
-- HOW TO CHECK THE LOG:
--   SELECT * FROM warehouse.etl_run_log ORDER BY run_id DESC;
-- ============================================================
