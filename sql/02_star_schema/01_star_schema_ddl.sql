-- =============================================================
-- FILE: sql/02_star_schema/01_star_schema_ddl.sql
-- PURPOSE: Create the star schema (dimension + fact tables)
--          in the 'warehouse' schema with proper PKs, FKs, and indexes
--
-- Star Schema Overview:
--
--   dim_date ──────┐
--   dim_customer ──┤
--   dim_product ───┼──► fact_orders (one row per order-item line)
--   dim_seller ────┘
--
-- =============================================================

-- ============================================================
-- DIMENSION: dim_date
-- A fully populated calendar table (no foreign data needed)
-- Covers 2016-01-01 to 2020-12-31 to match the Olist data range
-- ============================================================
DROP TABLE IF EXISTS warehouse.dim_date CASCADE;
CREATE TABLE warehouse.dim_date (
    date_key        INT          NOT NULL,   -- surrogate key: YYYYMMDD integer
    full_date       DATE         NOT NULL,
    day_of_week     SMALLINT     NOT NULL,   -- 1=Sunday … 7=Saturday
    day_name        VARCHAR(10)  NOT NULL,
    day_of_month    SMALLINT     NOT NULL,
    day_of_year     SMALLINT     NOT NULL,
    week_of_year    SMALLINT     NOT NULL,
    month_num       SMALLINT     NOT NULL,
    month_name      VARCHAR(10)  NOT NULL,
    quarter_num     SMALLINT     NOT NULL,
    quarter_name    VARCHAR(2)   NOT NULL,   -- Q1, Q2, Q3, Q4
    year_num        SMALLINT     NOT NULL,
    is_weekend      BOOLEAN      NOT NULL,
    CONSTRAINT pk_dim_date PRIMARY KEY (date_key)
);

-- ============================================================
-- DIMENSION: dim_customer
-- One row per unique customer (deduplicated via customer_unique_id)
-- ============================================================
DROP TABLE IF EXISTS warehouse.dim_customer CASCADE;
CREATE TABLE warehouse.dim_customer (
    customer_key      SERIAL       NOT NULL,   -- surrogate key
    customer_id       VARCHAR(50)  NOT NULL,   -- Olist transaction-level ID
    customer_unique_id VARCHAR(50) NOT NULL,   -- true customer identifier
    city              VARCHAR(100),
    state             VARCHAR(5),
    zip_code_prefix   VARCHAR(10),
    CONSTRAINT pk_dim_customer PRIMARY KEY (customer_key),
    CONSTRAINT uq_dim_customer_id UNIQUE (customer_id)
);

-- ============================================================
-- DIMENSION: dim_product
-- One row per product with English category name
-- ============================================================
DROP TABLE IF EXISTS warehouse.dim_product CASCADE;
CREATE TABLE warehouse.dim_product (
    product_key           SERIAL       NOT NULL,  -- surrogate key
    product_id            VARCHAR(50)  NOT NULL,
    category_name_pt      VARCHAR(100),           -- Portuguese original
    category_name_en      VARCHAR(100),           -- English translation
    product_weight_g      NUMERIC(10,2),
    product_length_cm     NUMERIC(8,2),
    product_height_cm     NUMERIC(8,2),
    product_width_cm      NUMERIC(8,2),
    CONSTRAINT pk_dim_product PRIMARY KEY (product_key),
    CONSTRAINT uq_dim_product_id UNIQUE (product_id)
);

-- ============================================================
-- DIMENSION: dim_seller
-- One row per seller
-- ============================================================
DROP TABLE IF EXISTS warehouse.dim_seller CASCADE;
CREATE TABLE warehouse.dim_seller (
    seller_key          SERIAL      NOT NULL,   -- surrogate key
    seller_id           VARCHAR(50) NOT NULL,
    city                VARCHAR(100),
    state               VARCHAR(5),
    zip_code_prefix     VARCHAR(10),
    CONSTRAINT pk_dim_seller PRIMARY KEY (seller_key),
    CONSTRAINT uq_dim_seller_id UNIQUE (seller_id)
);

