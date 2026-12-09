-- =============================================================
-- FILE: sql/03_etl/03_populate_fact_orders.sql
-- PURPOSE: Build the central fact table by joining all staging
--          tables, resolving surrogate keys, and calculating
--          delivery metrics
--
-- This is the most complex ETL step. Read through the CTEs
-- in order — each one prepares one piece of the puzzle.
-- =============================================================

TRUNCATE TABLE warehouse.fact_orders RESTART IDENTITY CASCADE;

INSERT INTO warehouse.fact_orders (
    order_id,
    order_item_id,
    customer_key,
    product_key,
    seller_key,
    order_purchase_date_key,
    order_delivered_date_key,
    order_estimated_date_key,
    price,
    freight_value,
    payment_value,
    payment_type,
    review_score,
    order_status,
    days_to_delivery,
    days_delivery_vs_estimate
)
WITH

-- ---------------------------------------------------------------
-- CTE 1: Clean and cast the orders table
-- Convert all timestamp strings to proper TIMESTAMP type.
-- Rows with a NULL or unparseable purchase date are dropped
-- because they can't be linked to dim_date.
-- ---------------------------------------------------------------
clean_orders AS (
    SELECT
        order_id,
        customer_id,
        order_status,
        -- Use TRY approach: cast to timestamp; NULL if invalid format
        NULLIF(TRIM(order_purchase_timestamp), '')::TIMESTAMP       AS purchase_ts,
        NULLIF(TRIM(order_approved_at), '')::TIMESTAMP              AS approved_ts,
        NULLIF(TRIM(order_delivered_carrier_date), '')::TIMESTAMP   AS carrier_ts,
        NULLIF(TRIM(order_delivered_customer_date), '')::TIMESTAMP  AS delivered_ts,
        NULLIF(TRIM(order_estimated_delivery_date), '')::TIMESTAMP  AS estimated_ts
    FROM staging.stg_orders
    WHERE order_id      IS NOT NULL
      AND order_status  IS NOT NULL
      -- Keep only orders where the purchase date is a valid timestamp
      AND NULLIF(TRIM(order_purchase_timestamp), '') IS NOT NULL
),

-- ---------------------------------------------------------------
-- CTE 2: Aggregate payments per order
-- An order can have multiple payment rows (installments, mixed methods).
-- We take the total value and the first (sequential=1) payment type.
-- ---------------------------------------------------------------
agg_payments AS (
    SELECT
        order_id,
        SUM(NULLIF(TRIM(payment_value), '')::NUMERIC)   AS payment_value,
        -- The primary payment type (sequential = 1)
        MAX(CASE WHEN payment_sequential = '1' THEN payment_type END) AS payment_type
    FROM staging.stg_order_payments
    WHERE order_id IS NOT NULL
    GROUP BY order_id
),

-- ---------------------------------------------------------------
-- CTE 3: Keep the best review score per order
-- Some orders have multiple review rows; we take the latest one.
-- ---------------------------------------------------------------
best_review AS (
    SELECT DISTINCT ON (order_id)
        order_id,
        NULLIF(TRIM(review_score), '')::SMALLINT AS review_score
    FROM staging.stg_order_reviews
    WHERE order_id IS NOT NULL
    ORDER BY order_id,
             NULLIF(TRIM(review_creation_date), '')::TIMESTAMP DESC NULLS LAST
),

