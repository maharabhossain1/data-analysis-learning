# SQL Practice Questions — Basic to Advanced

All schemas are loaded when you run `docker compose up -d`.
Connect: `docker exec -it pg-analytics psql -U analyst -d analytics`

---

## E-COMMERCE  (`ecom` schema)

### Basic
1. List all customers with their email and the tier they belong to.
2. Show all products where `base_price > 100`, ordered by price descending.
3. Find all orders with status `'delivered'`.
4. Count how many products belong to each category.
5. Show all coupons that have not expired yet (expires_at > NOW()).

### Intermediate
6. Find the total amount spent by each customer (sum of `order_items.unit_price * quantity`). Show customer name and total.
7. Which 5 products have the highest total revenue?
8. How many orders were placed each month in the last year?
9. Find customers who have never placed an order.
10. Calculate the average order value per customer tier.
11. List products that have been returned more than once, with return count.
12. Find the most-used coupon code and how many times it was used.

### Advanced
13. Calculate the customer lifetime value (CLV): total spend per customer, only for active customers who joined more than 6 months ago.
14. Find the month-over-month revenue growth rate.
15. Rank customers by total spend within each tier using window functions (`RANK() OVER`).
16. For each product, show: total sold, total returned, and net sold. Flag products where return rate > 20%.
17. Write a query to find "frequently bought together" product pairs (products that appear in the same order).
18. Build a cohort analysis: group customers by the month they joined, and show average orders per cohort in their first 3 months.
19. Find customers whose last order was more than 90 days ago (churned customers).
20. Calculate a running total of revenue by month using a window function.

---

## HEALTHCARE & INSURANCE  (`hc` schema)

### Basic
1. List all doctors and their specialization names.
2. Find all patients with blood type `'O+'`.
3. Show all appointments with status `'completed'` in the last 30 days.
4. Count how many insurance policies belong to each plan type (HMO, PPO, etc.).
5. List hospitals ordered by rating descending.

### Intermediate
6. Find the top 3 most-visited doctors by appointment count.
7. Calculate the average consultation fee by specialization.
8. Find patients who have active insurance coverage AND had an appointment in the last 6 months.
9. Which diagnoses (ICD codes) were recorded most frequently this year?
10. Show total claim amounts per patient, with their insurance plan name.
11. Find doctors with no appointments in the last 60 days.
12. Calculate the approval rate for claims per insurance plan.

### Advanced
13. Find patients whose total approved claim amount exceeds their policy's coverage limit.
14. For each hospital, calculate the average time between appointment booking and the actual appointment date.
15. Find patients with more than 3 different diagnoses in the past year — possible high-risk flag.
16. Calculate the claim rejection rate per insurance provider over the last 12 months, month by month.
17. Build a report: for each specialization, show number of doctors, total appointments, avg claim value.
18. Find patients who were prescribed a medication after every appointment (every visit resulted in a prescription).
19. Using a CTE, calculate how much each patient has paid out-of-pocket (total claims - approved amount).
20. Find the correlation pattern: do patients with higher deductible plans file fewer claims? (Group by plan deductible ranges and avg claim count.)

---

## WEB ANALYTICS  (`wa` schema)

### Basic
1. List all pages and their average time on page.
2. Find sessions that lasted more than 10 minutes.
3. Count how many sessions came from each traffic source (organic, paid, social, etc.).
4. Show the top 10 most visited pages by page view count.
5. Find all users who came from `'google'` as their referrer.

### Intermediate
6. Calculate the bounce rate per landing page (sessions where only 1 page was viewed).
7. Find the average session duration per traffic source.
8. Which UTM campaigns drove the most conversions?
9. Find users who visited the site more than 5 times in the last 30 days.
10. Show the funnel: how many users went from homepage → product page → cart → checkout → purchase.
11. Calculate the conversion rate per device type (mobile, desktop, tablet).
12. Find the most common exit pages (last page viewed in a session).

