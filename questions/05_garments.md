# Garments & Fashion Retail Questions (`gmt` schema)

Connect: `docker exec -it pg-analytics psql -U analyst -d analytics`

---

## Basic

1. List all brands with their country and market tier.
2. Find all garments in the `'FW'` (Fall/Winter) season.
3. Show all variants with `stock_qty = 0` (out of stock).
4. Count garments per brand.
5. Find all fabric types with cost per meter under $5.

---

## Intermediate

6. Calculate total inventory value per brand (qty * retail price).
7. Find the top-selling garments by total units sold.
8. Which collections have the highest defect rate in quality checks?
9. Find garments that have never passed a quality check.
10. Show total sales revenue per store per month.
11. Find variants with stock below 10 units for active garments.
12. Calculate the profit margin per garment (retail price vs production cost).

---

## Advanced

13. Build a size distribution report: for each garment, show % of stock per size.
14. Find collections where more than 30% of garments failed quality checks.
15. Calculate sell-through rate per collection: (units sold / units produced) * 100.
16. Using window functions, rank garments by revenue within each brand.
17. Find which fabric types have the highest return/defect correlation.
18. Build a seasonal demand analysis: compare sales of same garment across different seasons.
19. Identify production order delays: orders where completion was more than 10 days past deadline.
20. Find the most profitable store by revenue minus cost of goods sold.
