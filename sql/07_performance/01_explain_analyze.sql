-- =============================================================
-- FILE: sql/07_performance/01_explain_analyze.sql
-- PURPOSE: Demonstrate performance tuning using EXPLAIN ANALYZE
--          Show before/after index impact on a real query
--
-- EXPLAIN ANALYZE actually runs the query and shows:
--   - Seq Scan vs Index Scan (which one PostgreSQL chooses)
--   - Actual rows returned vs estimated rows
--   - Execution time in milliseconds
-- =============================================================


-- ============================================================
-- STEP 1: DROP the indexes we want to test, so we can see
--         what the query plan looks like WITHOUT them.
-- (We'll re-add them after the "before" test)
-- ============================================================

-- Drop just the indexes relevant to this query test
-- (Do NOT drop PK indexes — those cannot be dropped)
DROP INDEX IF EXISTS warehouse.idx_fo_purchase_date;
DROP INDEX IF EXISTS warehouse.idx_fo_customer_key;
DROP INDEX IF EXISTS warehouse.idx_fo_date_revenue;
DROP INDEX IF EXISTS warehouse.idx_dc_unique_id;


-- ============================================================
-- STEP 2: BEFORE — Run EXPLAIN ANALYZE without indexes
-- This is a typical dashboard query: monthly revenue by state
-- Expected: PostgreSQL uses Sequential Scans (slow)
-- ============================================================
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
WITH monthly_state_revenue AS (
    SELECT
        dd.year_num,
        dd.month_num,
        dc.state                        AS customer_state,
        SUM(fo.price)                   AS revenue,
        COUNT(DISTINCT fo.order_id)     AS orders
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_date dd     ON fo.order_purchase_date_key = dd.date_key
    JOIN warehouse.dim_customer dc ON fo.customer_key            = dc.customer_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
      AND dd.year_num = 2018
    GROUP BY dd.year_num, dd.month_num, dc.state
)
SELECT *
FROM monthly_state_revenue
ORDER BY year_num, month_num, revenue DESC;

/*
EXPECTED OUTPUT WITHOUT INDEXES (approximate):
------------------------------------------------------------
Gather  (cost=... rows=... width=...)
  ->  Hash Aggregate
        ->  Hash Join
              Hash Cond: (fo.customer_key = dc.customer_key)
              ->  Hash Join
                    ->  Seq Scan on fact_orders fo       <-- SLOW!
                          Filter: (order_status <> 'canceled')
                          Rows removed by filter: ...
                    ->  Hash
                          ->  Seq Scan on dim_date dd    <-- SLOW!
                                Filter: (year_num = 2018)
              ->  Hash
                    ->  Seq Scan on dim_customer dc      <-- SLOW!
Execution Time: ~200–500 ms
------------------------------------------------------------
*/


-- ============================================================
-- STEP 3: RE-CREATE the indexes
-- ============================================================

CREATE INDEX IF NOT EXISTS idx_fo_customer_key
    ON warehouse.fact_orders (customer_key);

CREATE INDEX IF NOT EXISTS idx_fo_purchase_date
    ON warehouse.fact_orders (order_purchase_date_key);

CREATE INDEX IF NOT EXISTS idx_fo_date_revenue
    ON warehouse.fact_orders (order_purchase_date_key, price);

CREATE INDEX IF NOT EXISTS idx_dc_unique_id
    ON warehouse.dim_customer (customer_unique_id);

-- Also create an index on dim_date.year_num (helps filter by year)
CREATE INDEX IF NOT EXISTS idx_dd_year
    ON warehouse.dim_date (year_num);

-- And a partial index for only completed/delivered orders
-- (most analytics queries exclude canceled orders)
CREATE INDEX IF NOT EXISTS idx_fo_delivered_only
    ON warehouse.fact_orders (order_purchase_date_key, price, customer_key)
    WHERE order_status NOT IN ('canceled', 'unavailable');

-- Update table statistics so the query planner has fresh data
ANALYZE warehouse.fact_orders;
ANALYZE warehouse.dim_date;
ANALYZE warehouse.dim_customer;


-- ============================================================
-- STEP 4: AFTER — Run the same EXPLAIN ANALYZE with indexes
-- Expected: PostgreSQL now uses Index Scans (fast)
-- ============================================================
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
WITH monthly_state_revenue AS (
    SELECT
        dd.year_num,
        dd.month_num,
        dc.state                        AS customer_state,
        SUM(fo.price)                   AS revenue,
        COUNT(DISTINCT fo.order_id)     AS orders
    FROM warehouse.fact_orders fo
    JOIN warehouse.dim_date dd     ON fo.order_purchase_date_key = dd.date_key
    JOIN warehouse.dim_customer dc ON fo.customer_key            = dc.customer_key
    WHERE fo.order_status NOT IN ('canceled', 'unavailable')
      AND dd.year_num = 2018
    GROUP BY dd.year_num, dd.month_num, dc.state
)
SELECT *
FROM monthly_state_revenue
ORDER BY year_num, month_num, revenue DESC;

/*
EXPECTED OUTPUT WITH INDEXES (approximate):
------------------------------------------------------------
Gather  (cost=... rows=... width=...)
  ->  Hash Aggregate
        ->  Hash Join
              Hash Cond: (fo.customer_key = dc.customer_key)
              ->  Index Scan using idx_fo_delivered_only on fact_orders fo  <-- FAST!
              ->  Hash
                    ->  Index Scan using idx_dd_year on dim_date dd         <-- FAST!
                          Index Cond: (year_num = 2018)
              ->  Hash
                    ->  Index Scan using pk_dim_customer on dim_customer    <-- FAST!
Execution Time: ~10–40 ms   (5-10x improvement)
------------------------------------------------------------
*/


-- ============================================================
-- STEP 5: List all indexes in the warehouse schema
-- ============================================================
SELECT
    schemaname,
    tablename,
    indexname,
    indexdef
FROM pg_indexes
WHERE schemaname = 'warehouse'
ORDER BY tablename, indexname;