### Advanced
13. Calculate the 7-day and 30-day retention rate: of users who first visited N days ago, what % came back?
14. Build a session-level funnel analysis using window functions — track each user's journey step by step.
15. Find users with unusual behavior: more than 50 page views in a single session (possible bots).
16. Calculate revenue per session for sessions that led to a conversion.
17. Using LAG/LEAD, find the most common page-to-page transitions (page A → page B).
18. Identify drop-off points in the checkout funnel by comparing unique users at each step.
19. Calculate the average number of sessions a user needs before making their first purchase.
20. Build a cohort table: group users by first-visit week and show weekly active return rates for 8 weeks.

---

## PROCUREMENT  (`proc` schema)

### Basic
1. List all suppliers with their country and rating.
2. Find all purchase orders with status `'pending'`.
3. Show all items where `unit_price > 500`.
4. Count the number of purchase orders per supplier.
5. List warehouses and their current total stock value (qty * unit_cost).

### Intermediate
6. Find the top 5 suppliers by total purchase order value.
7. Calculate average lead time (delivery_date - order_date) per supplier.
8. Which items have stock below their reorder point?
9. Find purchase orders that were delivered late (actual > expected delivery date).
10. Calculate total spend per category per quarter.
11. Find suppliers who have never had a late delivery.
12. Show the on-time delivery rate per supplier.

### Advanced
13. Build a supplier scorecard: rank suppliers by on-time rate, defect rate, and avg order value combined.
14. Find items that are always ordered from the same supplier vs. items with multiple suppliers.
15. Using window functions, calculate a 3-month rolling average spend per category.
16. Identify procurement bottlenecks: purchase orders where approval took more than 7 days.
17. Find the optimal reorder quantity for each item based on historical usage (avg monthly demand * 2).
18. Calculate the total cost of stockouts: items that hit 0 qty and how many days they were out of stock.
19. Build a spend forecast using the last 6 months' average monthly spend per category.
20. Find duplicate orders: same item ordered from the same supplier within 7 days more than once.

---

## GARMENTS  (`gmt` schema)

### Basic
1. List all brands with their country and market tier.
2. Find all garments in the `'FW'` (Fall/Winter) season.
3. Show all variants with `stock_qty = 0` (out of stock).
4. Count garments per brand.
5. Find all fabric types with cost per meter under $5.

### Intermediate
6. Calculate total inventory value per brand (qty * retail price).
7. Find the top-selling garments by total units sold.
8. Which collections have the highest defect rate in quality checks?
9. Find garments that have never passed a quality check.
10. Show total sales revenue per store per month.
11. Find variants with stock below 10 units for active garments.
12. Calculate the profit margin per garment (retail price vs production cost).

### Advanced
13. Build a size distribution report: for each garment, show % of stock per size.
14. Find collections where more than 30% of garments failed quality checks.
15. Calculate sell-through rate per collection: (units sold / units produced) * 100.
16. Using window functions, rank garments by revenue within each brand.
17. Find which fabric types have the highest return/defect correlation.
18. Build a seasonal demand analysis: compare sales of same garment across different seasons.
19. Identify production order delays: orders where completion was more than 10 days past deadline.
20. Find the most profitable store by revenue minus cost of goods sold.

---

## FINANCIAL  (`fin` schema)

### Basic
1. List all clients with their credit score and risk profile.
2. Find all accounts with a balance over $50,000.
3. Show all credit cards that are currently blocked or cancelled.
4. Count how many loans are in each status (active, paid_off, defaulted).
5. Find all transactions with amount > $1,000.

### Intermediate
6. Calculate the total balance per client across all their accounts.
7. Find clients whose credit card balance is more than 50% of their credit limit (high utilization).
8. What is the total outstanding loan balance per loan product type?
9. Which clients have both a savings account AND an active loan?
10. Calculate total interest earned per account (balance * interest_rate).
11. Find all transactions flagged as suspicious (`is_flagged = TRUE`) in the last 30 days.
12. Show the top 5 merchants by total card spend.

