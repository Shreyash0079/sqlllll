-- =============================================================
-- FILE: sql/04_analytics/02_top_products.sql
-- PURPOSE: Top N products per category using RANK window function
-- QUERY: 3
-- =============================================================


-- ================================================================
-- QUERY 3: Top 3 Products by Revenue Within Each Category
-- Uses: CTE, RANK() window function, partition by category
-- Business Question: Which products lead their categories?
-- ================================================================
WITH product_revenue AS (
    -- Step 1: Total revenue and order count per product
    SELECT
        dp.product_id,
        dp.category_name_en,
        -- Use a cleaned display name (first 30 chars of product_id as proxy)
        -- In a real project you'd join a product_name table
        dp.product_id                       AS product_display,
        SUM(fo.price)                       AS total_revenue,
        COUNT(DISTINCT fo.order_id)         AS total_orders,
        AVG(fo.review_score)                AS avg_review_score,
        ROUND(AVG(fo.days_to_delivery), 1)  AS avg_delivery_days
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_product dp ON fo.product_key = dp.product_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
      AND dp.category_name_en != 'unknown'
    GROUP BY dp.product_id, dp.category_name_en
),
ranked_products AS (
    -- Step 2: Rank products within each category by revenue
    SELECT
        *,
        -- RANK gives ties the same rank (1,1,3 …)
        RANK() OVER (
            PARTITION BY category_name_en
            ORDER BY total_revenue DESC
        )                   AS revenue_rank,
        -- NTILE splits products into 4 quartiles within their category
        NTILE(4) OVER (
            PARTITION BY category_name_en
            ORDER BY total_revenue DESC
        )                   AS revenue_quartile   -- 1=top 25%, 4=bottom 25%
    FROM product_revenue
)
SELECT
    category_name_en                    AS category,
    revenue_rank,
    product_display                     AS product_id,
    ROUND(total_revenue, 2)             AS revenue,
    total_orders,
    ROUND(avg_review_score::NUMERIC, 2) AS avg_stars,
    avg_delivery_days,
    revenue_quartile
FROM ranked_products
-- Only keep the top 3 per category (change this number to see more)
WHERE revenue_rank <= 3
ORDER BY category_name_en, revenue_rank;
