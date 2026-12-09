-- =============================================================
-- FILE: sql/04_analytics/06_advanced_analytics.sql
-- PURPOSE: Advanced analytics — cohort analysis, payment trends,
--          category performance, running totals
-- QUERIES: 10, 11, and 12
-- =============================================================


-- ================================================================
-- QUERY 10: Customer Cohort Retention (by First-Purchase Month)
-- Uses: Multiple CTEs, self-join logic via window functions
-- Business Question: Do customers come back after their first order?
-- ================================================================
WITH customer_first_order AS (
    -- Find each unique customer's first order month
    SELECT
        dc.customer_unique_id,
        MIN(dd.year_num * 100 + dd.month_num)   AS cohort_month_key,
        MIN(TO_DATE(
            dd.year_num::TEXT || LPAD(dd.month_num::TEXT, 2, '0'), 'YYYYMM'
        ))                                      AS cohort_date
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_customer dc ON fo.customer_key = dc.customer_key
    JOIN warehouse.dim_date dd     ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dc.customer_unique_id
),
customer_orders_with_cohort AS (
    -- Join each order back to its customer's cohort
    SELECT
        fo.order_id,
        dc.customer_unique_id,
        cfo.cohort_date,
        dd.full_date                        AS order_date,
        -- Months since first purchase (0 = first month)
        (EXTRACT(YEAR FROM dd.full_date) - EXTRACT(YEAR FROM cfo.cohort_date)) * 12
        + (EXTRACT(MONTH FROM dd.full_date) - EXTRACT(MONTH FROM cfo.cohort_date))
                                            AS months_since_first_order
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_customer dc ON fo.customer_key = dc.customer_key
    JOIN warehouse.dim_date dd     ON fo.order_purchase_date_key = dd.date_key
    JOIN customer_first_order cfo  ON dc.customer_unique_id = cfo.customer_unique_id
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
),
cohort_size AS (
    -- How many unique customers are in each cohort?
    SELECT
        cohort_date,
        COUNT(DISTINCT customer_unique_id)  AS cohort_total_customers
    FROM customer_orders_with_cohort
    WHERE months_since_first_order = 0
    GROUP BY cohort_date
),
cohort_activity AS (
    -- How many customers from each cohort returned in each subsequent month?
    SELECT
        cohort_date,
        months_since_first_order,
        COUNT(DISTINCT customer_unique_id)  AS active_customers
    FROM customer_orders_with_cohort
    GROUP BY cohort_date, months_since_first_order
)
SELECT
    TO_CHAR(ca.cohort_date, 'YYYY-MM')      AS cohort_month,
    cs.cohort_total_customers,
    ca.months_since_first_order,
    ca.active_customers,
    -- Retention rate = active in this month / original cohort size
    ROUND(
        100.0 * ca.active_customers / cs.cohort_total_customers, 2
    )                                       AS retention_pct
FROM cohort_activity ca
JOIN cohort_size cs ON ca.cohort_date = cs.cohort_date
-- Focus on first 6 months of retention
WHERE ca.months_since_first_order BETWEEN 0 AND 6
  AND ca.cohort_date >= '2017-01-01'   -- skip sparse 2016 data
ORDER BY ca.cohort_date, ca.months_since_first_order;


-- ================================================================
-- QUERY 11: Payment Type Analysis with Running Total
-- Uses: CTE, SUM running total window, NTILE
-- Business Question: How do customers prefer to pay?
-- ================================================================
WITH monthly_payment AS (
    SELECT
        dd.year_num,
        dd.month_num,
        fo.payment_type,
        COUNT(DISTINCT fo.order_id)         AS order_count,
        ROUND(SUM(fo.payment_value), 2)     AS payment_volume
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_date dd ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.payment_type NOT IN ('unknown', 'not_defined')
      AND fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dd.year_num, dd.month_num, fo.payment_type
)
SELECT
    year_num,
    month_num,
    payment_type,
    order_count,
    payment_volume,
    -- Running total of payment volume per payment type over time
    SUM(payment_volume) OVER (
        PARTITION BY payment_type
        ORDER BY year_num, month_num
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )                                       AS running_volume_by_type,
    -- Share of total monthly payments
    ROUND(
        100.0 * payment_volume
        / SUM(payment_volume) OVER (PARTITION BY year_num, month_num),
        2
    )                                       AS pct_of_monthly_payments
FROM monthly_payment
ORDER BY year_num, month_num, payment_volume DESC;


-- ================================================================
-- QUERY 12: Category Revenue Heatmap + YoY Growth
-- Uses: CTE, LAG window, conditional aggregation
-- Business Question: Which categories are growing year-over-year?
-- ================================================================
WITH category_yearly AS (
    SELECT
        dp.category_name_en                 AS category,
        dd.year_num,
        ROUND(SUM(fo.price), 2)             AS revenue,
        COUNT(DISTINCT fo.order_id)         AS orders,
        ROUND(AVG(fo.review_score::NUMERIC), 2) AS avg_stars
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_product dp ON fo.product_key = dp.product_key
    JOIN warehouse.dim_date dd    ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
      AND dp.category_name_en != 'unknown'
      AND dd.year_num IN (2017, 2018)   -- focus on full years
    GROUP BY dp.category_name_en, dd.year_num
),
category_pivot AS (
    SELECT
        category,
        SUM(CASE WHEN year_num = 2017 THEN revenue ELSE 0 END) AS revenue_2017,
        SUM(CASE WHEN year_num = 2018 THEN revenue ELSE 0 END) AS revenue_2018,
        SUM(CASE WHEN year_num = 2017 THEN orders  ELSE 0 END) AS orders_2017,
        SUM(CASE WHEN year_num = 2018 THEN orders  ELSE 0 END) AS orders_2018,
        AVG(CASE WHEN year_num = 2018 THEN avg_stars END)      AS avg_stars_2018
    FROM category_yearly
    GROUP BY category
)
SELECT
    category,
    revenue_2017,
    revenue_2018,
    orders_2017,
    orders_2018,
    ROUND(avg_stars_2018, 2)                AS avg_review_stars_2018,
    -- YoY revenue growth percentage
    CASE
        WHEN revenue_2017 = 0 THEN NULL
        ELSE ROUND(
            (revenue_2018 - revenue_2017) / revenue_2017 * 100, 2
        )
    END                                     AS yoy_growth_pct,
    -- Rank categories by 2018 revenue
    RANK() OVER (ORDER BY revenue_2018 DESC) AS revenue_rank_2018
FROM category_pivot
WHERE revenue_2018 > 0
ORDER BY revenue_2018 DESC
LIMIT 20;
