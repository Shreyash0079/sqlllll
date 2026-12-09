# E-Commerce Sales Analytics Warehouse

A complete, portfolio-ready data warehouse built on the **Olist Brazilian E-Commerce** dataset.  
Stack: **PostgreSQL · SQL · Power BI**

---

## ER Diagram (Star Schema)

```mermaid
erDiagram
    dim_date {
        int date_key PK
        date full_date
        smallint day_of_week
        varchar day_name
        smallint day_of_month
        smallint day_of_year
        smallint week_of_year
        smallint month_num
        varchar month_name
        smallint quarter_num
        varchar quarter_name
        smallint year_num
        boolean is_weekend
    }

    dim_customer {
        int customer_key PK
        varchar customer_id
        varchar customer_unique_id
        varchar city
        varchar state
        varchar zip_code_prefix
    }

    dim_product {
        int product_key PK
        varchar product_id
        varchar category_name_pt
        varchar category_name_en
        numeric product_weight_g
        numeric product_length_cm
        numeric product_height_cm
        numeric product_width_cm
    }

    dim_seller {
        int seller_key PK
        varchar seller_id
        varchar city
        varchar state
        varchar zip_code_prefix
    }

    fact_orders {
        bigint order_item_sk PK
        varchar order_id
        smallint order_item_id
        int customer_key FK
        int product_key FK
        int seller_key FK
        int order_purchase_date_key FK
        int order_delivered_date_key FK
        int order_estimated_date_key FK
        numeric price
        numeric freight_value
        numeric total_amount
        numeric payment_value
        varchar payment_type
        smallint review_score
        varchar order_status
        int days_to_delivery
        int days_delivery_vs_estimate
    }

    dim_date       ||--o{ fact_orders : "order_purchase_date_key"
    dim_customer   ||--o{ fact_orders : "customer_key"
    dim_product    ||--o{ fact_orders : "product_key"
    dim_seller     ||--o{ fact_orders : "seller_key"
```

---

## Folder Structure

```
ecommerce-analytics-warehouse/
│
├── data/
│   ├── raw/              ← Place the Olist CSV files here
│   └── processed/        ← (optional) cleaned exports
│
├── sql/
│   ├── 01_staging/
│   │   ├── 01_create_database.sql     ← Create DB + schemas
│   │   ├── 02_staging_ddl.sql         ← Raw staging tables (all TEXT columns)
│   │   └── 03_load_staging.sql        ← COPY CSV → staging tables
│   │
│   ├── 02_star_schema/
│   │   └── 01_star_schema_ddl.sql     ← Fact + dimension DDL + indexes
│   │
│   ├── 03_etl/
│   │   ├── 01_populate_dim_date.sql   ← Generate date dimension
│   │   ├── 02_populate_dimensions.sql ← Load dim_customer/product/seller
│   │   └── 03_populate_fact_orders.sql← Load fact table (main ETL)
│   │
│   ├── 04_analytics/
│   │   ├── 01_revenue_trends.sql      ← Queries 1 & 2: MoM revenue, quarterly
│   │   ├── 02_top_products.sql        ← Query 3: Top N per category
│   │   ├── 03_customer_segmentation.sql ← Queries 4 & 5: Repeat customers, RFM
│   │   ├── 04_delivery_analysis.sql   ← Queries 6 & 7: Delivery performance
│   │   ├── 05_seller_performance.sql  ← Queries 8 & 9: Seller scorecard
│   │   └── 06_advanced_analytics.sql  ← Queries 10–12: Cohort, payments, heatmap
│   │
│   ├── 05_views/
│   │   └── 01_powerbi_views.sql       ← 5 views for Power BI
│   │
│   ├── 06_procedures/
│   │   └── 01_refresh_warehouse.sql   ← Stored procedure + ETL run log
│   │
│   └── 07_performance/
│       └── 01_explain_analyze.sql     ← EXPLAIN ANALYZE before/after indexes
│
├── dashboard/
│   └── powerbi_dashboard_plan.md      ← 5-page dashboard plan + DAX measures
│
├── docs/
│   └── resume_bullets.md              ← 4 resume bullet points
│
└── README.md                          ← This file
```

---

## Setup Instructions

### Prerequisites

