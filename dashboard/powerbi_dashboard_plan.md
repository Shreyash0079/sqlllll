# Power BI Dashboard Plan — E-Commerce Sales Analytics

## Connection Setup

1. Open Power BI Desktop → **Get Data** → **PostgreSQL**
2. Server: `localhost:5432`, Database: `ecommerce_dw`
3. Import these views (use **DirectQuery** for live data, **Import** for speed):
   - `warehouse.vw_sales_summary`
   - `warehouse.vw_monthly_kpis`
   - `warehouse.vw_category_performance`
   - `warehouse.vw_seller_scorecard`
   - `warehouse.vw_rfm_segments`

---

## Dashboard Pages

---

### Page 1: Executive Overview

**Purpose:** One-screen snapshot of business health for a manager.

| Visual | Type | Data Source | Notes |
|--------|------|-------------|-------|
| Total Revenue | KPI Card | `vw_monthly_kpis` → SUM of `total_revenue` | Show with MoM % change |
| Total Orders | KPI Card | `vw_monthly_kpis` → SUM of `total_orders` | |
| Avg Review Score | KPI Card | `vw_monthly_kpis` → AVG `avg_review_score` | Color: green ≥ 4, red < 3 |
| Late Delivery Rate | KPI Card | `vw_monthly_kpis` → AVG `late_delivery_pct` | |
| Revenue Over Time | Line Chart | `vw_monthly_kpis` | X=month, Y=revenue, secondary Y=MoM growth % |
| Revenue by State | Filled Map | `vw_sales_summary` | Color saturation = revenue |
| Order Status Breakdown | Donut Chart | `vw_sales_summary` → `order_status` | |

**Slicers:**
- Year (2016, 2017, 2018)
- Quarter (Q1–Q4)
- Order Status

---

### Page 2: Product & Category Analysis

**Purpose:** Understand which categories and products drive revenue.

| Visual | Type | Data Source | Notes |
|--------|------|-------------|-------|
| Top 10 Categories by Revenue | Horizontal Bar Chart | `vw_category_performance` | Sorted descending |
| Category Revenue Trend | Area Chart | `vw_category_performance` | Multi-line, one per category |
| YoY Category Growth | Column Chart (clustered) | `vw_category_performance` | 2017 vs 2018 side-by-side |
| Avg Review by Category | Bar Chart | `vw_category_performance` | Highlight categories < 3.5 stars |
| Category Table | Matrix | `vw_category_performance` | Revenue, Orders, Avg Price, Stars |

**Slicers:**
- Category (multi-select)
- Year / Quarter

---

### Page 3: Customer Intelligence

**Purpose:** Understand customer segments and buying behavior.

| Visual | Type | Data Source | Notes |
|--------|------|-------------|-------|
| RFM Segment Donut | Donut Chart | `vw_rfm_segments` → `rfm_segment` | Show % per segment |
| Segment Revenue Bar | Bar Chart | `vw_rfm_segments` → SUM monetary per segment | |
| Recency vs Monetary Scatter | Scatter Chart | `vw_rfm_segments` | X=recency_days, Y=monetary, size=frequency |
| New vs Repeat Customers (monthly) | Stacked Column | `vw_sales_summary` | Need DAX measure — see below |
| Top Customers Table | Table | `vw_rfm_segments` | Top 20 by monetary, with segment label |

**Slicers:**
- RFM Segment
- Year

---

### Page 4: Delivery & Operations

**Purpose:** Operations team view — where are we failing on delivery?

| Visual | Type | Data Source | Notes |
|--------|------|-------------|-------|
| On-Time vs Late Gauge | Gauge Chart | `vw_monthly_kpis` → late_delivery_pct | Target: < 10% late |
| Avg Delivery Days Trend | Line Chart | `vw_monthly_kpis` | X=month, Y=avg_delivery_days |
| Late Rate by Seller State | Map / Bar | `vw_seller_scorecard` | Highlight worst states |
| Delivery Days Distribution | Histogram | `vw_sales_summary` | X=days_to_delivery bins |
| Late Orders Table | Table | `vw_sales_summary` → filter is_late_delivery=TRUE | |

