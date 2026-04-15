# Financial Analytics Questions (`fin` schema)

Connect: `docker exec -it pg-analytics psql -U analyst -d analytics`

---

## Basic

1. List all clients with their credit score and risk profile.
2. Find all accounts with a balance over $50,000.
3. Show all credit cards that are currently blocked or cancelled.
4. Count how many loans are in each status (active, paid_off, defaulted).
5. Find all transactions with amount > $1,000.

---

## Intermediate

6. Calculate the total balance per client across all their accounts.
7. Find clients whose credit card balance is more than 50% of their credit limit (high utilization).
8. What is the total outstanding loan balance per loan product type?
9. Which clients have both a savings account AND an active loan?
10. Calculate total interest earned per account (balance * interest_rate).
11. Find all transactions flagged as suspicious (`is_flagged = TRUE`) in the last 30 days.
12. Show the top 5 merchants by total card spend.

---

## Advanced

13. Calculate the debt-to-income ratio for each client: total monthly loan payments / (annual_income / 12).
14. Find clients who are over their credit limit on any card.
15. Build a loan performance report: for each loan product, show avg days past due, default rate, total outstanding.
16. Using window functions, calculate a running balance for each account ordered by transaction date.
17. Find clients whose investment portfolio value has grown more than 20% from their avg cost basis.
18. Calculate unrealized gain/loss per holding: (current_price - avg_cost) * quantity.
19. Build a monthly cash flow report per client: total credits vs total debits vs net.
20. Find "at-risk" clients: credit score < 650, any loan with days_past_due > 0, AND credit utilization > 70%.
