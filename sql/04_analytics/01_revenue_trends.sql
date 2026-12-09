-- =============================================================
-- FILE: sql/04_analytics/01_revenue_trends.sql
-- PURPOSE: Monthly revenue trends with month-over-month growth
--          using LAG window function
-- QUERIES: 1 and 2
-- =============================================================


-- ================================================================
-- QUERY 1: Monthly Revenue with Month-Over-Month Growth
-- Uses: CTE, LAG window function, date dimension
-- Business Question: Is revenue growing each month?
-- ================================================================
WITH monthly_revenue AS (
    -- Step 1: Aggregate total revenue by year and month
    SELECT
        dd.year_num,
        dd.month_num,
        dd.month_name,
        -- Total revenue = price only (freight is a cost, not revenue)
        SUM(fo.price)                   AS revenue,
        COUNT(DISTINCT fo.order_id)     AS order_count,
        COUNT(*)                        AS item_count
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_date dd
         ON fo.order_purchase_date_key = dd.date_key
    -- Exclude cancelled and unavailable orders
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dd.year_num, dd.month_num, dd.month_name
),
mom_growth AS (
    -- Step 2: Use LAG to get the previous month's revenue
    SELECT
        year_num,
        month_num,
        month_name,
        revenue,
        order_count,
        -- LAG looks one row behind (ordered by time) to get last month's revenue
        LAG(revenue) OVER (ORDER BY year_num, month_num)  AS prev_month_revenue,
        -- Running total of all revenue up to this month
        SUM(revenue) OVER (ORDER BY year_num, month_num
                           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                                                           AS running_total
    FROM monthly_revenue
)
SELECT
    year_num                            AS year,
    month_num                           AS month,
    TRIM(month_name)                    AS month_name,
    ROUND(revenue, 2)                   AS monthly_revenue,
    order_count,
    ROUND(running_total, 2)             AS running_total_revenue,
    -- MoM growth rate: (current - previous) / previous * 100
    CASE
        WHEN prev_month_revenue IS NULL OR prev_month_revenue = 0 THEN NULL
        ELSE ROUND(
            (revenue - prev_month_revenue) / prev_month_revenue * 100, 2
        )
    END                                 AS mom_growth_pct
FROM mom_growth
ORDER BY year_num, month_num;


-- ================================================================
-- QUERY 2: Quarterly Revenue Comparison Year-Over-Year
-- Uses: CTE, conditional aggregation (CASE + SUM pivot)
-- Business Question: Which quarter drives the most revenue?
-- ================================================================
WITH quarterly_revenue AS (
    SELECT
        dd.year_num,
        dd.quarter_name,
        dd.quarter_num,
        SUM(fo.price)               AS revenue,
        COUNT(DISTINCT fo.order_id) AS orders
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_date dd ON fo.order_purchase_date_key = dd.date_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY dd.year_num, dd.quarter_name, dd.quarter_num
)
SELECT
    quarter_name,
    -- Pivot: show each year as its own column
    ROUND(SUM(CASE WHEN year_num = 2017 THEN revenue ELSE 0 END), 2) AS revenue_2017,
    ROUND(SUM(CASE WHEN year_num = 2018 THEN revenue ELSE 0 END), 2) AS revenue_2018,
    SUM(CASE WHEN year_num = 2017 THEN orders ELSE 0 END)            AS orders_2017,
    SUM(CASE WHEN year_num = 2018 THEN orders ELSE 0 END)            AS orders_2018
FROM quarterly_revenue
GROUP BY quarter_name, quarter_num
ORDER BY quarter_num;