**Slicers:**
- Seller State
- Customer State
- Year / Quarter

---

### Page 5: Seller Leaderboard

**Purpose:** Rank and compare sellers across all KPIs.

| Visual | Type | Data Source | Notes |
|--------|------|-------------|-------|
| Top 20 Sellers by Revenue | Horizontal Bar | `vw_seller_scorecard` | |
| Revenue vs Avg Stars Scatter | Scatter Chart | `vw_seller_scorecard` | X=total_revenue, Y=avg_review_score |
| Seller Tier Breakdown | Donut Chart | — computed via DAX — | Elite / Top / Standard / Needs Review |
| Seller Detail Table | Matrix | `vw_seller_scorecard` | All KPIs, sortable |

---

## DAX Measures

Add these in Power BI's **Modeling** tab → **New Measure**.

```dax
-- 1. Total Revenue
Total Revenue =
SUM(vw_sales_summary[price])

-- 2. Total Orders (distinct order count)
Total Orders =
DISTINCTCOUNT(vw_sales_summary[order_id])

-- 3. Average Order Value
Avg Order Value =
DIVIDE([Total Revenue], [Total Orders])

-- 4. Month-over-Month Revenue Growth %
MoM Revenue Growth % =
VAR CurrentRevenue = [Total Revenue]
VAR PrevMonthRevenue =
    CALCULATE(
        [Total Revenue],
        DATEADD(vw_monthly_kpis[full_date_col], -1, MONTH)
    )
RETURN
    DIVIDE(CurrentRevenue - PrevMonthRevenue, PrevMonthRevenue, BLANK())

-- 5. Late Delivery Rate %
Late Delivery Rate % =
DIVIDE(
    COUNTROWS(FILTER(vw_sales_summary, vw_sales_summary[is_late_delivery] = TRUE())),
    COUNTROWS(FILTER(vw_sales_summary, vw_sales_summary[days_to_delivery] <> BLANK())),
    0
)

-- 6. Average Review Score
Avg Review Score =
AVERAGEX(
    FILTER(vw_sales_summary, vw_sales_summary[review_score] <> BLANK()),
    vw_sales_summary[review_score]
)

-- 7. Revenue Running Total (time intelligence)
Revenue Running Total =
CALCULATE(
    [Total Revenue],
    DATESYTD(vw_monthly_kpis[order_date])
)

-- 8. Repeat Customer Count
-- (Customers with more than 1 order)
Repeat Customers =
CALCULATE(
    DISTINCTCOUNT(vw_sales_summary[customer_unique_id]),
    FILTER(
        SUMMARIZE(
            vw_sales_summary,
            vw_sales_summary[customer_unique_id],
            "OrderCount", DISTINCTCOUNT(vw_sales_summary[order_id])
        ),
        [OrderCount] > 1
    )
)

-- 9. Repeat Customer Rate %
Repeat Customer Rate % =
DIVIDE(
    [Repeat Customers],
    DISTINCTCOUNT(vw_sales_summary[customer_unique_id]),
    0
)

-- 10. Champions Revenue Share %
Champions Revenue % =
DIVIDE(
    CALCULATE(
        [Total Revenue],
        vw_rfm_segments[rfm_segment] = "Champions"
    ),
    [Total Revenue],
    0
)
```

---

## Suggested Color Theme

| Metric / Segment | Color |
|-----------------|-------|
| Revenue (positive) | #2D6A4F (dark green) |
| Revenue (negative trend) | #D62828 (red) |
| Champions | #F4A261 (gold) |
| Loyal Customers | #2D6A4F |
| At Risk | #E76F51 (orange) |
| Lost Customers | #D62828 |
| Late Delivery | #E63946 |
| On-Time Delivery | #57CC99 |

---

## Recommended Report Theme File

Save as `dashboard/olist_theme.json` and import via View → Themes:

```json
{
  "name": "Olist Analytics",
  "dataColors": ["#2D6A4F","#52B788","#F4A261","#E76F51","#D62828","#457B9D","#1D3557","#A8DADC"],
  "background": "#FFFFFF",
  "foreground": "#1D3557",
  "tableAccent": "#52B788"
}
```
