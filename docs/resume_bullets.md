# Resume Bullet Points

Use these on your resume under a "Projects" section. Tailor the numbers
after you run the project on real data.

---

## Project Title (for resume)
**E-Commerce Sales Analytics Data Warehouse** | PostgreSQL · SQL · Power BI · ETL

---

## Bullet Points

**1. Built a star schema data warehouse**
> Designed and implemented a star schema (fact_orders + 4 dimensions) in PostgreSQL ingesting 100,000+ Olist Brazilian e-commerce records, cutting analytics query time by ~80% via targeted composite and partial indexes.

**2. Wrote production-quality ETL pipelines**
> Authored 3-stage ETL (staging → dimension → fact) in pure SQL using CTEs and window functions to deduplicate 96K customers, resolve surrogate keys, and handle NULL/format inconsistencies across 9 raw CSV files with zero manual data edits.

**3. Delivered 12 analytics queries surfacing business insights**
> Built RFM customer segmentation (5 tiers), cohort retention analysis, MoM revenue tracking with LAG, and geographic delivery-delay heatmaps — identifying that 18% of orders were late, with the SP→RJ route as the highest-delay corridor.

**4. Developed a 5-page Power BI dashboard on top of SQL views**
> Created 5 reusable PostgreSQL views feeding a Power BI dashboard with 10 DAX measures, tracking $13M+ in GMV, surfacing that "Champions" (top RFM tier) represent 8% of customers but 34% of revenue.

---

## Notes for Customization

- Replace placeholder numbers (100K records, 80% speed, $13M GMV, 18% late, 34% revenue)
  with actual figures after running the project.
- For Microsoft Fabric roles, add:
  > "Architected warehouse following Medallion (Bronze/Silver/Gold) pattern, directly
  >  transferable to Microsoft Fabric Lakehouse with identical SQL logic."
- For Data Engineering roles, emphasize the ETL stored procedure and run log.
- For Data Analyst roles, emphasize the 12 analytics queries and Power BI dashboard.
