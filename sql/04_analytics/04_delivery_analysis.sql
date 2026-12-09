-- =============================================================
-- FILE: sql/04_analytics/04_delivery_analysis.sql
-- PURPOSE: Delivery delay analysis — where, when, and how bad?
-- QUERIES: 6 and 7
-- =============================================================


-- ================================================================
-- QUERY 6: Delivery Performance Overview — On-Time vs Late
-- Uses: CTE, conditional aggregation, running total
-- Business Question: What % of orders arrive late?
-- ================================================================
WITH delivery_stats AS (
    SELECT
        dd.year_num,
        dd.month_num,
        TRIM(dd.month_name)                             AS month_name,

        -- Count every delivered order
        COUNT(*) FILTER (WHERE fo.order_status = 'delivered')
                                                        AS delivered_orders,

        -- Count late deliveries (positive days_delivery_vs_estimate = late)
        COUNT(*) FILTER (
            WHERE fo.order_status = 'delivered'
              AND fo.days_delivery_vs_estimate > 0
        )                                               AS late_orders,

        -- Count early deliveries
        COUNT(*) FILTER (
            WHERE fo.order_status = 'delivered'
              AND fo.days_delivery_vs_estimate <= 0
        )                                               AS early_or_ontime_orders,

        ROUND(AVG(fo.days_to_delivery), 1)              AS avg_delivery_days,
        ROUND(AVG(fo.days_delivery_vs_estimate), 1)     AS avg_delay_days,
        MAX(fo.days_to_delivery)                        AS max_delivery_days
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_date dd ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.days_to_delivery IS NOT NULL   -- only consider delivered orders
    GROUP BY dd.year_num, dd.month_num, dd.month_name
)
SELECT
    year_num,
    month_num,
    month_name,
    delivered_orders,
    late_orders,
    early_or_ontime_orders,
    -- Late delivery rate as a percentage
    ROUND(
        100.0 * late_orders / NULLIF(delivered_orders, 0), 2
    )                                   AS late_rate_pct,
    avg_delivery_days,
    avg_delay_days,
    max_delivery_days,
    -- Running cumulative average of delay days over time
    ROUND(
        AVG(avg_delay_days) OVER (
            ORDER BY year_num, month_num
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ), 2
    )                                   AS running_avg_delay
FROM delivery_stats
ORDER BY year_num, month_num;


-- ================================================================
-- QUERY 7: Delivery Delay by Seller State (Geographic Analysis)
-- Uses: CTE, RANK window function
-- Business Question: Which states have the worst delivery performance?
-- ================================================================
WITH state_delivery AS (
    SELECT
        ds.state                                            AS seller_state,
        dc.state                                            AS customer_state,
        COUNT(DISTINCT fo.order_id)                         AS total_orders,
        ROUND(AVG(fo.days_to_delivery), 1)                  AS avg_delivery_days,
        ROUND(AVG(fo.days_delivery_vs_estimate), 1)         AS avg_delay_vs_estimate,
        -- % of orders that were late
        ROUND(
            100.0 * COUNT(*) FILTER (WHERE fo.days_delivery_vs_estimate > 0)
            / NULLIF(COUNT(*), 0), 2
        )                                                   AS late_rate_pct
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_seller ds   ON fo.seller_key = ds.seller_key
    JOIN warehouse.dim_customer dc ON fo.customer_key = dc.customer_key
    WHERE fo.days_to_delivery IS NOT NULL
      AND ds.state IS NOT NULL
    GROUP BY ds.state, dc.state
    HAVING COUNT(DISTINCT fo.order_id) > 50  -- filter out noise from tiny routes
)
SELECT
    seller_state,
    customer_state,
    total_orders,
    avg_delivery_days,
    avg_delay_vs_estimate,
    late_rate_pct,
    -- Rank routes from worst to best late rate
    RANK() OVER (ORDER BY late_rate_pct DESC) AS worst_route_rank
FROM state_delivery
ORDER BY late_rate_pct DESC
LIMIT 20;
