-- =============================================================
-- FILE: sql/05_views/01_powerbi_views.sql
-- PURPOSE: Create reusable views for the Power BI dashboard
--
-- Views pre-join and pre-aggregate data so Power BI can connect
-- to simple, flat tables instead of running complex SQL every time.
-- Power BI DirectQuery mode will push filters down to PostgreSQL.
-- =============================================================


-- ============================================================
-- VIEW 1: vw_sales_summary
-- Flat fact table with all dimension attributes resolved.
-- Use as the main data source in Power BI.
-- ============================================================
CREATE OR REPLACE VIEW warehouse.vw_sales_summary AS
SELECT
    -- Order identifiers
    fo.order_id,
    fo.order_item_id,
    fo.order_status,

    -- Date attributes (from dim_date)
    dd.full_date                    AS order_date,
    dd.year_num                     AS order_year,
    dd.month_num                    AS order_month,
    TRIM(dd.month_name)             AS order_month_name,
    dd.quarter_name                 AS order_quarter,
    dd.week_of_year                 AS order_week,
    dd.day_name                     AS order_day_name,
    dd.is_weekend                   AS is_weekend_order,

    -- Customer attributes
    dc.customer_unique_id,
    dc.city                         AS customer_city,
    dc.state                        AS customer_state,

    -- Product attributes
    dp.product_id,
    dp.category_name_en             AS product_category,

    -- Seller attributes
    ds.seller_id,
    ds.city                         AS seller_city,
    ds.state                        AS seller_state,

    -- Measures
    fo.price,
    fo.freight_value,
    fo.total_amount,
    fo.payment_value,
    fo.payment_type,
    fo.review_score,
    fo.days_to_delivery,
    fo.days_delivery_vs_estimate,
    -- Convenience flag for late deliveries
    CASE WHEN fo.days_delivery_vs_estimate > 0 THEN TRUE ELSE FALSE END
                                    AS is_late_delivery

FROM warehouse.fact_orders fo
JOIN warehouse.dim_date dd     ON fo.order_purchase_date_key = dd.date_key
JOIN warehouse.dim_customer dc ON fo.customer_key            = dc.customer_key
JOIN warehouse.dim_product dp  ON fo.product_key             = dp.product_key
JOIN warehouse.dim_seller ds   ON fo.seller_key              = ds.seller_key;


-- ============================================================
-- VIEW 2: vw_monthly_kpis
-- Pre-aggregated monthly KPIs for fast dashboard cards
-- ============================================================
CREATE OR REPLACE VIEW warehouse.vw_monthly_kpis AS
WITH monthly AS (
    SELECT
        dd.year_num,
        dd.month_num,
        TRIM(dd.month_name)                             AS month_name,
        ROUND(SUM(fo.price), 2)                         AS total_revenue,
        COUNT(DISTINCT fo.order_id)                     AS total_orders,
        COUNT(DISTINCT dc.customer_unique_id)           AS unique_customers,
        ROUND(AVG(fo.price), 2)                         AS avg_order_value,
        ROUND(AVG(fo.review_score::NUMERIC), 2)         AS avg_review_score,
        ROUND(AVG(fo.days_to_delivery), 1)              AS avg_delivery_days,
        COUNT(*) FILTER (WHERE fo.days_delivery_vs_estimate > 0) AS late_orders,
        COUNT(*) FILTER (WHERE fo.days_to_delivery IS NOT NULL)  AS delivered_orders
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_date dd     ON fo.order_purchase_date_key = dd.date_key
    JOIN warehouse.dim_customer dc ON fo.customer_key = dc.customer_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dd.year_num, dd.month_num, dd.month_name
)
SELECT
    *,
    LAG(total_revenue) OVER (ORDER BY year_num, month_num) AS prev_month_revenue,
    CASE
        WHEN LAG(total_revenue) OVER (ORDER BY year_num, month_num) IS NULL
          OR LAG(total_revenue) OVER (ORDER BY year_num, month_num) = 0 THEN NULL
        ELSE ROUND(
            (total_revenue - LAG(total_revenue) OVER (ORDER BY year_num, month_num))
            / LAG(total_revenue) OVER (ORDER BY year_num, month_num) * 100, 2
        )
    END                                                     AS mom_growth_pct,
    ROUND(
        100.0 * late_orders / NULLIF(delivered_orders, 0), 2
    )                                                       AS late_delivery_pct
FROM monthly;


