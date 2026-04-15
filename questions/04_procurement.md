# Procurement Analytics Questions (`proc` schema)

Connect: `docker exec -it pg-analytics psql -U analyst -d analytics`

---

## Basic

1. List all suppliers with their country and rating.
2. Find all purchase orders with status `'pending'`.
3. Show all items where `unit_price > 500`.
4. Count the number of purchase orders per supplier.
5. List warehouses and their current total stock value (qty * unit_cost).

---

## Intermediate

6. Find the top 5 suppliers by total purchase order value.
7. Calculate average lead time (delivery_date - order_date) per supplier.
8. Which items have stock below their reorder point?
9. Find purchase orders that were delivered late (actual > expected delivery date).
10. Calculate total spend per category per quarter.
11. Find suppliers who have never had a late delivery.
12. Show the on-time delivery rate per supplier.

---

## Advanced

13. Build a supplier scorecard: rank suppliers by on-time rate, defect rate, and avg order value combined.
14. Find items that are always ordered from the same supplier vs. items with multiple suppliers.
15. Using window functions, calculate a 3-month rolling average spend per category.
16. Identify procurement bottlenecks: purchase orders where approval took more than 7 days.
17. Find the optimal reorder quantity for each item based on historical usage (avg monthly demand * 2).
18. Calculate the total cost of stockouts: items that hit 0 qty and how many days they were out of stock.
19. Build a spend forecast using the last 6 months' average monthly spend per category.
20. Find duplicate orders: same item ordered from the same supplier within 7 days more than once.