-- ============================================================
-- FACT: fact_orders
-- Grain: one row per order-item (each physical item in an order)
-- Contains FK references to all four dimensions plus measures
-- ============================================================
DROP TABLE IF EXISTS warehouse.fact_orders CASCADE;
CREATE TABLE warehouse.fact_orders (
    order_item_sk           BIGSERIAL    NOT NULL,  -- surrogate key

    -- Natural keys (kept for traceability / debugging)
    order_id                VARCHAR(50)  NOT NULL,
    order_item_id           SMALLINT     NOT NULL,  -- line number within order

    -- Foreign keys to dimensions
    customer_key            INT          NOT NULL,
    product_key             INT          NOT NULL,
    seller_key              INT          NOT NULL,
    order_purchase_date_key INT          NOT NULL,  -- FK to dim_date
    order_delivered_date_key INT,                   -- NULL if not yet delivered
    order_estimated_date_key INT         NOT NULL,

    -- Measures
    price                   NUMERIC(12,2) NOT NULL DEFAULT 0,
    freight_value           NUMERIC(12,2) NOT NULL DEFAULT 0,
    total_amount            NUMERIC(12,2) GENERATED ALWAYS AS (price + freight_value) STORED,
    payment_value           NUMERIC(12,2),
    payment_type            VARCHAR(30),
    review_score            SMALLINT,     -- 1–5 stars; NULL if no review
    order_status            VARCHAR(30)   NOT NULL,

    -- Delivery metrics (pre-calculated for fast analytics)
    days_to_delivery        INT,          -- actual delivery - purchase date
    days_delivery_vs_estimate INT,        -- negative = early, positive = late

    CONSTRAINT pk_fact_orders PRIMARY KEY (order_item_sk),
    CONSTRAINT fk_fo_customer   FOREIGN KEY (customer_key)
        REFERENCES warehouse.dim_customer (customer_key),
    CONSTRAINT fk_fo_product    FOREIGN KEY (product_key)
        REFERENCES warehouse.dim_product  (product_key),
    CONSTRAINT fk_fo_seller     FOREIGN KEY (seller_key)
        REFERENCES warehouse.dim_seller   (seller_key),
    CONSTRAINT fk_fo_order_date FOREIGN KEY (order_purchase_date_key)
        REFERENCES warehouse.dim_date     (date_key),
    CONSTRAINT fk_fo_est_date   FOREIGN KEY (order_estimated_date_key)
        REFERENCES warehouse.dim_date     (date_key)
    -- Note: fk_fo_delivered_date is omitted because it can be NULL
    -- (undelivered orders) which is valid; we enforce it via ETL logic
);

-- ============================================================
-- INDEXES
-- Without indexes, every analytics query on fact_orders would
-- do a full table scan over ~110k rows — slow and expensive.
-- ============================================================

-- Index on each foreign key so JOINs are fast
CREATE INDEX IF NOT EXISTS idx_fo_customer_key   ON warehouse.fact_orders (customer_key);
CREATE INDEX IF NOT EXISTS idx_fo_product_key    ON warehouse.fact_orders (product_key);
CREATE INDEX IF NOT EXISTS idx_fo_seller_key     ON warehouse.fact_orders (seller_key);
CREATE INDEX IF NOT EXISTS idx_fo_purchase_date  ON warehouse.fact_orders (order_purchase_date_key);
CREATE INDEX IF NOT EXISTS idx_fo_order_status   ON warehouse.fact_orders (order_status);

-- Composite index for time-series revenue queries (most common access pattern)
CREATE INDEX IF NOT EXISTS idx_fo_date_revenue
    ON warehouse.fact_orders (order_purchase_date_key, price);

-- Index on review_score for filtering / aggregation
CREATE INDEX IF NOT EXISTS idx_fo_review_score   ON warehouse.fact_orders (review_score);

-- Indexes on dimension lookup columns
CREATE INDEX IF NOT EXISTS idx_dc_unique_id      ON warehouse.dim_customer (customer_unique_id);
CREATE INDEX IF NOT EXISTS idx_dp_category_en    ON warehouse.dim_product  (category_name_en);
CREATE INDEX IF NOT EXISTS idx_ds_state          ON warehouse.dim_seller   (state);

-- ============================================================
-- Confirm all tables exist
-- ============================================================
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'warehouse'
ORDER BY table_name;
