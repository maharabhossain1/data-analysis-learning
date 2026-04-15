# PostgreSQL Dev Setup

**Connection details:**
- Host: `localhost` | Port: `5432`
- User: `analytics` | Password: `analytics123`
- Database: `analytics`

---

## Start / Stop

```bash
# Start the database (runs in background)
docker compose up -d

# Check it's healthy
docker compose ps

# Stop (data is preserved)
docker compose down

# Wipe everything and start fresh
docker compose down -v
```

> The first time you run `docker compose up -d`, it auto-runs everything in `init/` — so your practice tables are already there.

---

## Open a SQL shell (your main way to practice)

```bash
docker exec -it analytics-db psql -U analytics -d analytics
```

### Useful psql commands

```sql
\l              -- list all databases
\dt             -- list tables
\d tablename    -- describe a table (columns, types, constraints)
\timing         -- toggle query execution time
\e              -- open query in your $EDITOR (vim/nano)
\q              -- quit
```

---

## Practice queries (run these inside psql)

### Basic SELECT

```sql
SELECT * FROM users;
SELECT name, email FROM users WHERE country = 'USA';
SELECT * FROM products ORDER BY price DESC;
SELECT * FROM products WHERE price < 500 AND stock > 50;
```

### Aggregations

```sql
-- Count users per country
SELECT country, COUNT(*) AS total FROM users GROUP BY country;

-- Total revenue per product
SELECT p.name, SUM(o.total) AS revenue
FROM orders o
JOIN products p ON o.product_id = p.id
GROUP BY p.name
ORDER BY revenue DESC;

-- Average order value
SELECT ROUND(AVG(total), 2) AS avg_order FROM orders;
```

### JOINs

```sql
-- Who ordered what
SELECT u.name, p.name AS product, o.quantity, o.total
FROM orders o
JOIN users u    ON o.user_id    = u.id
JOIN products p ON o.product_id = p.id;

-- Users who have never ordered
SELECT u.name FROM users u
LEFT JOIN orders o ON u.id = o.user_id
WHERE o.id IS NULL;
```

### Filtering and pattern matching

```sql
SELECT * FROM users WHERE email LIKE '%@example.com';
SELECT * FROM products WHERE name ILIKE '%phone%';  -- case insensitive
SELECT * FROM orders WHERE ordered_at >= NOW() - INTERVAL '7 days';
```

### Subqueries

```sql
-- Products with above-average price
SELECT name, price FROM products
WHERE price > (SELECT AVG(price) FROM products);

-- Users who spent more than $500 total
SELECT u.name, SUM(o.total) AS spent
FROM orders o JOIN users u ON o.user_id = u.id
GROUP BY u.name
HAVING SUM(o.total) > 500;
```

---

## Run a one-off command without entering the shell

```bash
docker exec -it analytics-db psql -U analytics -d analytics -c "SELECT * FROM users;"
```

---

## Import a SQL file

1. Drop your `.sql` file into `imports/`
2. Run:

```bash
docker exec -it analytics-db psql -U analytics -d analytics -f /imports/your-file.sql
```

## Import a CSV file

1. Drop your `.csv` into `imports/`
2. Create the table first, then:

```bash
docker exec -it analytics-db psql -U analytics -d analytics -c \
  "\COPY your_table FROM '/imports/your-file.csv' DELIMITER ',' CSV HEADER;"
```

---

## Add more seed data

Edit `init/01_seed.sql` or add a new file like `init/02_more_data.sql`.

> Files in `init/` only run once on first container creation. To re-run them, wipe and restart:
> ```bash
> docker compose down -v && docker compose up -d
> ```

---

## Connect from a backend app

```
postgresql://analytics:analytics123@localhost:5432/analytics
```
