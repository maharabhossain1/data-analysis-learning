# Cross-Schema Challenges (Advanced)

These require joining across multiple schemas — great for practicing real-world complexity.

Connect: `docker exec -it pg-analytics psql -U analyst -d analytics`

---

## Challenges

1. **Customer Health Check**
   Find e-commerce customers (`ecom.customers`) who also have a healthcare insurance policy (`hc.insurance_policies`), matching on email. Show their total spend in both systems.

2. **High-Value Risk**
   Find financial clients (`fin.clients`) with a debt-to-income ratio > 0.40 who also have e-commerce orders totaling more than $5,000 in the last year.

3. **Web-to-Purchase Funnel**
   Join web analytics sessions with e-commerce orders (by user/customer email if available) to find the average number of site visits before a first purchase.

4. **Supplier Financial Health**
   Compare procurement spend (`proc`) with financial transaction data (`fin`) for the same time periods to identify months where procurement costs exceeded budget by more than 20%.

5. **Full Business Dashboard Query**
   Write a single query (using CTEs) that returns one row per month for the last 12 months, showing:
   - Total e-commerce revenue
   - New customers acquired
   - Total loan disbursements
   - Total procurement spend
   - Web sessions count

---

## Window Function Drills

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

## CTE & Subquery Pattern

```sql
-- Multi-step aggregation with CTEs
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

## Tips

- Always `EXPLAIN ANALYZE` your queries to understand performance.
- Use `\d schema.table` in psql to see column names and types quickly.
- Start with `SELECT *` to understand the data before filtering/aggregating.
- For window functions: think **partition** (group by what?) → **order** (sorted how?) → **frame** (rows included).