- PostgreSQL 14+ installed and running
- `psql` command-line tool available
- Power BI Desktop (free from Microsoft)
- Olist dataset downloaded from [Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

### Step-by-Step (run in this exact order)

**Step 1 — Get the data**
```
1. Download the Olist dataset from Kaggle (requires free account)
2. Unzip all 9 CSV files into:  data/raw/
```

**Step 2 — Create the database and schemas**
```sql
-- Connect to PostgreSQL as a superuser
psql -U postgres

-- Run the first script
\i sql/01_staging/01_create_database.sql

-- Connect to the new database
\c ecommerce_dw
```

**Step 3 — Create staging tables**
```sql
\i sql/01_staging/02_staging_ddl.sql
```

**Step 4 — Load raw CSVs into staging**
```sql
-- IMPORTANT: First edit 03_load_staging.sql and replace
-- '/absolute/path/to/data/raw/' with your actual path.
\i sql/01_staging/03_load_staging.sql
```

**Step 5 — Create the star schema**
```sql
\i sql/02_star_schema/01_star_schema_ddl.sql
```

**Step 6 — Run ETL (populate dimensions + fact table)**
```sql
\i sql/03_etl/01_populate_dim_date.sql
\i sql/03_etl/02_populate_dimensions.sql
\i sql/03_etl/03_populate_fact_orders.sql
```

**Step 7 — Create analytics views**
```sql
\i sql/05_views/01_powerbi_views.sql
```

**Step 8 — Create stored procedure**
```sql
\i sql/06_procedures/01_refresh_warehouse.sql
```

**Step 9 — Run analytics queries**
```sql
\i sql/04_analytics/01_revenue_trends.sql
\i sql/04_analytics/02_top_products.sql
\i sql/04_analytics/03_customer_segmentation.sql
\i sql/04_analytics/04_delivery_analysis.sql
\i sql/04_analytics/05_seller_performance.sql
\i sql/04_analytics/06_advanced_analytics.sql
```

**Step 10 — Performance tuning demo**
```sql
\i sql/07_performance/01_explain_analyze.sql
```

**Step 11 — Connect Power BI**
```
1. Open Power BI Desktop
2. Get Data → PostgreSQL → localhost:5432 / ecommerce_dw
3. Select all warehouse.vw_* views
4. Follow dashboard/powerbi_dashboard_plan.md
```

---

## Analytics Queries Summary

| # | File | Query | Techniques Used |
|---|------|-------|-----------------|
| 1 | 01_revenue_trends.sql | Monthly Revenue + MoM Growth | CTE, LAG, running total |
| 2 | 01_revenue_trends.sql | Quarterly YoY Revenue Pivot | CTE, conditional aggregation |
| 3 | 02_top_products.sql | Top 3 Products per Category | CTE, RANK, NTILE |
| 4 | 03_customer_segmentation.sql | Repeat vs One-Time Customers | CTE, CASE, window aggregate |
| 5 | 03_customer_segmentation.sql | RFM Segmentation | Multi-CTE, NTILE scoring |
| 6 | 04_delivery_analysis.sql | Delivery On-Time Rate (monthly) | CTE, running AVG window |
| 7 | 04_delivery_analysis.sql | Delay by Seller→Customer State | CTE, RANK, geographic filter |
| 8 | 05_seller_performance.sql | Seller Performance Scorecard | CTE, RANK, NTILE decile |
| 9 | 05_seller_performance.sql | Seller Revenue Growth (LAG) | CTE, LAG partitioned by seller |
| 10 | 06_advanced_analytics.sql | Customer Cohort Retention | Multi-CTE, date arithmetic |
| 11 | 06_advanced_analytics.sql | Payment Type Running Total | CTE, SUM OVER, share % |
| 12 | 06_advanced_analytics.sql | Category Revenue Heatmap YoY | CTE, pivot, LAG, RANK |

---

## Key Insights (populate after running on real data)

> Replace the placeholders below with actual numbers from your query results.

- **Revenue growth:** Revenue grew **X%** from 2017 to 2018, with **Q4** as the strongest quarter.
- **Top category:** `bed_bath_table` and `health_beauty` were the highest-grossing categories in 2018.
- **Late deliveries:** Approximately **18%** of delivered orders arrived after the estimated date.
- **Worst route:** Seller state **SP → customer state RJ** had the highest late-delivery rate.
- **Customer loyalty:** Only **~3%** of customers placed more than one order, confirming a one-time-purchase market.
- **RFM Champions:** The top RFM tier represents ~**8%** of customers but drives **~34%** of total revenue.
- **Best payment method:** Credit card dominates with **~75%** of payment volume.

---

## Screenshots

> Add screenshots of your Power BI dashboard pages here after building them.

| Page | Screenshot |
|------|------------|
| Executive Overview | `docs/screenshots/page1_overview.png` |
| Product Analysis | `docs/screenshots/page2_products.png` |
| Customer Intelligence | `docs/screenshots/page3_customers.png` |
| Delivery & Operations | `docs/screenshots/page4_delivery.png` |
| Seller Leaderboard | `docs/screenshots/page5_sellers.png` |

---

## Technologies Used

| Tool | Purpose |
|------|---------|
| PostgreSQL 14+ | Database engine, star schema, ETL |
| SQL (pure) | Staging, ETL, analytics, views, stored procedure |
| Power BI Desktop | Dashboard and visualization layer |
| Mermaid | ER diagram in README |

---

## Dataset

**Olist Brazilian E-Commerce Public Dataset**  
Source: [Kaggle — Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)  
~100,000 orders from 2016–2018 across Brazilian marketplaces.  
License: CC BY-NC-SA 4.0

---

## Author

Computer Engineering Student  
Target Roles: Data Analyst · Data Scientist · Data Engineer · Microsoft Fabric  
GitHub: [your-github-handle]
