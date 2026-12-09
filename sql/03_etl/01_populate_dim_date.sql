-- =============================================================
-- FILE: sql/03_etl/01_populate_dim_date.sql
-- PURPOSE: Generate a fully populated date dimension from
--          2016-01-01 to 2020-12-31 (covers all Olist data)
--
-- Uses a recursive CTE to generate every date in the range.
-- No CSV needed — this is 100% pure SQL.
-- =============================================================

TRUNCATE TABLE warehouse.dim_date;

INSERT INTO warehouse.dim_date (
    date_key,
    full_date,
    day_of_week,
    day_name,
    day_of_month,
    day_of_year,
    week_of_year,
    month_num,
    month_name,
    quarter_num,
    quarter_name,
    year_num,
    is_weekend
)
-- Step 1: Generate a series of dates using a recursive CTE
WITH RECURSIVE date_series AS (
    -- Base case: start date
    SELECT DATE '2016-01-01' AS d

    UNION ALL

    -- Recursive step: add one day at a time
    SELECT d + INTERVAL '1 day'
    FROM date_series
    WHERE d < DATE '2020-12-31'
)
SELECT
    -- date_key: compact integer format YYYYMMDD (e.g. 20170523)
    TO_CHAR(d, 'YYYYMMDD')::INT             AS date_key,
    d                                        AS full_date,

    -- day_of_week: PostgreSQL DOW is 0=Sunday, we shift to 1=Sunday
    EXTRACT(DOW FROM d)::SMALLINT + 1        AS day_of_week,
    TO_CHAR(d, 'Day')                        AS day_name,
    EXTRACT(DAY FROM d)::SMALLINT            AS day_of_month,
    EXTRACT(DOY FROM d)::SMALLINT            AS day_of_year,
    EXTRACT(WEEK FROM d)::SMALLINT           AS week_of_year,
    EXTRACT(MONTH FROM d)::SMALLINT          AS month_num,
    TO_CHAR(d, 'Month')                      AS month_name,
    EXTRACT(QUARTER FROM d)::SMALLINT        AS quarter_num,
    'Q' || EXTRACT(QUARTER FROM d)::INT      AS quarter_name,
    EXTRACT(YEAR FROM d)::SMALLINT           AS year_num,
    -- is_weekend: Saturday (DOW=6) or Sunday (DOW=0)
    EXTRACT(DOW FROM d) IN (0, 6)            AS is_weekend
FROM date_series;

-- Verify: should be ~1827 rows (5 years)
SELECT COUNT(*) AS total_dates,
       MIN(full_date) AS first_date,
       MAX(full_date) AS last_date
FROM warehouse.dim_date;
