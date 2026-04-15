# Web Analytics Questions (`wa` schema)

Connect: `docker exec -it pg-analytics psql -U analyst -d analytics`

---

## Basic

1. List all pages and their average time on page.
2. Find sessions that lasted more than 10 minutes.
3. Count how many sessions came from each traffic source (organic, paid, social, etc.).
4. Show the top 10 most visited pages by page view count.
5. Find all users who came from `'google'` as their referrer.

---

## Intermediate

6. Calculate the bounce rate per landing page (sessions where only 1 page was viewed).
7. Find the average session duration per traffic source.
8. Which UTM campaigns drove the most conversions?
9. Find users who visited the site more than 5 times in the last 30 days.
10. Show the funnel: how many users went from homepage → product page → cart → checkout → purchase.
11. Calculate the conversion rate per device type (mobile, desktop, tablet).
12. Find the most common exit pages (last page viewed in a session).

---

## Advanced

13. Calculate the 7-day and 30-day retention rate: of users who first visited N days ago, what % came back?
14. Build a session-level funnel analysis using window functions — track each user's journey step by step.
15. Find users with unusual behavior: more than 50 page views in a single session (possible bots).
16. Calculate revenue per session for sessions that led to a conversion.
17. Using LAG/LEAD, find the most common page-to-page transitions (page A → page B).
18. Identify drop-off points in the checkout funnel by comparing unique users at each step.
19. Calculate the average number of sessions a user needs before making their first purchase.
20. Build a cohort table: group users by first-visit week and show weekly active return rates for 8 weeks.
