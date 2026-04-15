# E-Commerce Questions (`ecom` schema)

Connect: `docker exec -it pg-analytics psql -U analyst -d analytics`

---

## Basic

1. List all customers with their email and the tier they belong to.
2. Show all products where `base_price > 100`, ordered by price descending.
3. Find all orders with status `'delivered'`.
4. Count how many products belong to each category.
5. Show all coupons that have not expired yet (expires_at > NOW()).

---

## Intermediate

6. Find the total amount spent by each customer (sum of `order_items.unit_price * quantity`). Show customer name and total.
7. Which 5 products have the highest total revenue?
8. How many orders were placed each month in the last year?
9. Find customers who have never placed an order.
10. Calculate the average order value per customer tier.
11. List products that have been returned more than once, with return count.
12. Find the most-used coupon code and how many times it was used.

---

## Advanced

13. Calculate the customer lifetime value (CLV): total spend per customer, only for active customers who joined more than 6 months ago.
14. Find the month-over-month revenue growth rate.
15. Rank customers by total spend within each tier using window functions (`RANK() OVER`).
16. For each product, show: total sold, total returned, and net sold. Flag products where return rate > 20%.
17. Write a query to find "frequently bought together" product pairs (products that appear in the same order).
18. Build a cohort analysis: group customers by the month they joined, and show average orders per cohort in their first 3 months.
19. Find customers whose last order was more than 90 days ago (churned customers).
20. Calculate a running total of revenue by month using a window function.