-- ---------------------------------------------------------------
-- CTE 4: Join everything together and resolve surrogate keys
-- ---------------------------------------------------------------
enriched AS (
    SELECT
        oi.order_id,
        NULLIF(TRIM(oi.order_item_id), '')::SMALLINT            AS order_item_id,

        -- Surrogate key lookups
        dc.customer_key,
        dp.product_key,
        ds.seller_key,

        -- Date keys: YYYYMMDD integer format matching dim_date.date_key
        TO_CHAR(co.purchase_ts, 'YYYYMMDD')::INT                AS order_purchase_date_key,
        CASE
            WHEN co.delivered_ts IS NOT NULL
            THEN TO_CHAR(co.delivered_ts, 'YYYYMMDD')::INT
        END                                                       AS order_delivered_date_key,
        TO_CHAR(co.estimated_ts, 'YYYYMMDD')::INT                AS order_estimated_date_key,

        -- Measures: price and freight
        COALESCE(NULLIF(TRIM(oi.price), '')::NUMERIC, 0)         AS price,
        COALESCE(NULLIF(TRIM(oi.freight_value), '')::NUMERIC, 0) AS freight_value,

        -- Payment info (from aggregated CTE)
        ap.payment_value,
        COALESCE(ap.payment_type, 'unknown')                     AS payment_type,

        -- Review score (can be NULL if customer never left a review)
        br.review_score,

        co.order_status,

        -- Delivery metrics (days as integers for easy aggregation)
        CASE
            WHEN co.delivered_ts IS NOT NULL
            THEN (co.delivered_ts::DATE - co.purchase_ts::DATE)
        END                                                       AS days_to_delivery,

        -- Positive = late delivery; Negative = early delivery
        CASE
            WHEN co.delivered_ts IS NOT NULL AND co.estimated_ts IS NOT NULL
            THEN (co.delivered_ts::DATE - co.estimated_ts::DATE)
        END                                                       AS days_delivery_vs_estimate

    FROM staging.stg_order_items  oi
    -- Join to cleaned orders
    JOIN clean_orders co
         ON oi.order_id = co.order_id

    -- Resolve customer surrogate key
    JOIN warehouse.dim_customer dc
         ON co.customer_id = dc.customer_id

    -- Resolve product surrogate key
    JOIN warehouse.dim_product dp
         ON TRIM(oi.product_id) = dp.product_id

    -- Resolve seller surrogate key
    JOIN warehouse.dim_seller ds
         ON TRIM(oi.seller_id) = ds.seller_id

    -- Attach payment data (LEFT JOIN: some orders may have no payment row)
    LEFT JOIN agg_payments ap
         ON oi.order_id = ap.order_id

    -- Attach review data (LEFT JOIN: not all orders get reviewed)
    LEFT JOIN best_review br
         ON oi.order_id = br.order_id

    -- Make sure the purchase date exists in dim_date
    JOIN warehouse.dim_date dd
         ON TO_CHAR(co.purchase_ts, 'YYYYMMDD')::INT = dd.date_key

    -- Make sure estimated delivery date exists in dim_date
    JOIN warehouse.dim_date dd2
         ON TO_CHAR(co.estimated_ts, 'YYYYMMDD')::INT = dd2.date_key

    WHERE oi.order_id   IS NOT NULL
      AND oi.product_id IS NOT NULL
      AND oi.seller_id  IS NOT NULL
)

SELECT
    order_id,
    order_item_id,
    customer_key,
    product_key,
    seller_key,
    order_purchase_date_key,
    order_delivered_date_key,
    order_estimated_date_key,
    price,
    freight_value,
    payment_value,
    payment_type,
    review_score,
    order_status,
    days_to_delivery,
    days_delivery_vs_estimate
FROM enriched
-- Drop any row where essential surrogate keys could not be resolved
WHERE customer_key              IS NOT NULL
  AND product_key               IS NOT NULL
  AND seller_key                IS NOT NULL
  AND order_purchase_date_key   IS NOT NULL
  AND order_estimated_date_key  IS NOT NULL;

-- ---------------------------------------------------------------
-- Post-load validation
-- ---------------------------------------------------------------
SELECT
    COUNT(*)                                        AS total_fact_rows,
    COUNT(DISTINCT order_id)                        AS unique_orders,
    SUM(price)                                      AS total_revenue,
    AVG(review_score)                               AS avg_review_score,
    SUM(CASE WHEN days_delivery_vs_estimate > 0
             THEN 1 ELSE 0 END)                     AS late_deliveries,
    MIN(order_purchase_date_key)                    AS earliest_order,
    MAX(order_purchase_date_key)                    AS latest_order
FROM warehouse.fact_orders;