### Advanced
13. Calculate the debt-to-income ratio for each client: total monthly loan payments / (annual_income / 12).
14. Find clients who are over their credit limit on any card.
15. Build a loan performance report: for each loan product, show avg days past due, default rate, total outstanding.
16. Using window functions, calculate a running balance for each account ordered by transaction date.
17. Find clients whose investment portfolio value has grown more than 20% from their avg cost basis.
18. Calculate unrealized gain/loss per holding: (current_price - avg_cost) * quantity.
19. Build a monthly cash flow report per client: total credits vs total debits vs net.
20. Find "at-risk" clients: credit score < 650, any loan with days_past_due > 0, AND credit utilization > 70%.

---

## CROSS-SCHEMA CHALLENGES (Advanced)

These require joining across multiple schemas — great for practicing real-world complexity.

1. **Customer Health Check**: Find e-commerce customers (`ecom.customers`) who also have a healthcare insurance policy (`hc.insurance_policies`), matching on email. Show their total spend in both systems.

2. **High-Value Risk**: Find financial clients (`fin.clients`) with a debt-to-income ratio > 0.40 who also have e-commerce orders totaling more than $5,000 in the last year.

3. **Web-to-Purchase Funnel**: Join web analytics sessions with e-commerce orders (by user/customer email if available) to find the average number of site visits before a first purchase.

4. **Supplier Financial Health**: Compare procurement spend (`proc`) with financial transaction data (`fin`) for the same time periods to identify months where procurement costs exceeded budget by more than 20%.

5. **Full Business Dashboard Query**: Write a single query (using CTEs) that returns one row per month for the last 12 months, showing:
   - Total e-commerce revenue
   - New customers acquired
   - Total loan disbursements
   - Total procurement spend
   - Web sessions count

---

## WINDOW FUNCTION DRILLS

Practice these patterns — they come up constantly in analytics roles.

```sql
-- 1. ROW_NUMBER: rank rows within a partition
SELECT client_id, amount,
       ROW_NUMBER() OVER (PARTITION BY client_id ORDER BY amount DESC) AS rn
FROM fin.transactions;

-- 2. LAG/LEAD: compare with previous/next row
SELECT created_at, amount,
       LAG(amount) OVER (ORDER BY created_at) AS prev_amount,
       amount - LAG(amount) OVER (ORDER BY created_at) AS change
FROM fin.transactions WHERE account_id = 1;

-- 3. Running total
SELECT created_at, amount,
       SUM(amount) OVER (PARTITION BY account_id ORDER BY created_at) AS running_balance
FROM fin.transactions;

-- 4. Moving average (7-day)
SELECT created_at, amount,
       AVG(amount) OVER (ORDER BY created_at ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS moving_avg_7
FROM fin.transactions;

-- 5. NTILE: divide into quartiles
SELECT client_id, annual_income,
       NTILE(4) OVER (ORDER BY annual_income) AS income_quartile
FROM fin.clients;
```

---

## CTE & SUBQUERY DRILLS

```sql
-- Pattern: multi-step aggregation with CTEs
WITH monthly_spend AS (
    SELECT DATE_TRUNC('month', created_at) AS month,
           account_id,
           SUM(ABS(amount)) FILTER (WHERE direction = 'D') AS total_debits
    FROM fin.transactions
    GROUP BY 1, 2
),
ranked AS (
    SELECT *, RANK() OVER (PARTITION BY month ORDER BY total_debits DESC) AS rk
    FROM monthly_spend
)
SELECT * FROM ranked WHERE rk <= 3;
```

---

## TIPS FOR PRACTICE

- Always `EXPLAIN ANALYZE` your queries to understand performance.
- Use `\d schema.table` in psql to see column names and types quickly.
- Try to solve each question first, then check with `\e` to edit in your editor.
- Start with `SELECT *` to understand the data before filtering/aggregating.
- For window functions: think **partition** (group by what?) → **order** (sorted how?) → **frame** (rows included).
