-- =============================================================
-- FILE: sql/04_analytics/03_customer_segmentation.sql
-- PURPOSE: Repeat vs one-time customers + full RFM segmentation
-- QUERIES: 4 and 5
-- =============================================================


-- ================================================================
-- QUERY 4: Repeat vs One-Time Customer Analysis
-- Uses: CTE, conditional aggregation
-- Business Question: What % of customers come back?
-- ================================================================
WITH customer_order_counts AS (
    -- Count distinct orders per unique customer
    SELECT
        dc.customer_unique_id,
        COUNT(DISTINCT fo.order_id)     AS total_orders,
        SUM(fo.price)                   AS lifetime_value,
        MIN(dd.full_date)               AS first_order_date,
        MAX(dd.full_date)               AS last_order_date,
        -- Days between first and last order (0 if only one order)
        MAX(dd.full_date) - MIN(dd.full_date) AS customer_lifespan_days
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_customer dc  ON fo.customer_key = dc.customer_key
    JOIN warehouse.dim_date dd      ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dc.customer_unique_id
),
customer_segments AS (
    SELECT
        customer_unique_id,
        total_orders,
        ROUND(lifetime_value, 2)    AS lifetime_value,
        first_order_date,
        last_order_date,
        customer_lifespan_days,
        -- Classify customers
        CASE
            WHEN total_orders = 1 THEN 'One-Time'
            WHEN total_orders BETWEEN 2 AND 3 THEN 'Occasional (2-3 orders)'
            ELSE 'Loyal (4+ orders)'
        END                         AS customer_type
    FROM customer_order_counts
)
-- Summary statistics by segment
SELECT
    customer_type,
    COUNT(*)                            AS customer_count,
    ROUND(100.0 * COUNT(*) /
          SUM(COUNT(*)) OVER (), 2)     AS pct_of_customers,
    ROUND(AVG(lifetime_value), 2)       AS avg_lifetime_value,
    ROUND(AVG(total_orders), 2)         AS avg_orders,
    ROUND(AVG(customer_lifespan_days),0) AS avg_lifespan_days
FROM customer_segments
GROUP BY customer_type
ORDER BY avg_lifetime_value DESC;


-- ================================================================
-- QUERY 5: RFM Customer Segmentation
-- RFM = Recency, Frequency, Monetary
-- Uses: Multiple CTEs, NTILE window function, CASE-based scoring
-- Business Question: Who are our best customers?
-- ================================================================
WITH rfm_base AS (
    -- Calculate raw RFM values per unique customer
    -- Reference date: the day after the last order in the dataset
    SELECT
        dc.customer_unique_id,
        -- Recency: how many days since last purchase (lower = better)
        (SELECT MAX(dd2.full_date) FROM warehouse.dim_date dd2
          JOIN warehouse.fact_orders fo2 ON fo2.order_purchase_date_key = dd2.date_key)
        - MAX(dd.full_date)                     AS recency_days,

        -- Frequency: number of distinct orders
        COUNT(DISTINCT fo.order_id)             AS frequency,

        -- Monetary: total spend
        SUM(fo.price)                           AS monetary
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_customer dc  ON fo.customer_key = dc.customer_key
    JOIN warehouse.dim_date dd      ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dc.customer_unique_id
),
rfm_scored AS (
    -- Score each metric into 5 quintiles using NTILE
    -- For Recency: LOWER days = BETTER, so we invert the NTILE order
    SELECT
        customer_unique_id,
        recency_days,
        frequency,
        ROUND(monetary, 2)              AS monetary,

        -- R score: 5 = most recent, 1 = least recent
        NTILE(5) OVER (ORDER BY recency_days DESC)  AS r_score,

        -- F score: 5 = most frequent, 1 = least frequent
        NTILE(5) OVER (ORDER BY frequency ASC)      AS f_score,

        -- M score: 5 = highest spend, 1 = lowest spend
        NTILE(5) OVER (ORDER BY monetary ASC)       AS m_score
    FROM rfm_base
),
rfm_combined AS (
    SELECT
        *,
        -- Composite RFM score (max = 15)
        r_score + f_score + m_score     AS rfm_total
    FROM rfm_scored
)
SELECT
    customer_unique_id,
    recency_days,
    frequency,
    monetary,
    r_score,
    f_score,
    m_score,
    rfm_total,
    -- Human-readable segment label
    CASE
        WHEN rfm_total >= 13 THEN '🏆 Champions'
        WHEN rfm_total >= 10 THEN '💛 Loyal Customers'
        WHEN rfm_total >= 7  THEN '🌱 Potential Loyalists'
        WHEN rfm_total >= 4  THEN '😴 At Risk'
        ELSE                      '💀 Lost Customers'
    END                             AS rfm_segment
FROM rfm_combined
ORDER BY rfm_total DESC, monetary DESC
LIMIT 100;   -- Remove LIMIT to see all customers

-- Segment summary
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
        NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,
        NTILE(5) OVER (ORDER BY frequency ASC)     AS f_score,
        NTILE(5) OVER (ORDER BY monetary ASC)      AS m_score
    FROM rfm_base
),
rfm_segmented AS (
    SELECT *,
        r_score + f_score + m_score AS rfm_total,
        CASE
            WHEN r_score + f_score + m_score >= 13 THEN 'Champions'
            WHEN r_score + f_score + m_score >= 10 THEN 'Loyal Customers'
            WHEN r_score + f_score + m_score >= 7  THEN 'Potential Loyalists'
            WHEN r_score + f_score + m_score >= 4  THEN 'At Risk'
            ELSE                                        'Lost Customers'
        END AS rfm_segment
    FROM rfm_scored
)
SELECT
    rfm_segment,
    COUNT(*)                            AS customer_count,
    ROUND(AVG(recency_days), 1)         AS avg_recency_days,
    ROUND(AVG(frequency), 2)            AS avg_orders,
    ROUND(AVG(monetary), 2)             AS avg_spend,
    ROUND(SUM(monetary), 2)             AS total_segment_revenue
FROM rfm_segmented
GROUP BY rfm_segment
ORDER BY total_segment_revenue DESC;
