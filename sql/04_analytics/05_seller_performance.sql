-- =============================================================
-- FILE: sql/04_analytics/05_seller_performance.sql
-- PURPOSE: Seller performance scorecard and ranking
-- QUERIES: 8 and 9
-- =============================================================


-- ================================================================
-- QUERY 8: Seller Performance Scorecard
-- Uses: CTE, multiple aggregations, RANK window function
-- Business Question: Who are the top-performing sellers?
-- ================================================================
WITH seller_metrics AS (
    SELECT
        ds.seller_id,
        ds.city                                             AS seller_city,
        ds.state                                            AS seller_state,

        -- Volume metrics
        COUNT(DISTINCT fo.order_id)                         AS total_orders,
        COUNT(*)                                            AS total_items_sold,
        COUNT(DISTINCT dc.customer_unique_id)               AS unique_customers,

        -- Revenue metrics
        ROUND(SUM(fo.price), 2)                             AS total_revenue,
        ROUND(AVG(fo.price), 2)                             AS avg_order_value,

        -- Quality metrics
        ROUND(AVG(fo.review_score::NUMERIC), 2)             AS avg_review_score,
        COUNT(*) FILTER (WHERE fo.review_score >= 4)        AS positive_reviews,
        COUNT(*) FILTER (WHERE fo.review_score <= 2)        AS negative_reviews,

        -- Delivery metrics
        ROUND(AVG(fo.days_to_delivery), 1)                  AS avg_delivery_days,
        COUNT(*) FILTER (WHERE fo.days_delivery_vs_estimate > 0) AS late_deliveries,
        COUNT(*) FILTER (WHERE fo.days_to_delivery IS NOT NULL)   AS delivered_count

    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_seller ds   ON fo.seller_key   = ds.seller_key
    JOIN warehouse.dim_customer dc ON fo.customer_key = dc.customer_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY ds.seller_id, ds.city, ds.state
),
seller_ranked AS (
    SELECT
        *,
        -- Late delivery rate
        ROUND(
            100.0 * late_deliveries / NULLIF(delivered_count, 0), 2
        )                               AS late_delivery_pct,

        -- Revenue rank globally
        RANK() OVER (ORDER BY total_revenue DESC)       AS revenue_rank,

        -- Review score rank globally
        RANK() OVER (ORDER BY avg_review_score DESC NULLS LAST) AS review_rank,

        -- Revenue percentile (top 10% = best sellers)
        NTILE(10) OVER (ORDER BY total_revenue DESC)    AS revenue_decile
    FROM seller_metrics
    WHERE total_orders >= 10    -- require at least 10 orders for meaningful stats
)
SELECT
    revenue_rank,
    seller_id,
    seller_city,
    seller_state,
    total_orders,
    total_items_sold,
    unique_customers,
    total_revenue,
    avg_order_value,
    avg_review_score,
    positive_reviews,
    negative_reviews,
    avg_delivery_days,
    late_delivery_pct,
    revenue_decile,
    -- Quick performance label
    CASE
        WHEN revenue_decile = 1 AND avg_review_score >= 4.0 THEN '⭐ Elite Seller'
        WHEN revenue_decile <= 3                             THEN '✅ Top Seller'
        WHEN late_delivery_pct > 20 OR avg_review_score < 3 THEN '⚠️  Needs Review'
        ELSE                                                      '📦 Standard'
    END                             AS seller_tier
FROM seller_ranked
ORDER BY revenue_rank
LIMIT 50;


-- ================================================================
-- QUERY 9: Seller Revenue Growth Using LAG
-- Uses: CTE, LAG window function, partition by seller
-- Business Question: Which sellers are growing fastest?
-- ================================================================
WITH seller_monthly AS (
    SELECT
        ds.seller_id,
        dd.year_num,
        dd.month_num,
        SUM(fo.price)                       AS monthly_revenue,
        COUNT(DISTINCT fo.order_id)         AS monthly_orders
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_seller ds ON fo.seller_key = ds.seller_key
    JOIN warehouse.dim_date dd   ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY ds.seller_id, dd.year_num, dd.month_num
),
seller_growth AS (
    SELECT
        seller_id,
        year_num,
        month_num,
        monthly_revenue,
        monthly_orders,
        -- LAG partitioned by seller to compare each seller's own last month
        LAG(monthly_revenue) OVER (
            PARTITION BY seller_id
            ORDER BY year_num, month_num
        )                               AS prev_month_revenue
    FROM seller_monthly
)
SELECT
    seller_id,
    year_num,
    month_num,
    ROUND(monthly_revenue, 2)           AS monthly_revenue,
    monthly_orders,
    ROUND(prev_month_revenue, 2)        AS prev_month_revenue,
    CASE
        WHEN prev_month_revenue IS NULL OR prev_month_revenue = 0 THEN NULL
        ELSE ROUND(
            (monthly_revenue - prev_month_revenue) / prev_month_revenue * 100, 2
        )
    END                                 AS mom_growth_pct
FROM seller_growth
-- Focus on sellers with meaningful revenue
WHERE monthly_revenue > 500
ORDER BY seller_id, year_num, month_num;