-- ============================================================
-- VIEW 3: vw_category_performance
-- Category-level aggregates for the category breakdown visual
-- ============================================================
CREATE OR REPLACE VIEW warehouse.vw_category_performance AS
SELECT
    dp.category_name_en                             AS category,
    dd.year_num,
    dd.quarter_name,
    COUNT(DISTINCT fo.order_id)                     AS orders,
    COUNT(DISTINCT dc.customer_unique_id)           AS unique_customers,
    ROUND(SUM(fo.price), 2)                         AS revenue,
    ROUND(AVG(fo.price), 2)                         AS avg_item_price,
    ROUND(AVG(fo.review_score::NUMERIC), 2)         AS avg_review_score,
    ROUND(AVG(fo.days_to_delivery), 1)              AS avg_delivery_days
FROM warehouse.fact_orders fo
JOIN warehouse.dim_product dp ON fo.product_key   = dp.product_key
JOIN warehouse.dim_date dd    ON fo.order_purchase_date_key = dd.date_key
JOIN warehouse.dim_customer dc ON fo.customer_key = dc.customer_key
WHERE fo.order_status NOT IN ('canceled', 'unavailable')
  AND dp.category_name_en != 'unknown'
GROUP BY dp.category_name_en, dd.year_num, dd.quarter_name;


-- ============================================================
-- VIEW 4: vw_seller_scorecard
-- One row per seller with all KPIs for the seller leaderboard
-- ============================================================
CREATE OR REPLACE VIEW warehouse.vw_seller_scorecard AS
SELECT
    ds.seller_id,
    ds.city                                             AS seller_city,
    ds.state                                            AS seller_state,
    COUNT(DISTINCT fo.order_id)                         AS total_orders,
    COUNT(DISTINCT dc.customer_unique_id)               AS unique_customers,
    ROUND(SUM(fo.price), 2)                             AS total_revenue,
    ROUND(AVG(fo.price), 2)                             AS avg_order_value,
    ROUND(AVG(fo.review_score::NUMERIC), 2)             AS avg_review_score,
    ROUND(AVG(fo.days_to_delivery), 1)                  AS avg_delivery_days,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE fo.days_delivery_vs_estimate > 0)
        / NULLIF(COUNT(*) FILTER (WHERE fo.days_to_delivery IS NOT NULL), 0), 2
    )                                                   AS late_delivery_pct,
    RANK() OVER (ORDER BY SUM(fo.price) DESC)           AS revenue_rank
FROM warehouse.fact_orders fo
JOIN warehouse.dim_seller ds   ON fo.seller_key   = ds.seller_key
JOIN warehouse.dim_customer dc ON fo.customer_key = dc.customer_key
WHERE fo.order_status NOT IN ('canceled', 'unavailable')
GROUP BY ds.seller_id, ds.city, ds.state;


-- ============================================================
-- VIEW 5: vw_rfm_segments
-- Pre-computed RFM segments for the customer segment chart
-- ============================================================
CREATE OR REPLACE VIEW warehouse.vw_rfm_segments AS
WITH rfm_base AS (
    SELECT
        dc.customer_unique_id,
        (SELECT MAX(dd2.full_date) FROM warehouse.dim_date dd2
          JOIN warehouse.fact_orders fo2 ON fo2.order_purchase_date_key = dd2.date_key)
        - MAX(dd.full_date)             AS recency_days,
        COUNT(DISTINCT fo.order_id)     AS frequency,
        SUM(fo.price)                   AS monetary
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_customer dc ON fo.customer_key = dc.customer_key
    JOIN warehouse.dim_date dd     ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dc.customer_unique_id
),
rfm_scored AS (
    SELECT *,
        NTILE(5) OVER (ORDER BY recency_days DESC)  AS r_score,
        NTILE(5) OVER (ORDER BY frequency ASC)      AS f_score,
        NTILE(5) OVER (ORDER BY monetary ASC)       AS m_score
    FROM rfm_base
)
SELECT
    customer_unique_id,
    recency_days,
    frequency,
    ROUND(monetary::NUMERIC, 2)     AS monetary,
    r_score, f_score, m_score,
    r_score + f_score + m_score     AS rfm_total,
    CASE
        WHEN r_score + f_score + m_score >= 13 THEN 'Champions'
        WHEN r_score + f_score + m_score >= 10 THEN 'Loyal Customers'
        WHEN r_score + f_score + m_score >= 7  THEN 'Potential Loyalists'
        WHEN r_score + f_score + m_score >= 4  THEN 'At Risk'
        ELSE                                        'Lost Customers'
    END                             AS rfm_segment
FROM rfm_scored;


-- ============================================================
-- Confirm all views were created
-- ============================================================
SELECT table_name AS view_name
FROM information_schema.views
WHERE table_schema = 'warehouse'
ORDER BY table_name;
